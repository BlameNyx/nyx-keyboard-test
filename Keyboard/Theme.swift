import UIKit

/// The colors of the whole keyboard. Apple's own look is one of them, and the first.
struct Theme {
    let id: String, name: String
    var scene = SceneView.Kind.none
    /// Only for the ones with a color of your own.
    var hue = 0.0
    /// For the ones with more to choose: what's chosen in each of `Theme.choices`.
    var picks: [Int] = []
    /// Behind the keys. Nothing means iOS's own background.
    var board: UIColor?
    var key: UIColor, function: UIColor, pressed: UIColor, text: UIColor
    var accent: UIColor, onAccent: UIColor
    /// Cards in the panels, and the smaller text on them.
    var panel: UIColor, dim: UIColor
    var popup: UIColor, popupText: UIColor
    var corner = Apple.corner
    /// A line around every key.
    var edge: UIColor?
    var isMono = false
    /// The pop-up is see-through, and `popup` only tints it.
    var blursPopup = false
    /// Dark letters on a light scene.
    var isLight: Bool {
        var white: CGFloat = 1
        text.getWhite(&white, alpha: nil)
        return white < 0.5
    }
    /// Stage: a colored light under every key, from red on the left to pink on the right.
    var hasLights = false

    func font(_ size: Double, _ weight: UIFont.Weight = .regular) -> UIFont {
        isMono ? .monospacedSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
    }

    static let lights = [0xff3b5c, 0xff7a2e, 0xffc233, 0xb8f03c, 0x3ce07f, 0x2ee0d2, 0x3aa7ff, 0x5b6bff, 0xa35bff, 0xff52c8].map { UIColor(hex: $0) }

    /// `x` goes from 0 on the left to 1 on the right.
    static func light(at x: Double) -> UIColor { lights[min(max(Int(x * 10), 0), 9)] }
}

extension Theme {
    static let apple = Theme(
        id: "apple", name: "Like Apple's",
        key: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.17)), function: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.17)),
        pressed: .modes(light: UIColor(white: 0.78, alpha: 1), dark: UIColor(white: 1, alpha: 0.33)), text: .label,
        accent: .systemBlue, onAccent: .white,
        panel: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.12)), dim: .secondaryLabel,
        popup: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.13)), popupText: .label, blursPopup: true)

    // The keys of the others are a little see-through, for what moves behind them.

    static let midnight = Theme(
        id: "midnight", name: "Midnight Moon", scene: .night, board: UIColor(hex: 0x14172e),
        key: UIColor(hex: 0x3f467a, alpha: 0.72), function: UIColor(hex: 0x1d2145, alpha: 0.78), pressed: UIColor(hex: 0x7079c0), text: UIColor(hex: 0xf3f3ff),
        accent: UIColor(hex: 0xcbbcff), onAccent: UIColor(hex: 0x1a1436),
        panel: UIColor(hex: 0x22264a, alpha: 0.88), dim: UIColor(hex: 0xb9bee0),
        popup: UIColor(hex: 0xcbbcff), popupText: UIColor(hex: 0x1a1436))

    static let glass = Theme(
        id: "glass", name: "Clear Glass", scene: .glass, board: UIColor(hex: 0xcfe0ee),
        key: UIColor(white: 1, alpha: 0.6), function: UIColor(white: 1, alpha: 0.36), pressed: UIColor(white: 1, alpha: 0.95), text: UIColor(hex: 0x10141c),
        accent: UIColor(hex: 0x0b4fb8), onAccent: .white,
        panel: UIColor(white: 1, alpha: 0.72), dim: UIColor(hex: 0x3b4656),
        popup: .white, popupText: UIColor(hex: 0x10141c), corner: 13, edge: UIColor(white: 1, alpha: 0.75))

    static let stage = Theme(
        id: "stage", name: "Stage", scene: .stage, board: UIColor(hex: 0x0b0b0b),
        key: UIColor(hex: 0x2a2930, alpha: 0.82), function: UIColor(hex: 0x0e0d10, alpha: 0.82), pressed: UIColor(hex: 0x5a5a5a), text: .white,
        accent: UIColor(hex: 0xffb42e), onAccent: UIColor(hex: 0x1c1200),
        panel: UIColor(hex: 0x1b1b1b, alpha: 0.9), dim: UIColor(hex: 0xc4bfb7),
        popup: .white, popupText: UIColor(hex: 0x060606), corner: 8, edge: UIColor(white: 1, alpha: 0.12), hasLights: true)

    static let terminal = Theme(
        id: "terminal", name: "Terminal", scene: .rain, board: UIColor(hex: 0x061509),
        key: UIColor(hex: 0x0b2414, alpha: 0.82), function: UIColor(hex: 0x04100a, alpha: 0.82), pressed: UIColor(hex: 0x2f8a52), text: UIColor(hex: 0x8dffae),
        accent: UIColor(hex: 0x5dff8f), onAccent: UIColor(hex: 0x03200d),
        panel: UIColor(hex: 0x0b2414, alpha: 0.92), dim: UIColor(hex: 0x79c892),
        popup: UIColor(hex: 0x5dff8f), popupText: UIColor(hex: 0x03200d), corner: 3, edge: UIColor(hex: 0x1f5a35), isMono: true)

    static let sea = Theme(
        id: "sea", name: "Deep Sea", scene: .sea, board: UIColor(hex: 0x05405e),
        key: UIColor(hex: 0x1f86a3, alpha: 0.62), function: UIColor(hex: 0x021b2e, alpha: 0.62), pressed: UIColor(hex: 0x2f9db5), text: UIColor(hex: 0xeafffb),
        accent: UIColor(hex: 0x7ff0e0), onAccent: UIColor(hex: 0x02252e),
        panel: UIColor(hex: 0x04344e, alpha: 0.9), dim: UIColor(hex: 0xa6d8de),
        popup: UIColor(hex: 0x7ff0e0), popupText: UIColor(hex: 0x02252e), corner: 12, edge: UIColor(hex: 0xb8fff4, alpha: 0.22))

    static let sunset = Theme(
        id: "sunset", name: "Neon Drive", scene: .sunset, board: UIColor(hex: 0x1a0633),
        key: UIColor(hex: 0x2c0d4d, alpha: 0.76), function: UIColor(hex: 0x16042b, alpha: 0.8), pressed: UIColor(hex: 0x8a2fb0), text: UIColor(hex: 0xffeaff),
        accent: UIColor(hex: 0x35f2ff), onAccent: UIColor(hex: 0x04222b),
        panel: UIColor(hex: 0x220840, alpha: 0.9), dim: UIColor(hex: 0xd6b3e6),
        popup: UIColor(hex: 0xff4fb0), popupText: UIColor(hex: 0x1a0633), corner: 7, edge: UIColor(hex: 0xff4fb0, alpha: 0.45))

    static let petals = Theme(
        id: "petals", name: "Falling Petals", scene: .petals, board: UIColor(hex: 0x3d1427),
        key: UIColor(hex: 0x8a3459, alpha: 0.7), function: UIColor(hex: 0x4d1830, alpha: 0.76), pressed: UIColor(hex: 0xc4608a), text: UIColor(hex: 0xffeef0),
        accent: UIColor(hex: 0xffb199), onAccent: UIColor(hex: 0x3a0f16),
        panel: UIColor(hex: 0x5c1f3a, alpha: 0.9), dim: UIColor(hex: 0xf0c4cf),
        popup: UIColor(hex: 0xffb199), popupText: UIColor(hex: 0x3a0f16), corner: 14)

    /// One color for everything, picked by hue from 0 to 1.
    static func own(_ hue: Double) -> Theme {
        func shade(_ saturation: Double, _ brightness: Double, _ alpha: Double = 1) -> UIColor {
            UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
        }
        return Theme(
            id: "own", name: "Your own", scene: .aurora, hue: hue, board: shade(0.6, 0.17),
            key: shade(0.6, 0.3, 0.72), function: shade(0.65, 0.18, 0.78), pressed: shade(0.45, 0.66), text: shade(0.03, 1),
            accent: shade(0.35, 1), onAccent: shade(0.8, 0.15),
            panel: shade(0.6, 0.22, 0.9), dim: shade(0.12, 0.88),
            popup: shade(0.35, 1), popupText: shade(0.8, 0.15))
    }

    /// Dark, with keys in the shade of one color.
    private static func shaded(_ id: String, _ name: String, _ scene: SceneView.Kind, _ hue: Double, _ picks: [Int], accent: Double? = nil, key: Double, corner: Double) -> Theme {
        func shade(_ saturation: Double, _ brightness: Double, _ alpha: Double = 1) -> UIColor {
            UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: alpha)
        }
        let light = UIColor(hue: accent ?? hue, saturation: 0.35, brightness: 1, alpha: 1), ink = UIColor(hue: accent ?? hue, saturation: 0.8, brightness: 0.15, alpha: 1)
        return Theme(
            id: id, name: name, scene: scene, hue: accent ?? hue, picks: picks, board: shade(0.55, 0.14),
            key: shade(0.42, 0.42, key), function: shade(0.55, 0.16, key + 0.08), pressed: shade(0.35, 0.75), text: shade(0.03, 1),
            accent: light, onAccent: ink, panel: shade(0.5, 0.2, 0.9), dim: shade(0.12, 0.88), popup: light, popupText: ink, corner: corner)
    }

    /// The slider colors the lights of the city.
    static func rainy(_ hue: Double, _ picks: [Int]) -> Theme { shaded("rainy", "Rainy Window", .window, 0.6, picks, accent: hue, key: 0.6, corner: 11) }
    static func room(_ hue: Double, _ picks: [Int]) -> Theme { shaded("room", "Nyx's Room", .room, hue, picks, key: 0.62, corner: 12) }
    /// The slider colors the monitor.
    static func lofi(_ hue: Double, _ picks: [Int]) -> Theme { shaded("lofi", "3 AM", .lofi, 0.69, picks, accent: hue, key: 0.6, corner: 9) }

    /// Next to the color, for the themes that have more. The first number is what they start with.
    static let choices: [String: [(start: Int, names: [String])]] = [
        "rainy": [(1, ["Drizzle", "Rain", "Storm"])],
        "room": [(1, ["Few stars", "Stars", "All the stars"]), (0, ["Sleepy", "Smug", "Headphones", "No Nyx"])],
        "lofi": [(0, ["Rain", "Clear night"])],
    ]
    /// The color that the ones with a slider start with.
    static let hues = ["own": 0.55, "rainy": 0.09, "room": 0.73, "lofi": 0.52]

    static var all: [Theme] {
        func made(_ id: String, _ make: (Double, [Int]) -> Theme) -> Theme { make(Remembered.hue(of: id), Remembered.picks(of: id)) }
        return [apple, midnight, glass, stage, terminal, sea, sunset, petals, own(Remembered.hue(of: "own")), made("room", room), made("lofi", lofi), made("rainy", rainy)]
    }

    /// Who looks over the keys.
    var nyx: Peeker.Mood? {
        switch scene {
        case .room: picks.count > 1 ? Peeker.Mood(rawValue: picks[1]) : nil
        case .lofi: .headphones
        default: nil
        }
    }
}

/// What this keyboard remembers by itself. It's the keyboard's own storage, so it works without Full Access.
enum Remembered {
    private static let store = UserDefaults.standard

    /// The first theme with a slider was "own", so its color has the short name.
    private static func hueKey(_ id: String) -> String { id == "own" ? "hue" : "hue-" + id }
    static func hue(of id: String) -> Double { store.object(forKey: hueKey(id)) as? Double ?? Theme.hues[id] ?? 0 }
    static func setHue(_ hue: Double, of id: String) { store.set(hue, forKey: hueKey(id)) }

    static func picks(of id: String) -> [Int] {
        let all = Theme.choices[id] ?? [], kept = store.array(forKey: "picks-" + id) as? [Int] ?? []
        return all.enumerated().map { i, choice in kept.indices.contains(i) && choice.names.indices.contains(kept[i]) ? kept[i] : choice.start }
    }
    static func setPicks(_ picks: [Int], of id: String) { store.set(picks, forKey: "picks-" + id) }
    static var theme: Theme {
        get { Theme.all.first { $0.id == store.string(forKey: "theme") } ?? .apple }
        set { store.set(newValue.id, forKey: "theme") }
    }
    /// The language of the letters when they were last changed with the language key.
    static var language: Page {
        get { store.string(forKey: "language") == "he" ? .hebrew : .english }
        set { store.set(newValue == .hebrew ? "he" : "en", forKey: "language") }
    }
    /// The newest first.
    static var emoji: [String] {
        get { store.stringArray(forKey: "emoji") ?? [] }
        set { store.set(Array(newValue.prefix(32)), forKey: "emoji") }
    }
    /// A full screen of them, like Apple's: what's missing is filled up with what people send most.
    static var recent: [String] {
        let own = emoji, bare = Set(own.map(Tone.bare))
        return Array((own + EmojiWords.common.filter { !bare.contains(Tone.bare($0)) }.map(worn)).prefix(32))
    }
    /// Moves it to the front, in the tone it has now.
    static func use(_ used: String) { emoji = [used] + emoji.filter { Tone.bare($0) != Tone.bare(used) } }

    /// Every emoji keeps its own skin tone, like on Apple's keyboard.
    private static var tones: [String: Int] {
        get { store.dictionary(forKey: "tones") as? [String: Int] ?? [:] }
        set { store.set(newValue, forKey: "tones") }
    }
    static func tone(of emoji: String) -> Int { tones[Tone.bare(emoji)] ?? 0 }
    static func setTone(_ tone: Int, of emoji: String) { tones[Tone.bare(emoji)] = tone == 0 ? nil : tone }
    /// The plain emoji in the tone it was last given.
    static func worn(_ emoji: String) -> String { Tone.has(emoji) ? Tone.wear(emoji, tone(of: emoji)) : emoji }
}

extension UIColor {
    convenience init(hex: Int, alpha: Double = 1) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
    }

    static func modes(light: UIColor, dark: UIColor) -> UIColor { UIColor { $0.userInterfaceStyle == .dark ? dark : light } }
}
