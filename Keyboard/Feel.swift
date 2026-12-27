import AudioToolbox
import UIKit

/// The click and the tap under the finger. The app has a switch for each.
final class Feel {
    enum Sound: SystemSoundID { case letter = 1104, delete = 1155, other = 1156 }

    var hasFullAccess = false
    private let tap: UIImpactFeedbackGenerator
    private let queue = DispatchQueue(label: "click", qos: .userInteractive)
    private var sounds = true, haptics = true

    init(_ view: UIView) { tap = UIImpactFeedbackGenerator(style: .light, view: view) }

    /// Before the first key, so that the first tap isn't late.
    func wake(_ shelf: Shelf?) {
        let settings = shelf.flatMap { UserDefaults(suiteName: $0.group) }
        sounds = !(settings?.bool(forKey: noSounds) ?? false)
        haptics = !(settings?.bool(forKey: noHaptics) ?? false)
        if haptics { tap.prepare() }
    }

    func key(_ sound: Sound) {
        if haptics { tap.impactOccurred(); tap.prepare() }
        guard sounds else { return }
        // Apple's three key sounds. Like all system sounds they keep quiet on silent.
        if hasFullAccess { queue.async { AudioServicesPlaySystemSound(sound.rawValue) } }
        else { UIDevice.current.playInputClick() }
    }

    /// For the moment that holding space turns the keys into a trackpad.
    func bump() { if haptics { tap.impactOccurred(intensity: 0.7); tap.prepare() } }
}

/// iOS only plays input clicks for the input view itself, not for a view in it.
final class Board: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}
