import UIKit

/// What a key press sets off: a light under the keys, and a few sparks over them, but never over the big letter.
/// Each one is a layer with one finished animation, so the key itself waits for nothing.
final class Sparks {
    var theme = Theme.apple
    var isStill = false
    private let under: CALayer, over: CALayer
    private var alive = 0
    private var dice = Dice(5)

    init(under: CALayer, over: CALayer) {
        self.under = under
        self.over = over
    }

    func hit(_ key: CGRect) {
        // Very fast typing just gets fewer sparks.
        guard theme.scene != .none, !isStill, alive < 60 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let center = CGPoint(x: key.midX, y: key.midY)
        switch theme.scene {
        case .none: break
        case .night:
            light(UIColor(hex: 0xcbbcff), at: center, 74)
            fly(6, from: key, color: UIColor(hex: 0xffe9a8), size: 9, shape: .star, reach: 46, fall: 18)
        case .glass:
            ring(key, .white, grow: 34, width: 3)
            ring(key, UIColor(hex: 0x0b4fb8).withAlphaComponent(0.6), grow: 58, width: 1.5, delay: 0.08)
        case .stage:
            let color = Theme.light(at: key.midX / max(under.bounds.width, 1))
            light(color, at: center, 92, alpha: 1)
            beam(key, color)
        case .rain:
            ring(key, UIColor(hex: 0x5dff8f), grow: 22, width: 2, corner: 3)
            light(UIColor(hex: 0x5dff8f), at: center, 66)
            fly(4, from: key, color: UIColor(hex: 0x5dff8f), size: 5, shape: .square, reach: 26, fall: 60)
        case .sea:
            ring(key, UIColor(hex: 0xb8fff4), grow: 30, width: 1.5)
            fly(5, from: key, color: UIColor(hex: 0xd8fffa), size: 9, shape: .bubble, reach: 24, fall: -70, seconds: 0.95)
        case .sunset:
            ring(key, UIColor(hex: 0x35f2ff), grow: 30, width: 2.5)
            ring(key, UIColor(hex: 0xff4fb0), grow: 54, width: 2, delay: 0.06)
            light(UIColor(hex: 0xff4fb0), at: center, 70)
        case .petals:
            light(UIColor(hex: 0xffb199), at: center, 70)
            fly(5, from: key, color: UIColor(hex: 0xffc4d2), size: 10, shape: .petal, reach: 40, fall: 44, seconds: 0.95)
        case .window: // a drop on the glass
            for (grow, delay) in [(14.0, 0.0), (30, 0.1), (48, 0.2)] { ring(key, UIColor(white: 1, alpha: 0.6), grow: grow, width: 1.4, delay: delay, corner: 20) }
            light(theme.accent, at: center, 60, alpha: 0.6)
        case .room:
            light(theme.accent, at: center, 78)
            fly(5, from: key, color: UIColor(hex: 0xffe9a8), size: 10, shape: .star, reach: 40, fall: -16, seconds: 0.9)
        case .lofi:
            light(theme.accent, at: center, 84)
            fly(2, from: key, color: theme.accent, size: 6, shape: .dot, reach: 24, fall: -40, seconds: 0.95)
        case .aurora:
            light(theme.accent, at: center, 84)
            for shift in [-0.1, 0, 0.1] {
                let hue = (theme.hue + shift + 1).truncatingRemainder(dividingBy: 1)
                fly(2, from: key, color: UIColor(hue: hue, saturation: 0.5, brightness: 1, alpha: 1), size: 7, shape: .dot, reach: 46, fall: 14)
            }
        }
    }

    // MARK: Under the keys

    private func light(_ color: UIColor, at center: CGPoint, _ radius: Double, alpha: Double = 0.8) {
        let light = SceneView.light(color, alpha, radius)
        light.position = center
        play(light, on: under, 0.5, [("opacity", [1.0, 0.0]), ("transform.scale", [0.75, 1.15])])
    }

    private func ring(_ key: CGRect, _ color: UIColor, grow: Double, width: Double, delay: Double = 0, corner: Double? = nil) {
        let ring = CAShapeLayer()
        ring.frame = key
        func path(_ out: Double) -> CGPath {
            let frame = CGRect(origin: .zero, size: key.size).insetBy(dx: -out, dy: -out)
            return UIBezierPath(roundedRect: frame, cornerRadius: (corner ?? theme.corner) + (corner == nil ? out : 0)).cgPath
        }
        ring.path = path(0)
        ring.fillColor = nil
        ring.strokeColor = color.cgColor
        ring.lineWidth = width
        play(ring, on: under, 0.55, delay: delay, [("path", [path(0), path(grow)]), ("opacity", [1.0, 0.0])])
    }

    /// Straight up from the key, like a lamp on the floor of a stage.
    private func beam(_ key: CGRect, _ color: UIColor) {
        let beam = CAGradientLayer()
        beam.colors = [color.withAlphaComponent(0).cgColor, color.withAlphaComponent(0.75).cgColor]
        beam.anchorPoint = CGPoint(x: 0.5, y: 1)
        beam.bounds = CGRect(x: 0, y: 0, width: 30, height: key.maxY + 10)
        beam.position = CGPoint(x: key.midX, y: key.maxY)
        play(beam, on: under, 0.55, [("opacity", [1.0, 0.0]), ("transform.scale.x", [0.4, 1.7])])
    }

    // MARK: Over the keys

    private enum Shape: Hashable { case star, square, bubble, petal, dot }
    private struct Look: Hashable { let shape: Shape, color: UIColor }
    private var pictures: [Look: CGImage] = [:]

    private func fly(_ count: Int, from key: CGRect, color: UIColor, size: Double, shape: Shape, reach: Double, fall: Double, seconds: Double = 0.7) {
        guard let picture = picture(Look(shape: shape, color: color)) else { return }
        for _ in 0 ..< count {
            let bit = CALayer(), side = size * dice.next(0.6, 1.2)
            bit.contents = picture
            bit.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            // From the edge of the key outwards, so that the letter on it stays clear.
            let angle = dice.next(0, .pi * 2)
            let start = CGPoint(x: key.midX + cos(angle) * key.width * 0.5, y: key.midY + sin(angle) * key.height * 0.45)
            let far = reach * dice.next(0.5, 1)
            let end = CGPoint(x: start.x + cos(angle) * far, y: start.y + sin(angle) * far + fall)
            let middle = CGPoint(x: start.x + cos(angle) * far * 0.7, y: start.y + sin(angle) * far * 0.7 + fall * 0.3)
            bit.position = start
            play(bit, on: over, seconds, [("position", [start, middle, end]), ("opacity", [1.0, 0.9, 0.0]),
                                         ("transform.scale", [0.5, 1.0, 0.7]), ("transform.rotation.z", [0.0, dice.next(-3, 3)])])
        }
    }

    private func picture(_ look: Look) -> CGImage? {
        if let made = pictures[look] { return made }
        if pictures.count > 20 { pictures = [:] } // the colors of your own theme keep changing
        let made = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in
            look.color.set()
            let box = CGRect(x: 1, y: 1, width: 18, height: 18)
            switch look.shape {
            case .dot: UIBezierPath(ovalIn: box).fill()
            case .square: UIBezierPath(rect: box).fill()
            case .bubble:
                let edge = UIBezierPath(ovalIn: box.insetBy(dx: 1, dy: 1))
                edge.lineWidth = 2
                edge.stroke()
            case .petal:
                let petal = UIBezierPath()
                petal.move(to: CGPoint(x: 10, y: 0))
                petal.addCurve(to: CGPoint(x: 10, y: 20), controlPoint1: CGPoint(x: 22, y: 6), controlPoint2: CGPoint(x: 16, y: 17))
                petal.addCurve(to: CGPoint(x: 10, y: 0), controlPoint1: CGPoint(x: 4, y: 17), controlPoint2: CGPoint(x: -2, y: 6))
                petal.fill()
            case .star:
                let star = UIBezierPath()
                for i in 0 ..< 8 {
                    let r = i % 2 == 0 ? 10.0 : 3.2, angle = Double(i) * .pi / 4
                    let point = CGPoint(x: 10 + cos(angle) * r, y: 10 + sin(angle) * r)
                    if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
                }
                star.close()
                star.fill()
            }
        }.cgImage
        pictures[look] = made
        return made
    }

    private func play(_ layer: CALayer, on host: CALayer, _ seconds: Double, delay: Double = 0, _ changes: [(key: String, values: [Any])]) {
        let all = CAAnimationGroup()
        all.animations = changes.map { change in
            let one = CAKeyframeAnimation(keyPath: change.key)
            one.values = change.values
            one.duration = seconds
            return one
        }
        all.duration = seconds
        all.timingFunction = CAMediaTimingFunction(name: .easeOut)
        // Nothing before its time, and nothing after it.
        layer.opacity = 0
        host.addSublayer(layer)
        all.beginTime = delay > 0 ? host.convertTime(CACurrentMediaTime(), from: nil) + delay : 0
        layer.add(all, forKey: "play")
        alive += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + delay + 0.05) { [weak self] in
            layer.removeFromSuperlayer()
            self?.alive -= 1
        }
    }
}
