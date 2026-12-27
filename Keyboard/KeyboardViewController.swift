import UIKit

/// Keys the size of Apple's, in Hebrew and English. The strip above them says how the sharing test went.
final class KeyboardViewController: UIInputViewController {
    private let keys = KeysView()
    private let strip = UIButton(configuration: .plain())
    private let details = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        strip.configuration?.contentInsets = .zero
        strip.titleLabel?.numberOfLines = 2
        strip.accessibilityIdentifier = "strip"
        strip.addAction(UIAction { [weak self] _ in self?.toggleDetails() }, for: .touchUpInside)
        details.isEditable = false
        details.isHidden = true
        details.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        details.accessibilityIdentifier = "details"
        keys.press = { [weak self] in self?.press($0) }

        for part in [keys, strip, details] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        let height = view.heightAnchor.constraint(equalToConstant: Apple.height)
        height.priority = .required - 1
        NSLayoutConstraint.activate([
            height,
            keys.topAnchor.constraint(equalTo: view.topAnchor),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            strip.topAnchor.constraint(equalTo: view.topAnchor),
            strip.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            strip.heightAnchor.constraint(equalToConstant: Apple.strip - 2),
            details.topAnchor.constraint(equalTo: strip.bottomAnchor),
            details.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            details.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            details.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        test()
        capitalize()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        capitalize()
    }

    // MARK: Typing

    private func press(_ job: Key.Job) {
        switch job {
        case .type(let letter): textDocumentProxy.insertText(keys.isShifted ? letter.uppercased() : letter)
        case .space: textDocumentProxy.insertText(" ")
        case .enter: textDocumentProxy.insertText("\n")
        case .delete: textDocumentProxy.deleteBackward()
        case .shift: keys.isShifted.toggle(); return
        case .numbers: keys.page = .numbers
        case .letters: keys.page = keys.language
        case .language:
            keys.language = keys.language == .english ? .hebrew : .english
            keys.page = keys.language
            primaryLanguage = keys.language == .hebrew ? "he" : "en-US"
        }
        capitalize()
    }

    /// A capital at the start of the text and of a sentence.
    private func capitalize() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        keys.isShifted = keys.page == .english && (before.isEmpty || before.hasSuffix("\n") || [". ", "? ", "! "].contains { before.hasSuffix($0) })
    }

    // MARK: The sharing test

    private func toggleDetails() {
        details.isHidden.toggle()
        keys.isHidden = !details.isHidden
        test()
    }

    private func test() {
        let shelf = Shelf.find()
        var read = "NO", write = "NO", problems: [String] = []
        if let shelf {
            do {
                let code = try shelf.read(fromApp)
                read = code
                do { try shelf.write(code, fromKeyboard); write = "YES" }
                catch { problems.append("Write: \(error.localizedDescription)") }
            } catch { problems.append("Read: \(error.localizedDescription)") }
        } else {
            problems.append("No shared folder")
        }
        strip.configuration?.attributedTitle = AttributedString(
            "Read: \(read) · Write: \(write) · Full Access: \(hasFullAccess ? "ON" : "OFF")\nTap for details",
            attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 13)]))
        details.text = (problems + signingFacts(shelf)).joined(separator: "\n")
    }
}
