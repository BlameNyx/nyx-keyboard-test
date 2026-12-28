import os
import UIKit

/// The strip and what opens from it. The controller gives it the keys first, and types whatever it doesn't take.
final class Tools {
    let strip = StripView()
    let panel = PanelView()
    let backdrop: Backdrop
    let peeker = Peeker()
    var type: (String) -> Void = { _ in }
    var erase: () -> Void = {}

    private let keys: KeysView
    private let feel: Feel
    private var snippets = Snippet.first
    private var theme: Theme
    private let sparks: Sparks
    private var isStill = false
    private var shelf: Shelf?
    private var lastHue = Date.distantPast
    /// When the search last did something that makes iOS report a change in the text.
    private var lastOwn = Date.distantPast
    private var search: EmojiSearch? { didSet { strip.cover = search } }
    /// The keys changed what they write to.
    var turned: () -> Void = {}
    /// How tall the keyboard should be now.
    var resize: (Double) -> Void = { _ in }

    init(keys: KeysView, feel: Feel) {
        self.keys = keys
        self.feel = feel
        theme = Remembered.theme
        backdrop = Backdrop(theme)
        sparks = Sparks(under: backdrop.flashes.layer, over: keys.effects.layer)
        keys.touched = { [sparks, peeker] in sparks.hit($0); peeker.hop() }
        strip.filled = { [peeker] in peeker.isBusy = $0 }
        panel.isHidden = true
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
        self.shelf = shelf
        let isOff = shelf.flatMap { UserDefaults(suiteName: $0.group) }?.bool(forKey: noMotion) ?? false
        isStill = isOff || UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
        backdrop.isStill = isStill
        sparks.isStill = isStill
        peeker.isStill = isStill
        keys.isStill = isStill
        snippets = shelf?.loadSnippets() ?? Snippet.first
        open(nil)
    }

    private func open(_ tool: Tool?) {
        let tookKeys = takesKeys
        search = nil
        strip.superview?.subviews.forEach { if $0 is TonePicker { $0.removeFromSuperview() } }
        strip.open = tool
        strip.question = ""
        if tool == .bar { keys.page = .math } else if tookKeys { keys.page = keys.language }
        showPanel()
        turned()
        guard let tool, !isStill else { return }
        strip.hop(tool)
        panel.rise()
    }

    private func showPanel() {
        let tool = strip.open, language = keys.language
        panel.clear()
        switch tool {
        case .emoji:
            panel.fill(EmojiPanel(theme: theme, language: language, close: panel.close, erase: panel.erase, search: { [weak self] in self?.startSearch() }) { [weak self] in
                self?.feel.key(.letter)
                self?.type($0)
            })
        case .snippets:
            panel.show(SnippetsPanel(snippets, theme: theme) { [weak self] snippet in
                self?.feel.key(.letter)
                self?.type(snippet.text)
                self?.open(nil)
            }, theme: theme, language: language)
        case .themes:
            let themes = ThemesPanel(Theme.all, current: theme, isStill: isStill) { [weak self] in self?.wear($0, from: $1) }
            panel.show(themes, middle: Theme.hues[theme.id] == nil ? nil : tuning(), theme: theme, language: language)
            panel.layoutIfNeeded()
            themes.showChosen()
            noteMemory()
        case .mac:
            let mac = MacPanel(theme: theme, shelf: shelf, hasFullAccess: feel.hasFullAccess, click: { [weak self] in self?.feel.key(.other) }) { [weak self] text in
                self?.feel.key(.letter)
                self?.type(text)
                self?.open(nil)
            }
            panel.show(mac, middle: mac.tabs, theme: theme, language: language)
        case .bar, nil: break
        }
        panel.isHidden = tool == nil || tool == .bar
        keys.isHidden = !panel.isHidden
        setTall(tool == .emoji)
    }

    /// Emoji get the whole keyboard and a bit more, like Apple's.
    private func setTall(_ isTall: Bool) {
        strip.isHidden = isTall
        resize(isTall ? Apple.emojiHeight : Apple.height)
    }

    // MARK: Emoji search

    /// The keys come back, and write in the search field instead of the text.
    private func startSearch() {
        feel.key(.other)
        panel.clear()
        panel.isHidden = true
        keys.isHidden = false
        keys.page = keys.language
        setTall(false)
        lastOwn = Date()
        search = EmojiSearch(theme: theme, language: { [keys] in keys.language }, close: { [weak self] in
            self?.feel.key(.other)
            self?.open(nil)
        }, pick: { [weak self] in
            self?.feel.key(.letter)
            self?.typeFound($0)
        })
        turned()
    }

    private func typeFound(_ emoji: String) {
        Remembered.use(emoji)
        lastOwn = Date()
        type(emoji)
    }

    /// iOS says that the text or the cursor changed. If that wasn't the search itself, the person tapped the text and wants to type there.
    func textMoved() {
        guard search != nil, Date().timeIntervalSince(lastOwn) > 0.7 else { return }
        open(nil)
    }

    private func take(_ job: Key.Job, in search: EmojiSearch) -> Bool {
        switch job {
        case .type(let letter): search.question += letter
        case .space: search.question += " "
        case .delete: search.question = String(search.question.dropLast())
        case .enter:
            // The best one, and back to the text.
            if !search.question.isEmpty, let best = search.results.first { typeFound(best) }
            open(nil)
        case .shift: break
        case .numbers, .symbols, .letters, .language: return false
        }
        return true
    }

    // MARK: The bar

    /// True if the bar or the search was open and the key was for it.
    func take(_ job: Key.Job) -> Bool {
        if let search { return take(job, in: search) }
        guard strip.open == .bar else { return false }
        switch job {
        case .type(let letter): strip.question += letter
        case .space: strip.question += " "
        case .delete: strip.question = String(strip.question.dropLast())
        case .enter: takeAnswer()
        case .numbers: keys.page = .math
        case .shift, .symbols, .letters, .language: return false
        }
        return true
    }

    /// The same for holding delete.
    func takeErase(word: Bool) -> Bool {
        if let search {
            search.question = word ? "" : String(search.question.dropLast())
            return true
        }
        guard strip.open == .bar else { return false }
        strip.question = word ? "" : String(strip.question.dropLast())
        return true
    }

    /// What's typed goes to the bar or the search, not into the text.
    var takesKeys: Bool { strip.open == .bar || search != nil }

    private func takeAnswer() {
        guard case .number(let number)? = Maths.answer(strip.question) else { return }
        type(number)
        open(nil)
    }

    // MARK: Themes

    private func wear(_ new: Theme, from card: UIView) {
        feel.key(.other)
        let place = card.convert(CGPoint(x: card.bounds.midX, y: card.bounds.midY), to: backdrop)
        Remembered.theme = new
        theme = Remembered.theme
        paint(from: place)
        showPanel()
    }

    /// The color, and a button for everything else there is to choose. Each tap goes on to the next one.
    private func tuning() -> UIView {
        let id = theme.id
        let buttons = (Theme.choices[id] ?? []).enumerated().map { i, choice in
            let button = UIButton(type: .custom)
            button.setTitle(choice.names[theme.picks[i]], for: .normal)
            button.setTitleColor(theme.text, for: .normal)
            button.titleLabel?.font = theme.font(14, .medium)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.backgroundColor = theme.key
            button.layer.cornerRadius = theme.corner
            button.layer.cornerCurve = .continuous
            button.accessibilityIdentifier = "choice\(i)"
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                feel.key(.other)
                var picks = Remembered.picks(of: id)
                picks[i] = (picks[i] + 1) % choice.names.count
                Remembered.setPicks(picks, of: id)
                theme = Remembered.theme
                paint()
                showPanel()
            }, for: .touchUpInside)
            return button
        }
        let row = UIStackView(arrangedSubviews: [hueSlider()] + buttons)
        row.spacing = 6
        row.distribution = .fillEqually
        row.semanticContentAttribute = .forceLeftToRight
        return row
    }

    private func hueSlider() -> UIView {
        let slider = HueSlider(theme.hue)
        slider.addAction(UIAction { [weak self, weak slider] _ in
            // Everything changes along with the finger, but not on every single step of it.
            guard let self, let slider, Date().timeIntervalSince(lastHue) > 0.08 else { return }
            lastHue = Date()
            wear(hue: slider.hue)
        }, for: .valueChanged)
        slider.addAction(UIAction { [weak self, weak slider] _ in
            guard let self, let slider else { return }
            wear(hue: slider.hue)
            showPanel()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .editingDidEnd])
        return slider
    }

    private func wear(hue: Double) {
        Remembered.setHue(hue, of: theme.id)
        theme = Remembered.theme
        paint()
    }

    private func paint(from place: CGPoint? = nil) {
        backdrop.wear(theme, from: place)
        sparks.theme = theme
        peeker.mood = theme.nyx
        strip.theme = theme
        keys.theme = theme
    }

    /// For the app to show: iOS ends a keyboard that takes too much, and nine scenes at once is the most this one does.
    private func noteMemory() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [shelf] in
            var facts = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let result = withUnsafeMutablePointer(to: &facts) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
            }
            guard result == KERN_SUCCESS else { return }
            try? shelf?.write("\(facts.phys_footprint / 1_048_576) MB used, \(os_proc_available_memory() / 1_048_576) MB left", memoryUse)
        }
    }
}
