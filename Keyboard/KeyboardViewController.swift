import UIKit

/// Keys the size of Apple's, in Hebrew and English, with the tools in the strip above them.
final class KeyboardViewController: UIInputViewController {
    private let board = Board(frame: .zero, inputViewStyle: .default)
    private let keys = KeysView()
    private lazy var feel = Feel(keys)
    /// When space was last pressed, for the period after two of them.
    private var lastSpace = Date.distantPast
    private var lastShift = Date.distantPast
    /// The text before the cursor when shift was last set by itself. As long as it stays the same, shift is the person's.
    private var lastBefore: String?
    private lazy var tools = Tools(keys: keys, feel: feel)

    override func viewDidLoad() {
        super.viewDidLoad()
        board.allowsSelfSizing = true
        inputView = board
        keys.feel = feel
        keys.press = { [weak self] in self?.press($0) }
        keys.erase = { [weak self] in self?.erase(word: $0) }
        keys.slide = { [weak self] in self?.moveCursor($0) }

        tools.type = { [weak self] in
            self?.textDocumentProxy.insertText($0)
            self?.lastBefore = nil
            self?.capitalize()
        }
        tools.erase = { [weak self] in self?.erase(word: false) }
        tools.turned = { [weak self] in self?.capitalize() }

        let strip = tools.strip, panel = tools.panel, backdrop = tools.backdrop
        for part in [backdrop, strip, keys, panel] {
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
            strip.leadingAnchor.constraint(equalTo: board.leadingAnchor, constant: Apple.side),
            strip.trailingAnchor.constraint(equalTo: board.trailingAnchor, constant: -Apple.side),
            strip.heightAnchor.constraint(equalToConstant: Apple.strip - 4),
            panel.topAnchor.constraint(equalTo: strip.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: board.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: board.bottomAnchor),
            backdrop.topAnchor.constraint(equalTo: board.topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: board.bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: board.trailingAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        feel.hasFullAccess = hasFullAccess
        let shelf = test()
        feel.wake(shelf)
        tools.wake(shelf)
        lastBefore = nil
        capitalize()
        keys.sayLanguage()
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
        if tools.take(job) { return }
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
            guard !keys.isReturnOff else { return }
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
        if tools.takeErase(word: word) { return }
        guard word else { textDocumentProxy.deleteBackward(); capitalize(); return }
        let text = before
        let rest = text.reversed().drop { $0.isWhitespace }.drop { !$0.isWhitespace }.count
        for _ in 0 ..< max(text.count - rest, 1) { textDocumentProxy.deleteBackward() }
        capitalize()
    }

    /// To the right on screen is forward in English and back in Hebrew.
    private func moveCursor(_ steps: Int) {
        guard !tools.takesKeys else { return }
        textDocumentProxy.adjustTextPosition(byCharacterOffset: keys.language == .hebrew ? -steps : steps)
    }

    /// Shift by itself, where the text field wants it.
    private func capitalize() {
        if tools.takesKeys {
            (keys.isReturnOff, keys.shift, lastBefore) = (false, .off, nil)
            return
        }
        let text = before
        keys.isReturnOff = textDocumentProxy.enablesReturnKeyAutomatically == true && !textDocumentProxy.hasText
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

    /// Reads the app's number and writes it back. The app shows how that went.
    @discardableResult
    private func test() -> Shelf? {
        let shelf = Shelf.find()
        if let shelf, let code = try? shelf.read(fromApp) { try? shelf.write(code, fromKeyboard) }
        return shelf
    }
}
