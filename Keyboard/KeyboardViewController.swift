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
    private let words = Words()
    /// The fix that can still be put back, and what the person typed again after erasing one.
    private var fixed: Words.Fix?
    private var refused: String?
    /// The space after a word from the strip came by itself: a period goes before it, and one more space is not needed.
    private var isOwnSpace = false
    private var toolsWait: Timer?
    /// The word that was just swiped, as it stands before the cursor, with what came along behind it.
    private var swiped: (word: String, tail: String)?
    private lazy var tools = Tools(keys: keys, feel: feel)

    override func viewDidLoad() {
        super.viewDidLoad()
        board.allowsSelfSizing = true
        inputView = board
        keys.feel = feel
        keys.press = { [weak self] in self?.press($0) }
        keys.erase = { [weak self] in self?.erase(word: $0) }
        keys.canSwipe = { [weak self] in self?.canSwipe() ?? false }
        keys.swiped = { [weak self] in self?.swipe($0) ?? false }
        keys.slide = { [weak self] in self?.moveCursor($0) }

        tools.type = { [weak self] in
            self?.forgetSwipe()
            self?.isWriting = false
            self?.textDocumentProxy.insertText($0)
            self?.lastBefore = nil
            self?.capitalize()
        }
        words.show = { [weak self] in self?.showOffers() }
        tools.strip.take = { [weak self] in self?.take($0) }
        tools.strip.takeBack = { [weak self] in self?.takeBack() }
        requestSupplementaryLexicon { [weak self] lexicon in DispatchQueue.main.async { self?.words.learn(lexicon) } }
        tools.erase = { [weak self] in self?.erase(word: false, isWriting: false) }
        tools.turned = { [weak self] in self?.capitalize() }

        let strip = tools.strip, panel = tools.panel, backdrop = tools.backdrop
        for part in [backdrop, tools.peeker, strip, keys, panel] {
            part.translatesAutoresizingMaskIntoConstraints = false
            board.addSubview(part)
        }
        let height = board.heightAnchor.constraint(equalToConstant: Apple.height)
        height.priority = .required - 1
        // The emoji cover the strip too.
        let underStrip = panel.topAnchor.constraint(equalTo: strip.bottomAnchor), top = panel.topAnchor.constraint(equalTo: board.topAnchor)
        tools.resize = {
            height.constant = $0
            let isTall = $0 > Apple.height
            (isTall ? underStrip : top).isActive = false
            (isTall ? top : underStrip).isActive = true
        }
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
            underStrip,
            tools.peeker.topAnchor.constraint(equalTo: board.topAnchor),
            tools.peeker.leadingAnchor.constraint(equalTo: board.leadingAnchor),
            tools.peeker.trailingAnchor.constraint(equalTo: board.trailingAnchor),
            tools.peeker.heightAnchor.constraint(equalToConstant: Apple.strip),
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
        words.wake(shelf)
        isFixing = !(shelf.flatMap { UserDefaults(suiteName: $0.group) }?.bool(forKey: noFixes) ?? false)
        isSwiping = !(shelf.flatMap { UserDefaults(suiteName: $0.group) }?.bool(forKey: noSwipes) ?? false)
        forgetFix()
        swiped = nil
        isOwnSpace = false
        isWriting = false
        speak(needsLatin ? .english : Remembered.language)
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
        tools.textMoved()
        capitalize()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        tools.textMoved()
    }

    // MARK: Typing

    private var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }

    private func press(_ job: Key.Job) {
        let wasSpace = lastSpace
        lastSpace = .distantPast
        if tools.take(job) { return }
        if job != .shift { forgetSwipe() }
        let wasOwnSpace = isOwnSpace
        isOwnSpace = false
        switch job {
        case .type(let letter):
            if ".,?!:;)".contains(letter) {
                if wasOwnSpace, before.hasSuffix(" ") { textDocumentProxy.deleteBackward() } else { fixWord() }
            }
            textDocumentProxy.insertText(keys.page == .english && keys.shift != .off ? letter.uppercased() : letter)
            // For I'm and don't: an apostrophe goes right back to the letters.
            if letter == "'", keys.page.isSigns, keys.language == .english { keys.page = .english }
        case .space:
            if wasOwnSpace, before.hasSuffix(" ") { break }
            fixWord()
            // Two quick spaces after a word make a period.
            if Date().timeIntervalSince(wasSpace) < 0.7, before.hasSuffix(" "), before.dropLast().last.map({ $0.isLetter || $0.isNumber }) == true {
                textDocumentProxy.deleteBackward()
                textDocumentProxy.insertText(". ")
            } else {
                textDocumentProxy.insertText(" ")
                lastSpace = Date()
            }
            if keys.page.isSigns { keys.page = keys.language }
        case .enter:
            guard !keys.isReturnOff else { return }
            fixWord()
            textDocumentProxy.insertText("\n")
            if keys.page.isSigns { keys.page = keys.language }
        case .delete: textDocumentProxy.deleteBackward()
        case .shift:
            let isDouble = Date().timeIntervalSince(lastShift) < 0.35
            lastShift = Date()
            keys.shift = isDouble ? .locked : keys.shift == .off ? .on : .off
            return
        case .numbers: keys.page = .numbers
        case .symbols: keys.page = .symbols
        case .letters: keys.page = keys.language
        case .language:
            speak(keys.language == .english ? .hebrew : .english)
            Remembered.language = keys.language
        }
        if case .type = job { lastBefore = nil; isWriting = true }
        capitalize()
    }

    private func speak(_ language: Page) {
        keys.language = language
        keys.page = language
        primaryLanguage = language == .hebrew ? "he" : "en-US"
        lastBefore = nil
    }

    /// An address or a user name, for example. That opens in English without changing what's remembered.
    private var needsLatin: Bool {
        switch textDocumentProxy.keyboardType ?? .default {
        case .emailAddress, .URL, .asciiCapable: true
        default: false
        }
    }

    private func erase(word: Bool, isWriting: Bool = true) {
        lastSpace = .distantPast
        if tools.takeErase(word: word) { return }
        isOwnSpace = false
        self.isWriting = isWriting
        // Right after a swipe, delete takes back all of it.
        if let last = swiped, before.hasSuffix(last.word + last.tail) {
            forgetSwipe()
            forgetFix()
            replace(last.word + last.tail, with: "")
            capitalize()
            return
        }
        forgetSwipe()
        guard word else {
            textDocumentProxy.deleteBackward()
            // Erasing the fixed word itself says no to it.
            if let fix = fixed, !before.hasSuffix(fix.now), !before.dropLast().hasSuffix(fix.now) { refused = fix.typed; forgetFix() }
            capitalize()
            return
        }
        forgetFix()
        let text = before
        let rest = text.reversed().drop { $0.isWhitespace }.drop { !$0.isWhitespace }.count
        for _ in 0 ..< max(text.count - rest, 1) { textDocumentProxy.deleteBackward() }
        capitalize()
    }

    /// To the right on screen is forward in English and back in Hebrew.
    private func moveCursor(_ steps: Int) {
        guard !tools.takesKeys else { return }
        forgetSwipe()
        textDocumentProxy.adjustTextPosition(byCharacterOffset: keys.language == .hebrew ? -steps : steps)
    }

    /// Shift by itself, where the text field wants it.
    private func capitalize() {
        if tools.takesKeys {
            (keys.isReturnOff, keys.shift, lastBefore) = (false, .off, nil)
            words.look(at: "")
            return
        }
        let text = before
        keys.isReturnOff = textDocumentProxy.enablesReturnKeyAutomatically == true && !textDocumentProxy.hasText
        lookAtWord(in: text)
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

    // MARK: Words

    private var isFixing = true
    /// The last thing was a key. What a snippet or emoji put in stays as it is, and so does text that was there before,
    /// and the tools stay where they are for the next tap.
    private var isWriting = false

    /// Off in the app, or in a field for something else than writing.
    private var canFix: Bool { isFixing && textDocumentProxy.autocorrectionType != .no && isForWriting }

    private var isForWriting: Bool {
        guard textDocumentProxy.isSecureTextEntry != true else { return false }
        return switch textDocumentProxy.keyboardType ?? .default {
        case .default, .twitter: true
        default: false
        }
    }

    private func lookAtWord(in text: String) {
        words.isOn = canFix
        let isInside = textDocumentProxy.documentContextAfterInput?.first?.isLetter == true
        words.look(at: isInside || !isWriting ? "" : Words.word(in: text))
    }

    /// Before a space, a period and so on.
    private func fixWord() {
        let text = before, word = Words.word(in: text)
        guard canFix, isWriting, !word.isEmpty, textDocumentProxy.documentContextAfterInput?.first?.isLetter != true else { return }
        let found = words.fix(for: word), wasRefused = word == refused
        forgetFix()
        refused = nil
        // Typed the same way again after its fix was erased: that's a word of theirs.
        if wasRefused { words.keep(word) }
        guard let fix = found, fix != word, !wasRefused, !isName(word, in: text) else { return }
        replace(word, with: fix)
        fixed = Words.Fix(typed: word, now: fix)
        tools.strip.undo = word
    }

    /// A capital in the middle of a sentence is there on purpose. All capitals are not a name.
    private func isName(_ word: String, in text: String) -> Bool {
        guard word.count > 1, word.first?.isUppercase == true, word != word.uppercased() else { return false }
        let rest = text.dropLast(word.count).reversed().drop { $0 == " " }
        return rest.first.map { !".?!\n".contains($0) } ?? false
    }

    private func replace(_ word: String, with new: String) {
        for _ in 0 ..< word.count { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(new)
        lastBefore = nil
    }

    private func forgetFix() {
        fixed = nil
        tools.strip.undo = nil
    }

    /// Puts the word back as it was typed, with whatever came after it, and leaves it alone from now on.
    private func takeBack() {
        guard let fix = fixed else { return }
        feel.key(.other)
        let text = before
        forgetFix()
        guard let place = text.range(of: fix.now, options: .backwards), text.distance(from: place.upperBound, to: text.endIndex) <= 2 else { return }
        let rest = String(text[place.upperBound...])
        words.keep(fix.typed)
        replace(fix.now + rest, with: fix.typed + rest)
        capitalize()
    }

    private func take(_ offer: StripView.Offer) {
        if let last = swiped {
            guard before.hasSuffix(last.word + last.tail) else { forgetSwipe(); return }
            feel.key(.letter)
            replace(last.word + last.tail, with: offer.text + last.tail)
            forgetSwipe()
            isOwnSpace = !last.tail.isEmpty
            capitalize()
            return
        }
        let word = Words.word(in: before)
        guard !word.isEmpty else { return }
        feel.key(.letter)
        if offer.kind == .typed { if words.changed?.answer.fix != nil { words.keep(word) } } else { replace(word, with: offer.text) }
        forgetFix()
        textDocumentProxy.insertText(" ")
        isOwnSpace = true
        lastBefore = nil
        capitalize()
    }

    /// The tools wait a moment after a word before they come back, so the strip doesn't flicker while somebody types on.
    private func showOffers() {
        toolsWait?.invalidate()
        guard let (typed, answer) = words.changed else { clearOffers(); return }
        // The next word is on its way, so the last fix is fine.
        if fixed.map({ typed != $0.now }) == true { forgetFix() }
        let looksLikeName = isName(typed, in: before)
        var offers = [StripView.Offer(text: typed, kind: .typed)]
        if let fix = answer.fix { offers.append(.init(text: fix, kind: looksLikeName || typed == refused ? .other : .fix)) }
        offers += answer.others.map { .init(text: $0, kind: .other) }
        tools.strip.offers = Array(offers.prefix(3))
    }

    private func clearOffers() {
        toolsWait?.invalidate()
        guard tools.strip.offers != nil else { return }
        tools.strip.offers = []
        let wait = Timer(timeInterval: 0.8, repeats: false) { [weak self] _ in self?.tools.strip.offers = nil }
        RunLoop.main.add(wait, forMode: .common)
        toolsWait = wait
    }

    // MARK: Swiping

    private var isSwiping = true

    private func canSwipe() -> Bool {
        guard isSwiping, !tools.takesKeys, isForWriting else { return false }
        words.getReady(isHebrew: keys.language == .hebrew)
        return true
    }

    /// Types the word that was swiped, with the spaces around it. The other words it could have been go on the strip.
    private func swipe(_ path: [Swiper.Place]) -> Bool {
        let shift = keys.shift
        let found = words.swiped(path, isHebrew: keys.language == .hebrew).map { word in
            switch shift {
            case .off: word
            case .on: word.prefix(1).uppercased() + word.dropFirst()
            case .locked: word.uppercased()
            }
        }
        guard let word = found.first else { return false }
        lastSpace = .distantPast
        fixWord() // the one before, if it was typed
        isWriting = false
        if let last = before.last, last.isLetter || last.isNumber || ".,?!:;)".contains(last) { textDocumentProxy.insertText(" ") }
        let next = textDocumentProxy.documentContextAfterInput?.first
        let tail = next.map { $0.isWhitespace || $0.isPunctuation } == true ? "" : " "
        textDocumentProxy.insertText(word + tail)
        forgetSwipe()
        lastBefore = nil
        capitalize()
        isOwnSpace = !tail.isEmpty
        swiped = (word, tail)
        toolsWait?.invalidate()
        tools.strip.offers = found.prefix(3).enumerated().map { .init(text: $1, kind: $0 == 0 ? .fix : .other) }
        return true
    }

    /// What comes next is no longer about the swiped word.
    private func forgetSwipe() {
        guard swiped != nil else { return }
        swiped = nil
        clearOffers()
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
