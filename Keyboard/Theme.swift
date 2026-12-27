import UIKit

/// The colors of the whole keyboard. Apple's own look is one of them, and the first.
struct Theme {
    let id: String, name: String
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
    /// Stage: a colored light under every key, from red on the left to pink on the right.
    var hasLights = false

    func font(_ size: Double, _ weight: UIFont.Weight = .regular) -> UIFont {
        isMono ? .monospacedSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
    }

    static let lights = [0xff3b5c, 0xff7a2e, 0xffc233, 0xb8f03c, 0x3ce07f, 0x2ee0d2, 0x3aa7ff, 0x5b6bff, 0xa35bff, 0xff52c8].map(UIColor.init(hex:))
}

extension Theme {
    static let apple = Theme(
        id: "apple", name: "Like Apple's",
        key: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.17)), function: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.17)),
        pressed: .modes(light: UIColor(white: 0.78, alpha: 1), dark: UIColor(white: 1, alpha: 0.34)), text: .label,
        accent: .systemBlue, onAccent: .white,
        panel: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.12)), dim: .secondaryLabel,
        popup: .modes(light: .white, dark: UIColor(white: 1, alpha: 0.13)), popupText: .label, blursPopup: true)

    static let midnight = Theme(
        id: "midnight", name: "Midnight Moon", board: UIColor(hex: 0x14172e),
        key: UIColor(hex: 0x333965), function: UIColor(hex: 0x22264a), pressed: UIColor(hex: 0x4d5590), text: UIColor(hex: 0xf3f3ff),
        accent: UIColor(hex: 0xcbbcff), onAccent: UIColor(hex: 0x1a1436),
        panel: UIColor(hex: 0x22264a), dim: UIColor(hex: 0xaeb3d9),
        popup: UIColor(hex: 0xcbbcff), popupText: UIColor(hex: 0x1a1436))

    static let glass = Theme(
        id: "glass", name: "Clear Glass", board: UIColor(hex: 0xcfe0ee),
        key: UIColor(white: 1, alpha: 0.82), function: UIColor(white: 1, alpha: 0.5), pressed: UIColor(hex: 0xa9c4da), text: UIColor(hex: 0x10141c),
        accent: UIColor(hex: 0x0b4fb8), onAccent: .white,
        panel: UIColor(white: 1, alpha: 0.72), dim: UIColor(hex: 0x3b4656),
        popup: .white, popupText: UIColor(hex: 0x10141c), corner: 13)

    static let stage = Theme(
        id: "stage", name: "Stage", board: UIColor(hex: 0x0b0b0b),
        key: UIColor(hex: 0x1b1b1b), function: UIColor(hex: 0x141414), pressed: UIColor(hex: 0x3a3a3a), text: .white,
        accent: UIColor(hex: 0xffb42e), onAccent: UIColor(hex: 0x1c1200),
        panel: UIColor(hex: 0x1b1b1b), dim: UIColor(hex: 0xb3aea6),
        popup: .white, popupText: UIColor(hex: 0x060606), corner: 8, hasLights: true)

    static let terminal = Theme(
        id: "terminal", name: "Terminal", board: UIColor(hex: 0x061509),
        key: UIColor(hex: 0x0b2414), function: UIColor(hex: 0x061509), pressed: UIColor(hex: 0x1f5a35), text: UIColor(hex: 0x8dffae),
        accent: UIColor(hex: 0x5dff8f), onAccent: UIColor(hex: 0x03200d),
        panel: UIColor(hex: 0x0b2414), dim: UIColor(hex: 0x79c892),
        popup: UIColor(hex: 0x5dff8f), popupText: UIColor(hex: 0x03200d), corner: 3, edge: UIColor(hex: 0x1f5a35), isMono: true)

    /// One color for everything, picked by hue from 0 to 1.
    static func own(_ hue: Double) -> Theme {
        func shade(_ saturation: Double, _ brightness: Double) -> UIColor { UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1) }
        return Theme(
            id: "own", name: "Your own, tap for a new color", board: shade(0.6, 0.17),
            key: shade(0.5, 0.4), function: shade(0.55, 0.27), pressed: shade(0.45, 0.56), text: shade(0.03, 1),
            accent: shade(0.35, 1), onAccent: shade(0.8, 0.15),
            panel: shade(0.55, 0.27), dim: shade(0.15, 0.85),
            popup: shade(0.35, 1), popupText: shade(0.8, 0.15))
    }

    static func all(hue: Double) -> [Theme] { [apple, midnight, glass, stage, terminal, own(hue)] }
}

/// What this keyboard remembers by itself. It's the keyboard's own storage, so it works without Full Access.
enum Remembered {
    private static let store = UserDefaults.standard

    static var hue: Double {
        get { store.object(forKey: "hue") as? Double ?? 0.55 }
        set { store.set(newValue, forKey: "hue") }
    }
    static var theme: Theme {
        get { Theme.all(hue: hue).first { $0.id == store.string(forKey: "theme") } ?? .apple }
        set { store.set(newValue.id, forKey: "theme") }
    }
    /// The newest first.
    static var emoji: [String] {
        get { store.stringArray(forKey: "emoji") ?? [] }
        set { store.set(Array(newValue.prefix(24)), forKey: "emoji") }
    }
}

extension UIColor {
    convenience init(hex: Int) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
    }

    static func modes(light: UIColor, dark: UIColor) -> UIColor { UIColor { $0.userInterfaceStyle == .dark ? dark : light } }
}
