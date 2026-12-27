import UIKit

/// The strip and what opens from it. The controller gives it the keys first, and types whatever it doesn't take.
final class Tools {
    let strip = StripView()
    let panel = PanelView()
    /// The color behind everything.
    let backdrop = UIView()
    var type: (String) -> Void = { _ in }
    var erase: () -> Void = {}

    private let keys: KeysView
    private let feel: Feel
    private var snippets = Snippet.first
    private var theme = Remembered.theme

    init(keys: KeysView, feel: Feel) {
        self.keys = keys
        self.feel = feel
        panel.isHidden = true
        // iOS keeps the parts above and below us in its own gray, so a theme is a card with round corners.
        backdrop.layer.cornerRadius = 16
        backdrop.layer.cornerCurve = .continuous
        strip.choose = { [weak self] tool in
            guard let self else { return }
            feel.key(.other)
            open(strip.open == tool ? nil : tool)
        }
        strip.takeAnswer = { [weak self] in self?.takeAnswer() }
        panel.close = { [weak self] in self?.feel.key(.other); self?.open(nil) }
        panel.erase = { [weak self] in self?.feel.key(.delete); self?.erase() }
        paint()
    }

    /// Every time the keyboard comes up: closed, with the snippets as the app last saved them.
    func wake(_ shelf: Shelf?) {
        snippets = shelf?.loadSnippets() ?? Snippet.first
        open(nil)
    }

    private func open(_ tool: Tool?) {
        let wasBar = strip.open == .bar
        strip.open = tool
        strip.question = ""
        if tool == .bar { keys.page = .math } else if wasBar { keys.page = keys.language }
        showPanel()
    }

    private func showPanel() {
        let tool = strip.open, language = keys.language
        panel.clear()
        switch tool {
        case .emoji:
            let emoji = EmojiPanel(theme: theme) { [weak self] in self?.feel.key(.letter); self?.type($0) }
            panel.show(emoji, middle: emoji.groupButtons, theme: theme, language: language)
        case .snippets:
            panel.show(SnippetsPanel(snippets, theme: theme) { [weak self] snippet in
                self?.feel.key(.letter)
                self?.type(snippet.text)
                self?.open(nil)
            }, theme: theme, language: language)
        case .themes:
            panel.show(ThemesPanel(Theme.all(hue: Remembered.hue), current: theme) { [weak self] in self?.wear($0) }, theme: theme, language: language)
        case .bar, nil: break
        }
        panel.isHidden = tool == nil || tool == .bar
        keys.isHidden = !panel.isHidden
    }

    // MARK: The bar

    /// True if the bar was open and the key was for it.
    func take(_ job: Key.Job) -> Bool {
        guard strip.open == .bar else { return false }
        switch job {
        case .type(let letter): strip.question += letter
        case .space: strip.question += " "
        case .delete: strip.question = String(strip.question.dropLast())
        case .enter: takeAnswer()
        case .numbers: keys.page = .math
        case .shift, .letters, .language: return false
        }
        return true
    }

    /// The same for holding delete.
    func takeErase(word: Bool) -> Bool {
        guard strip.open == .bar else { return false }
        strip.question = word ? "" : String(strip.question.dropLast())
        return true
    }

    var isBarOpen: Bool { strip.open == .bar }

    private func takeAnswer() {
        guard case .number(let number)? = Maths.answer(strip.question) else { return }
        type(number)
        open(nil)
    }

    // MARK: Themes

    private func wear(_ new: Theme) {
        feel.key(.other)
        if new.id == "own", theme.id == "own" { Remembered.hue = (Remembered.hue + 47.0 / 360).truncatingRemainder(dividingBy: 1) }
        Remembered.theme = new
        theme = Remembered.theme
        paint()
        showPanel()
    }

    private func paint() {
        backdrop.backgroundColor = theme.board
        strip.theme = theme
        keys.theme = theme
    }
}
