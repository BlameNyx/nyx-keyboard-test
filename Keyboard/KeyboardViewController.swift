import UIKit

/// Keys the size of Apple's, in Hebrew and English. The strip above them says how the sharing test went.
final class KeyboardViewController: UIInputViewController {
    private let board = Board(frame: .zero, inputViewStyle: .default)
    private let keys = KeysView()
    private lazy var feel = Feel(keys)
    /// When space was last pressed, for the period after two of them.
    private var lastSpace = Date.distantPast
    private var lastShift = Date.distantPast
    /// The text before the cursor when shift was last set by itself. As long as it stays the same, shift is the person's.
    private var lastBefore: String?
    private let strip = UIButton(configuration: .plain())
    private let details = UITextView()

    override func viewDidLoad() {
        super.viewDidLoad()
        board.allowsSelfSizing = true
        inputView = board
        strip.configuration?.contentInsets = .zero
        strip.titleLabel?.numberOfLines = 2
        strip.accessibilityIdentifier = "strip"
        strip.addAction(UIAction { [weak self] _ in self?.toggleDetails() }, for: .touchUpInside)
        details.isEditable = false
        details.isHidden = true
        details.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        details.accessibilityIdentifier = "details"
        keys.feel = feel
        keys.press = { [weak self] in self?.press($0) }
        keys.erase = { [weak self] in self?.erase(word: $0) }
        keys.slide = { [weak self] in self?.moveCursor($0) }

        for part in [keys, strip, details] {
            part.translatesAutoresizingMaskIntoConstraints = false
            board.addSubview(part)
        }
        let height = board.heightAnchor.constraint(equalToConstant: Apple.height)
        height.priority = .required - 1
        NSLayoutConstraint.activate([
            height,
            keys.topAnchor.constraint(equalTo: board.topAnchor),
            keys.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: board.trailingAnchor),
            keys.bottomAnchor.constraint(equalTo: board.bottomAnchor),
            strip.topAnchor.constraint(equalTo: board.topAnchor),
            strip.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: board.trailingAnchor),
            strip.heightAnchor.constraint(equalToConstant: Apple.strip - 2),
            details.topAnchor.constraint(equalTo: strip.bottomAnchor),
            details.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            details.trailingAnchor.constraint(equalTo: board.trailingAnchor),
            details.bottomAnchor.constraint(equalTo: board.bottomAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        feel.hasFullAccess = hasFullAccess
        feel.wake(test())
        lastBefore = nil
        capitalize()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // At the edges of the screen iOS holds touches back to see if they are a swipe. That makes Q, A and shift late.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        capitalize()
    }

    // MARK: Typing

    private var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }

    private func press(_ job: Key.Job) {
        let wasSpace = lastSpace
        lastSpace = .distantPast
        switch job {
        case .type(let letter):
            textDocumentProxy.insertText(keys.page == .english && keys.shift != .off ? letter.uppercased() : letter)
        case .space:
            // Two quick spaces after a word make a period.
            if Date().timeIntervalSince(wasSpace) < 0.7, before.hasSuffix(" "), before.dropLast().last.map({ $0.isLetter || $0.isNumber }) == true {
                textDocumentProxy.deleteBackward()
                textDocumentProxy.insertText(". ")
            } else {
                textDocumentProxy.insertText(" ")
                lastSpace = Date()
            }
            if keys.page == .numbers { keys.page = keys.language }
        case .enter:
            textDocumentProxy.insertText("\n")
            if keys.page == .numbers { keys.page = keys.language }
        case .delete: textDocumentProxy.deleteBackward()
        case .shift:
            let isDouble = Date().timeIntervalSince(lastShift) < 0.35
            lastShift = Date()
            keys.shift = isDouble ? .locked : keys.shift == .off ? .on : .off
            return
        case .numbers: keys.page = .numbers
        case .letters: keys.page = keys.language
        case .language:
            keys.language = keys.language == .english ? .hebrew : .english
            keys.page = keys.language
            primaryLanguage = keys.language == .hebrew ? "he" : "en-US"
            lastBefore = nil
        }
        if case .type = job { lastBefore = nil }
        capitalize()
    }

    private func erase(word: Bool) {
        lastSpace = .distantPast
        guard word else { textDocumentProxy.deleteBackward(); capitalize(); return }
        let text = before
        let rest = text.reversed().drop { $0.isWhitespace }.drop { !$0.isWhitespace }.count
        for _ in 0 ..< max(text.count - rest, 1) { textDocumentProxy.deleteBackward() }
        capitalize()
    }

    /// To the right on screen is forward in English and back in Hebrew.
    private func moveCursor(_ steps: Int) {
        textDocumentProxy.adjustTextPosition(byCharacterOffset: keys.language == .hebrew ? -steps : steps)
    }

    /// Shift by itself, where the text field wants it.
    private func capitalize() {
        let text = before
        guard text != lastBefore, keys.shift != .locked else { return }
        lastBefore = text
        let starts = text.isEmpty || text.hasSuffix("\n")
        let wants = switch textDocumentProxy.autocapitalizationType ?? .sentences {
        case .none: false
        case .words: starts || text.hasSuffix(" ")
        case .allCharacters: true
        default: starts || [". ", "? ", "! "].contains { text.hasSuffix($0) }
        }
        keys.shift = wants ? .on : .off
    }

    // MARK: The sharing test

    private func toggleDetails() {
        details.isHidden.toggle()
        keys.isHidden = !details.isHidden
        test()
    }

    @discardableResult
    private func test() -> Shelf? {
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
        return shelf
    }
}
