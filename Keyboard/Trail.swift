import UIKit

/// The line that follows a swiping finger, thin at its tail.
final class Trail {
    private let line = CAShapeLayer()
    private static let long = 190.0, wide = 9.0

    init(in layer: CALayer) {
        line.isHidden = true
        layer.addSublayer(line)
    }

    func paint(_ theme: Theme) {
        // Apple's look has no color of its own here.
        line.fillColor = (theme.scene == .none ? UIColor.systemGray.withAlphaComponent(0.75) : theme.accent.withAlphaComponent(0.8)).cgColor
    }

    func draw(_ path: [CGPoint]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        line.removeAllAnimations()
        line.opacity = 1
        line.isHidden = false
        // Round dots close together make one smooth line that gets thinner.
        let dots = CGMutablePath()
        var gone = 0.0, next = 0.0
        for (to, from) in zip(path.reversed(), path.reversed().dropFirst()) {
            let part = hypot(from.x - to.x, from.y - to.y)
            while next <= gone + part, next < Self.long {
                let t = part > 0 ? (next - gone) / part : 0, size = Self.wide * (1 - next / Self.long)
                dots.addEllipse(in: CGRect(x: to.x + (from.x - to.x) * t - size / 2, y: to.y + (from.y - to.y) * t - size / 2, width: size, height: size))
                next += 1.5
            }
            gone += part
            if next >= Self.long { break }
        }
        line.path = dots
    }

    func fade() {
        guard !line.isHidden else { return }
        line.opacity = 0 // a layer of its own fades by itself
    }

    func clear() { line.isHidden = true }
}
