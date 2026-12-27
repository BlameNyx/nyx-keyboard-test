import UIKit

/// Draws the keys and turns touches into them. A touch between two keys goes to the nearest one, so there are no dead gaps.
final class KeysView: UIView, UIInputViewAudioFeedback {
    var page = Page.english { didSet { if page != oldValue { rebuild() } } }
    /// The language that the language key and the space bar speak of. On the numbers page it is the one to go back to.
    var language = Page.english { didSet { if language != oldValue { rebuild() } } }
    var isShifted = false { didSet { if isShifted != oldValue { rebuild() } } }
    var press: (Key.Job) -> Void = { _ in }

    private var keys: [(key: Key, view: UIView)] = []
    private var held: [UITouch: Int] = [:]
    private var repeating: Timer?
    private var hasDeleted = false

    var enableInputClicksWhenVisible: Bool { true }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private func rebuild() {
        stopRepeating()
        held = [:]
        keys.forEach { $0.view.removeFromSuperview() }
        keys = page.keys.map { key in
            let view = face(key.job)
            view.backgroundColor = Self.fill
            view.layer.cornerRadius = Apple.corner
            view.layer.cornerCurve = .continuous
            view.isUserInteractionEnabled = false
            addSubview(view)
            return (key, view)
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let k = bounds.width / Apple.width
        for (key, view) in keys {
            view.frame = CGRect(x: key.frame.minX * k, y: key.frame.minY, width: key.frame.width * k, height: key.frame.height)
        }
    }

    // MARK: Looks

    private static let fill = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.17) : .white }
    private static let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.36) : UIColor(white: 0.78, alpha: 1) }

    private func face(_ job: Key.Job) -> UIView {
        func text(_ text: String, _ size: Double, _ name: String? = nil) -> UIView {
            let label = UILabel()
            label.text = text
            label.font = .systemFont(ofSize: size)
            label.textAlignment = .center
            label.clipsToBounds = true
            label.isAccessibilityElement = true
            label.accessibilityLabel = name ?? text
            label.accessibilityTraits = .keyboardKey
            return label
        }
        func symbol(_ symbol: String, _ name: String) -> UIView {
            let image = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19)))
            image.contentMode = .center
            image.tintColor = .label
            image.isAccessibilityElement = true
            image.accessibilityLabel = name
            image.accessibilityTraits = .keyboardKey
            return image
        }
        let hebrew = language == .hebrew
        switch job {
        case .type(let letter): return text(isShifted ? letter.uppercased() : letter, 23)
        case .shift: return symbol(isShifted ? "shift.fill" : "shift", "shift")
        case .delete: return symbol(hebrew ? "delete.right" : "delete.left", "delete")
        case .numbers: return text("123", 18)
        case .letters: return text(hebrew ? "אבג" : "ABC", 18)
        case .language: return text(hebrew ? "EN" : "עב", 18, "language")
        case .space: return text(hebrew ? "עברית" : "English", 17, "space")
        case .enter: return symbol(hebrew ? "return.right" : "return.left", "return")
        }
    }

    // MARK: Touches

    private func nearest(_ point: CGPoint) -> Int? {
        layoutIfNeeded() // new keys have no place until then
        func distance(_ frame: CGRect) -> Double {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        return keys.indices.min { distance(keys[$0].view.frame) < distance(keys[$1].view.frame) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // Fast typing: the next finger lands before the last one lifts. The last one counts first.
            for earlier in Array(held.keys) { finish(earlier) }
            guard let i = nearest(touch.location(in: self)) else { continue }
            held[touch] = i
            keys[i].view.backgroundColor = Self.pressed
            UIDevice.current.playInputClick()
            if keys[i].key.job == .delete { startRepeating() }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let old = held[touch], keys[old].key.job != .delete,
                  let new = nearest(touch.location(in: self)), new != old, keys[new].key.job != .delete else { continue }
            keys[old].view.backgroundColor = Self.fill
            keys[new].view.backgroundColor = Self.pressed
            held[touch] = new
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { touches.forEach(finish) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        stopRepeating()
        for touch in touches { if let i = held.removeValue(forKey: touch) { keys[i].view.backgroundColor = Self.fill } }
    }

    private func finish(_ touch: UITouch) {
        guard let i = held.removeValue(forKey: touch) else { return }
        let job = keys[i].key.job
        keys[i].view.backgroundColor = Self.fill
        if job == .delete {
            stopRepeating()
            if hasDeleted { return }
        }
        press(job)
    }

    /// Holding delete keeps deleting, after a short wait.
    private func startRepeating() {
        stopRepeating()
        hasDeleted = false
        repeating = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.repeating = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.hasDeleted = true
                self?.press(.delete)
            }
        }
    }

    private func stopRepeating() {
        repeating?.invalidate()
        repeating = nil
    }
}
