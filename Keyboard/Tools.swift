import os
import UIKit

/// The strip and what opens from it. The controller gives it the keys first, and types whatever it doesn't take.
final class Tools {
    let strip = StripView()
    let panel = PanelView()
    let backdrop: Backdrop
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

    init(keys: KeysView, feel: Feel) {
        self.keys = keys
        self.feel = feel
        theme = Remembered.theme
        backdrop = Backdrop(theme)
        sparks = Sparks(under: backdrop.flashes.layer, over: keys.effects.layer)
        keys.touched = { [sparks] in sparks.hit($0) }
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
        keys.isStill = isStill
        snippets = shelf?.loadSnippets() ?? Snippet.first
        open(nil)
    }

    private func open(_ tool: Tool?) {
        let wasBar = strip.open == .bar
        strip.open = tool
        strip.question = ""
        if tool == .bar { keys.page = .math } else if wasBar { keys.page = keys.language }
        showPanel()
        guard let tool, !isStill else { return }
        strip.hop(tool)
        panel.rise()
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
            let themes = ThemesPanel(Theme.all(hue: Remembered.hue), current: theme, isStill: isStill) { [weak self] in self?.wear($0, from: $1) }
            panel.show(themes, middle: theme.id == "own" ? hueSlider() : nil, theme: theme, language: language)
            panel.layoutIfNeeded()
            themes.showChosen()
            noteMemory()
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

    private func wear(_ new: Theme, from card: UIView) {
        feel.key(.other)
        let place = card.convert(CGPoint(x: card.bounds.midX, y: card.bounds.midY), to: backdrop)
        Remembered.theme = new
        theme = Remembered.theme
        paint(from: place)
        showPanel()
    }

    private func hueSlider() -> UIView {
        let slider = HueSlider(Remembered.hue)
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
        Remembered.hue = hue
        theme = Remembered.theme
        paint()
    }

    private func paint(from place: CGPoint? = nil) {
        backdrop.wear(theme, from: place)
        sparks.theme = theme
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
