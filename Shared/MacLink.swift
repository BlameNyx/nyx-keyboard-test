import CryptoKit
import Foundation
import ImageIO
import Security
import UniformTypeIdentifiers

/// The line to Nyxlight on the Mac, through a mailbox that only ever sees locked boxes. The address and the key come out of the QR code
/// on the Mac, and live in the Keychain of this iPhone, where the app, the keyboard and the share button can read them.
final class MacLink: @unchecked Sendable {
    typealias Pairing = LinkTalk.Pairing

    enum Trouble: Error {
        case unreachable, notPaired, tooBig
        var words: String {
            switch self {
            case .unreachable: "Can’t reach your Mac’s mailbox. Trying again…"
            case .notPaired: "This iPhone isn’t paired anymore. Pair it again in the app."
            case .tooBig: "That’s too big to throw."
            }
        }
    }

    private let pairing: Pairing
    private let key: SymmetricKey
    private let session: URLSession

    init(_ pairing: Pairing) {
        self.pairing = pairing
        key = SymmetricKey(data: pairing.key)
        let how = URLSessionConfiguration.ephemeral
        how.timeoutIntervalForRequest = 35 // it waits up to 20 seconds for news
        how.urlCache = nil
        how.httpAdditionalHeaders = ["User-Agent": "NyxlightKeyboard"]
        session = URLSession(configuration: how)
    }

    deinit { session.invalidateAndCancel() }

    // MARK: Asking

    private struct Shelf: Decodable {
        struct Item: Decodable { let id: String, seq: Int, box: Data }
        let seq: Int, more: Bool, ids: [String], items: [Item]
    }

    struct News {
        var seq = 0
        /// Everything that's still there.
        var ids: [String] = []
        var boxes: [(id: String, data: Data)] = []
    }

    /// What's new on a shelf since last time, opened. `wait` is how many seconds it may take until there is something.
    func look(at shelf: String, since: Int = 0, wait: Int = 0) async throws -> News {
        var news = News(seq: since), more = true
        while more {
            let data = try await ask("GET", "box/\(shelf)?since=\(news.seq)&wait=\(wait)")
            guard let page = try? JSONDecoder().decode(Shelf.self, from: data) else { throw Trouble.unreachable }
            for item in page.items { if let open = open(item.box, shelf, item.id) { news.boxes.append((item.id, open)) } }
            (news.seq, news.ids, more) = (page.seq, page.ids, page.more)
        }
        return news
    }

    /// Returns the box's name, for an answer that belongs to it.
    @discardableResult
    func give(_ ask: LinkTalk.Ask) async throws -> String {
        let id = UUID().uuidString.lowercased(), shelf = LinkTalk.toMac
        let data = try JSONEncoder().encode(ask)
        guard data.count < 4_000_000 else { throw Trouble.tooBig }
        guard let box = try AES.GCM.seal(data, using: part(shelf), authenticating: LinkTalk.seal(shelf, id)).combined else { throw Trouble.unreachable }
        _ = try await self.ask("PUT", "box/\(shelf)/\(id)", box)
        return id
    }

    private func open(_ box: Data, _ shelf: String, _ id: String) -> Data? {
        guard let sealed = try? AES.GCM.SealedBox(combined: box) else { return nil }
        return try? AES.GCM.open(sealed, using: part(shelf), authenticating: LinkTalk.seal(shelf, id))
    }

    private func part(_ shelf: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: key, info: Data("nyx-link/\(shelf)".utf8), outputByteCount: 32)
    }

    private func ask(_ method: String, _ path: String, _ body: Data? = nil) async throws -> Data {
        guard let url = URL(string: pairing.url + "/" + path) else { throw Trouble.notPaired }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(pairing.door, forHTTPHeaderField: "CF-Access-Client-Id")
        request.setValue(pairing.doorKey, forHTTPHeaderField: "CF-Access-Client-Secret")
        request.setValue(pairing.pass, forHTTPHeaderField: "x-link-pass")
        let answer: (Data, URLResponse)
        do { answer = try await session.data(for: request) } catch {
            if Task.isCancelled { throw CancellationError() }
            throw Trouble.unreachable
        }
        let status = (answer.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard answer.1.mimeType == "application/json" else { throw Trouble.unreachable }
        switch status {
        case 200: return answer.0
        case 401: throw Trouble.notPaired
        case 413: throw Trouble.tooBig
        default: throw Trouble.unreachable
        }
    }

    // MARK: Photos

    /// Small enough to throw: at most 2048 pixels, a JPEG, and without where it was taken.
    static func shrink(_ photo: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(photo as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        for (side, quality) in [(2048, 0.85), (2048, 0.6), (1400, 0.6)] {
            let how = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as [CFString: Any]
            let out = NSMutableData()
            guard let small = CGImageSourceCreateThumbnailAtIndex(source, 0, how as CFDictionary),
                  let file = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(file, small, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(file) else { return nil }
            if out.length < 2_600_000 { return out as Data }
        }
        return nil
    }

    // MARK: The pairing

    static let madeUp = "made-up-mac.txt"

    private static func item(_ group: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "nyxlight.mac", kSecAttrAccount: "pairing", kSecAttrAccessGroup: group, kSecUseDataProtectionKeychain: true]
    }

    static func load(_ group: String) -> Pairing? {
        var found: CFTypeRef?
        let query = item(group).merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(Pairing.self, from: data)
    }

    /// Nil when it's saved, or Apple's number for what went wrong. It stays on this iPhone and out of its backups.
    static func save(_ pairing: Pairing, _ group: String) -> OSStatus? {
        guard let data = try? JSONEncoder().encode(pairing) else { return errSecParam }
        SecItemDelete(item(group) as CFDictionary)
        let status = SecItemAdd(item(group).merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil)
        return status == errSecSuccess ? nil : status
    }

    static func forget(_ group: String) { SecItemDelete(item(group) as CFDictionary) }

    /// What the QR code says, if it's one of Nyxlight's.
    static func read(_ code: String) -> Pairing? {
        guard let new = try? JSONDecoder().decode(Pairing.self, from: Data(code.utf8)), new.v == 1, new.key.count == 32, URL(string: new.url)?.scheme == "https" else { return nil }
        return new
    }
}
