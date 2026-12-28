import UIKit
import UniformTypeIdentifiers

/// "Throw to Mac" in the share sheet. It sends what's shared, says so, and goes.
final class ShareViewController: UIViewController {
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.text = "Throwing it to your Mac…"
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            label.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
        ])
        if let sheet = sheetPresentationController { sheet.detents = [.medium()] }
        Task { @MainActor in
            let (text, isFine) = await send()
            label.text = text
            try? await Task.sleep(for: .seconds(isFine ? 0.9 : 3))
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func send() async -> (String, Bool) {
        guard let shelf = Shelf.find(), let pairing = MacLink.load(shelf.group) else { return ("Pair this iPhone with your Mac first, in the keyboard’s app.", false) }
        let link = MacLink(pairing)
        let things = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        var sent = 0
        do {
            for thing in things {
                // A link can come as a web page and as its title too. The link is the one that counts.
                if thing.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    guard let photo = await data(thing, UTType.image), let small = await Task.detached(operation: { MacLink.shrink(photo) }).value else { continue }
                    try await link.give(LinkTalk.Ask(.photo, photo: small))
                } else if thing.hasItemConformingToTypeIdentifier(UTType.url.identifier), let url = try? await thing.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !url.isFileURL {
                    try await link.give(LinkTalk.Ask(.text, text: url.absoluteString))
                } else if thing.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), let text = await data(thing, UTType.plainText).flatMap({ String(data: $0, encoding: .utf8) }), !text.isEmpty {
                    try await link.give(LinkTalk.Ask(.text, text: text))
                } else { continue }
                sent += 1
            }
        } catch {
            return ((error as? MacLink.Trouble ?? .unreachable).words.replacingOccurrences(of: " Trying again…", with: ""), false)
        }
        return sent == 0 ? ("Only texts, links and photos can be thrown for now.", false) : ("On its way to your Mac", true)
    }

    private func data(_ thing: NSItemProvider, _ type: UTType) async -> Data? {
        await withCheckedContinuation { done in
            _ = thing.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in done.resume(returning: data) }
        }
    }
}
