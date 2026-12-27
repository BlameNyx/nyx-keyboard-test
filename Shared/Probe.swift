import Foundation

/// The App Group this test asks for. A signer may rename it, so nothing below trusts this name alone.
let askedGroup = "group.com.yhirsh.keyboardtest"

/// The entitlements that are really in the installed copy, read from its own files.
enum Signed {
    /// What the signature of this binary carries.
    static let signature = Bundle.main.executableURL.flatMap { try? Data(contentsOf: $0) }.flatMap(entitlements(in:))

    /// What the provisioning profile allows.
    static let profile: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound ..< data.endIndex) else { return nil }
        return plist(data[start.lowerBound ..< end.upperBound])?["Entitlements"] as? [String: Any]
    }()

    static func groups(_ from: [String: Any]?) -> [String] {
        from?["com.apple.security.application-groups"] as? [String] ?? []
    }

    private static func plist(_ data: Data) -> [String: Any]? {
        (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }

    /// Mach-O header → LC_CODE_SIGNATURE → the entitlements blob, which is a plist.
    private static func entitlements(in file: Data) -> [String: Any]? {
        func little(_ at: Int) -> Int? {
            guard at >= 0, at + 4 <= file.count else { return nil }
            return (0 ..< 4).reduce(0) { $0 | Int(file[at + $1]) << (8 * $1) }
        }
        func big(_ at: Int) -> Int? {
            guard at >= 0, at + 4 <= file.count else { return nil }
            return (0 ..< 4).reduce(0) { $0 << 8 | Int(file[at + $1]) }
        }
        guard little(0) == 0xfeedfacf, let commands = little(16) else { return nil }
        var at = 32
        for _ in 0 ..< commands {
            guard let kind = little(at), let size = little(at + 4), size >= 8 else { return nil }
            if kind == 0x1d {
                guard let start = little(at + 8), big(start) == 0xfade0cc0, let blobs = big(start + 8) else { return nil }
                for i in 0 ..< blobs {
                    guard let offset = big(start + 16 + i * 8) else { return nil }
                    let blob = start + offset
                    guard big(blob) == 0xfade7171 else { continue }
                    guard let length = big(blob + 4), length >= 8, blob + length <= file.count else { return nil }
                    return plist(file.subdata(in: blob + 8 ..< blob + length))
                }
                return nil
            }
            at += size
        }
        return nil
    }
}

/// The folder that the app and the keyboard should both be able to open.
struct Shelf {
    let group: String
    let folder: URL

    static func find() -> Shelf? {
        for group in Signed.groups(Signed.signature) + Signed.groups(Signed.profile) + [askedGroup] where !group.contains("*") {
            if let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return Shelf(group: group, folder: folder)
            }
        }
        return nil
    }

    func read(_ name: String) throws -> String { try String(contentsOf: folder.appending(path: name), encoding: .utf8) }
    func write(_ text: String, _ name: String) throws { try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8) }
}

/// The switches in the app. They say "no" so that both are on until somebody touches them.
let noSounds = "noSounds", noHaptics = "noHaptics", noMotion = "noMotion", noFixes = "noFixes", noSwipes = "noSwipes", vibration = "vibration"
/// The kinds of tap a key can give, by the names in the app. The first one is the usual.
let vibrations = ["Light", "Soft", "Medium", "Rigid", "Tick"]

let fromApp = "from-app.txt", fromKeyboard = "from-keyboard.txt", memoryUse = "memory.txt"

/// What this copy got from the signing, for when the answer is no.
func signingFacts(_ shelf: Shelf?) -> [String] {
    func list(_ groups: [String]) -> String { groups.isEmpty ? "none" : groups.joined(separator: ", ") }
    return [
        "Bundle: \(Bundle.main.bundleIdentifier ?? "?")",
        "Groups in signature: \(Signed.signature == nil ? "unreadable" : list(Signed.groups(Signed.signature)))",
        "Groups in profile: \(Signed.profile == nil ? "no profile" : list(Signed.groups(Signed.profile)))",
        "Shared folder: \(shelf?.group ?? "none")",
    ]
}
