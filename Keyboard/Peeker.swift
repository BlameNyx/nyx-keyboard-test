import UIKit

/// Nyx, who looks over the keys between two tools of the strip. She ducks when words need the space, hops a little with the keys,
/// and falls asleep when nobody types. Like the scenes, she's moved by Core Animation.
final class Peeker: UIView {
    enum Mood: Int { case sleepy, smug, headphones }

    var mood: Mood? { didSet { if mood != oldValue { draw() } } }
    var isStill = false { didSet { if isStill != oldValue { draw() } } }
    /// Words, a search or the bar are where she would be.
    var isBusy = false { didSet { if isBusy != oldValue { rise() } } }

    /// In the units of the drawings below. Her hands lie on the lower edge.
    private static let box = CGSize(width: 56, height: 42)
    private static let nap = 7.0
    private let body = CALayer(), awake = CALayer(), asleep = CALayer()
    private var waiting: Timer?
    private var lastHop = Date.distantPast
    private var builtFor = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.addSublayer(body)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtFor { draw() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Animations end when a view leaves the screen.
        if window != nil { draw() } else { waiting?.invalidate() }
    }

    /// The middle of the empty place between two tools.
    private var place: CGPoint {
        let count = Double(Tool.allCases.count), left = (count / 2).rounded(.down) / count
        let scale = bounds.height / Self.box.height
        return CGPoint(x: Apple.side + (bounds.width - 2 * Apple.side) * left, y: bounds.height - Self.box.height * scale / 2)
    }
    private var ducked: CGPoint { CGPoint(x: place.x, y: place.y + bounds.height + 4) }

    private func draw() {
        waiting?.invalidate()
        builtFor = bounds.size
        quietly {
            for part in [body, awake, asleep] { part.removeAllAnimations(); part.sublayers?.forEach { $0.removeFromSuperlayer() } }
            guard let mood, bounds.height > 0, window != nil else { return }
            let scale = bounds.height / Self.box.height
            body.bounds = CGRect(origin: .zero, size: Self.box)
            body.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            body.position = isBusy ? ducked : place
            add(Self.head, to: body)
            for eyes in [awake, asleep] { eyes.frame = body.bounds; body.addSublayer(eyes) }
            add(Self.eyes(mood), to: awake)
            add(Self.closed, to: asleep)
            add(Self.front + (mood == .headphones ? Self.headphones : Self.star) + Self.hands, to: body)
            if !isStill {
                // A blink now and then.
                for (part, open) in [(awake, 1.0), (asleep, 0.0)] {
                    let blink = CAKeyframeAnimation(keyPath: "opacity")
                    blink.values = [open, 1 - open, open]
                    blink.keyTimes = [0, 0.94, 0.97, 1]
                    blink.calculationMode = .discrete
                    blink.duration = 4.3
                    blink.repeatCount = .infinity
                    blink.isRemovedOnCompletion = false
                    part.add(blink, forKey: "blink")
                }
            }
        }
        wake()
    }

    private func quietly(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    private func rise() {
        guard mood != nil else { return }
        let goal = isBusy ? ducked : place
        if !isStill {
            let move = CASpringAnimation(keyPath: "position")
            move.damping = isBusy ? 30 : 13
            move.stiffness = 220
            move.fromValue = body.presentation()?.position ?? body.position
            move.toValue = goal
            move.duration = move.settlingDuration
            body.add(move, forKey: "rise")
        }
        quietly { body.position = goal }
        wake()
    }

    /// A key was pressed.
    func hop() {
        guard mood != nil else { return }
        wake()
        guard !isStill, !isBusy, Date().timeIntervalSince(lastHop) > 0.25 else { return }
        lastHop = Date()
        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hop.values = [0, 3, 0]
        hop.duration = 0.2
        body.add(hop, forKey: "hop")
    }

    private func wake() {
        waiting?.invalidate()
        guard mood != nil, window != nil else { return }
        body.sublayers?.filter { $0.name == "z" }.forEach { $0.removeFromSuperlayer() }
        quietly { (awake.opacity, asleep.opacity) = (1, 0) }
        if awake.speed == 0 { for part in [awake, asleep] { part.speed = 1 } }
        guard !isBusy else { return }
        let timer = Timer(timeInterval: Self.nap, repeats: false) { [weak self] _ in self?.sleep() }
        RunLoop.main.add(timer, forMode: .common)
        waiting = timer
    }

    private func sleep() {
        quietly {
            for part in [awake, asleep] { part.removeAnimation(forKey: "blink") }
            (awake.opacity, asleep.opacity) = (0, 1)
            for i in 0 ..< (isStill ? 1 : 2) {
                let z = CATextLayer()
                z.name = "z"
                z.string = "z"
                z.font = UIFont.systemFont(ofSize: 10, weight: .bold)
                z.fontSize = i == 0 ? 11 : 8
                z.foregroundColor = UIColor.white.cgColor
                z.contentsScale = 6
                z.frame = CGRect(x: 48, y: 6, width: 10, height: 14)
                body.addSublayer(z)
                guard !isStill else { continue }
                z.opacity = 0
                for (key, values) in [("opacity", [0.0, 0.9, 0.0]), ("transform.translation.y", [8.0, 0.0, -10.0]), ("transform.translation.x", [0.0, 4.0, 1.0])] {
                    let float = CAKeyframeAnimation(keyPath: key)
                    float.values = values
                    float.duration = 3
                    float.timeOffset = Double(i) * 1.5
                    float.repeatCount = .infinity
                    float.isRemovedOnCompletion = false
                    z.add(float, forKey: key)
                }
            }
        }
    }

    // MARK: How she looks

    private struct Shape { let color: Int, path: CGPath; var line = 0.0 }

    private func add(_ shapes: [Shape], to host: CALayer) {
        for shape in shapes {
            let part = CAShapeLayer()
            part.path = shape.path
            part.contentsScale = 3
            part.fillColor = shape.line > 0 ? nil : UIColor(hex: shape.color).cgColor
            part.strokeColor = shape.line > 0 ? UIColor(hex: shape.color).cgColor : nil
            part.lineWidth = shape.line
            part.lineCap = .round
            host.addSublayer(part)
        }
    }

    private static func dot(_ color: Int, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> Shape {
        Shape(color: color, path: CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2), transform: nil))
    }

    /// Letters and numbers like in an SVG path: M, L, C, Q and Z.
    private static func path(_ color: Int, _ text: String, line: Double = 0) -> Shape {
        let path = CGMutablePath()
        var kind = "", numbers: [Double] = []
        func point(_ i: Int) -> CGPoint { CGPoint(x: numbers[i], y: numbers[i + 1]) }
        for part in text.split(separator: " ").map(String.init) {
            if let number = Double(part) { numbers.append(number) } else { kind = part; numbers = [] }
            switch (kind, numbers.count) {
            case ("M", 2): path.move(to: point(0))
            case ("L", 2): path.addLine(to: point(0))
            case ("Q", 4): path.addQuadCurve(to: point(2), control: point(0))
            case ("C", 6): path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case ("Z", _): path.closeSubpath()
            default: continue
            }
            numbers = []
        }
        return Shape(color: color, path: path, line: line)
    }

    private static let head = [
        path(0x2b1b4d, "M 5 48 C 1 30 4 4 28 4 C 52 4 55 30 51 48 Z"),
        dot(0xffe3d6, 28, 30, 17.5, 16), dot(0xff9db0, 16.5, 36, 3.4, 2), dot(0xff9db0, 39.5, 36, 3.4, 2),
    ]
    private static func eyes(_ mood: Mood) -> [Shape] {
        var all = [20.0, 36].flatMap { x in [dot(0x3b2370, x, 30.5, 3.7, 4.8), dot(0xa77bff, x, 32.6, 2.4, 2.3), dot(0xffffff, x + 1.5, 28.4, 1.4, 1.6)] }
        switch mood {
        case .sleepy: // heavy lids
            all += [path(0xffe3d6, "M 15 25 L 25 25 L 25 30 L 15 30 Z"), path(0xffe3d6, "M 31 25 L 41 25 L 41 30 L 31 30 Z"),
                    path(0x3b2370, "M 15.8 30 L 24.2 30", line: 1.3), path(0x3b2370, "M 31.8 30 L 40.2 30", line: 1.3), dot(0xc4566e, 28, 38, 1.3, 1.1)]
        case .smug:
            all += [path(0xffe3d6, "M 15 25 L 25 25 L 25 29.6 L 15 27.4 Z"), path(0xffe3d6, "M 31 25 L 41 25 L 41 27.4 L 31 29.6 Z"),
                    path(0x3b2370, "M 15.8 27.4 L 24.4 29.6", line: 1.3), path(0x3b2370, "M 40.2 27.4 L 31.6 29.6", line: 1.3),
                    path(0xc4566e, "M 25 37.6 Q 29 39.6 31.6 36", line: 1.2)]
        case .headphones: all.append(path(0xc4566e, "M 25.8 37 Q 28 39.6 30.2 37 Q 28 38 25.8 37 Z"))
        }
        return all
    }
    private static let closed = [
        path(0x3b2370, "M 16.4 31 Q 20 34.4 23.6 31", line: 1.4), path(0x3b2370, "M 32.4 31 Q 36 34.4 39.6 31", line: 1.4), dot(0xc4566e, 28, 37.6, 1.1, 1),
    ]
    private static let front = [path(0x3d2768, """
        M 8 30 C 7 12 16 6 28 6 C 41 6 49 12 48 30 C 46 24 43 20 40 17 C 40 21 39 23 37 25 C 36 21 34 18 31 16 C 30 20 27 23 23 25 \
        C 23 22 23 20 22 18 C 17 20 11 24 8 30 Z
        """)]
    private static let star = [path(0xffe08a, "M 41 9 L 42.8 12.8 L 47 13.3 L 43.9 16.2 L 44.7 20.3 L 41 18.2 L 37.3 20.3 L 38.1 16.2 L 35 13.3 L 39.2 12.8 Z")]
    private static let headphones = [
        path(0xd9cdf5, "M 6 26 C 5 -4 51 -4 50 26", line: 2.6), dot(0xd9cdf5, 6.4, 29, 4, 6.4), dot(0xd9cdf5, 49.6, 29, 4, 6.4),
        dot(0xa77bff, 5.4, 29, 2.2, 4.2), dot(0xa77bff, 50.6, 29, 2.2, 4.2),
    ]
    private static let hands = [12.0, 44].flatMap { [dot(0xe8b9a8, $0, 41, 5, 4.2), dot(0xffe3d6, $0, 41, 4.4, 3.6)] }
}
