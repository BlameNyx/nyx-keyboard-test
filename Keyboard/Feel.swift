import AudioToolbox
import UIKit

/// The click and the tap under the finger. The app has a switch for each.
final class Feel {
    enum Sound: SystemSoundID { case letter = 1104, delete = 1155, other = 1156 }

    var hasFullAccess = false
    private let view: UIView
    private var tap: UIFeedbackGenerator
    private let queue = DispatchQueue(label: "click", qos: .userInteractive)
    private var sounds = true, haptics = true

    init(_ view: UIView) {
        self.view = view
        tap = UIImpactFeedbackGenerator(style: .light, view: view)
    }

    /// Before the first key, so that the first tap isn't late.
    func wake(_ shelf: Shelf?) {
        let settings = shelf.flatMap { UserDefaults(suiteName: $0.group) }
        sounds = !(settings?.bool(forKey: noSounds) ?? false)
        haptics = !(settings?.bool(forKey: noHaptics) ?? false)
        tap = switch settings?.string(forKey: vibration) {
        case "Soft": UIImpactFeedbackGenerator(style: .soft, view: view)
        case "Medium": UIImpactFeedbackGenerator(style: .medium, view: view)
        case "Rigid": UIImpactFeedbackGenerator(style: .rigid, view: view)
        case "Tick": UISelectionFeedbackGenerator(view: view)
        default: UIImpactFeedbackGenerator(style: .light, view: view)
        }
        if haptics { tap.prepare() }
    }

    func key(_ sound: Sound) {
        if haptics { give(1) }
        #if !targetEnvironment(simulator) // Tests would click through the Mac's speakers.
        guard sounds else { return }
        // Apple's three key sounds. Like all system sounds they keep quiet on silent.
        if hasFullAccess { queue.async { AudioServicesPlaySystemSound(sound.rawValue) } }
        else { UIDevice.current.playInputClick() }
        #endif
    }

    /// For the moment that holding space turns the keys into a trackpad.
    func bump() { if haptics { give(0.7) } }

    private func give(_ strength: Double) {
        if let tap = tap as? UIImpactFeedbackGenerator { tap.impactOccurred(intensity: strength) }
        (tap as? UISelectionFeedbackGenerator)?.selectionChanged()
        tap.prepare()
    }
}

/// iOS only plays input clicks for the input view itself, not for a view in it.
final class Board: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
