import UIKit

/// What moves behind the keys. Core Animation runs all of it outside of our process, so it can't make a key late.
/// Everything is laid out for the full keyboard; the small cards in the themes panel show the same thing, scaled down.
final class SceneView: UIView {
    enum Kind { case none, night, glass, stage, rain, sea, sunset, petals, aurora }

    static let size = CGSize(width: Apple.width, height: Apple.height)

    var theme: Theme { didSet { build() } }
    /// For Reduce Motion, Low Power Mode, and the switch in the app.
    var isStill = false { didSet { if isStill != oldValue { build() } } }
    /// How sharp its pictures are. The small cards need less, and a keyboard gets little memory.
    private let detail: Double

    private let scene = CALayer()
    private var builtFor = CGSize.zero
    private var w: Double { bounds.width }
    private var h: Double { bounds.height }

    init(_ theme: Theme, detail: Double = 2) {
        self.theme = theme
        self.detail = detail
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.masksToBounds = true
        layer.addSublayer(scene)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != builtFor { build() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Animations end when a view leaves the screen.
        if window != nil { build() }
    }

    private func build() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        scene.sublayers?.forEach { $0.removeFromSuperlayer() }
        backgroundColor = theme.board
        builtFor = bounds.size
        scene.frame = bounds
        guard w > 0, h > 0, window != nil else { return }
        switch theme.scene {
        case .none: break
        case .night: night()
        case .glass: glass()
        case .stage: stage()
        case .rain: rain()
        case .sea: sea()
        case .sunset: sunset()
        case .petals: petals()
        case .aurora: aurora()
        }
    }

    // MARK: The scenes

    private func night() {
        sky([0x090b1f, 0x1a1d45, 0x3c2f68])
        var dice = Dice(7)
        // Three sheets of stars that take turns to fade, so the sky twinkles.
        for i in 0 ..< 3 {
            let stars = picture(bounds.size) { [w, h] pen in
                for _ in 0 ..< 34 {
                    let r = dice.next(0.5, 1.5)
                    pen.setFillColor(UIColor(white: 1, alpha: dice.next(0.45, 1)).cgColor)
                    pen.fillEllipse(in: CGRect(x: dice.next(0, w), y: dice.next(0, h), width: r * 2, height: r * 2))
                }
            }
            place(stars, bounds)
            loop(stars, "opacity", [1.0, 0.25, 1.0], 3.4 + Double(i), from: Double(i) * 1.7)
        }
        let halo = glow(UIColor(hex: 0xffe9a8), 0.34, 105, at: CGPoint(x: w * 0.79, y: h * 0.33))
        loop(halo, "transform.scale", [1.0, 1.14, 1.0], 6)
        let moon = picture(CGSize(width: 64, height: 64)) { pen in
            pen.setFillColor(UIColor(hex: 0xffe9a8).cgColor)
            pen.fillEllipse(in: CGRect(x: 4, y: 4, width: 56, height: 56))
            pen.setBlendMode(.clear)
            pen.fillEllipse(in: CGRect(x: 22, y: -3, width: 50, height: 50))
        }
        place(moon, CGRect(x: w * 0.79 - 32, y: h * 0.33 - 32, width: 64, height: 64))
        guard !isStill else { return }
        for i in 0 ..< 2 {
            let trail = CAGradientLayer()
            trail.colors = [UIColor(white: 1, alpha: 0).cgColor, UIColor.white.cgColor]
            trail.startPoint = CGPoint(x: 0, y: 0.5)
            trail.endPoint = CGPoint(x: 1, y: 0.5)
            trail.frame = CGRect(x: 0, y: 0, width: 80, height: 2)
            trail.cornerRadius = 1
            trail.opacity = 0
            trail.setAffineTransform(CGAffineTransform(rotationAngle: 0.5))
            scene.addSublayer(trail)
            let start = CGPoint(x: w * (i == 0 ? 0.05 : 0.4), y: i == 0 ? 6 : -4)
            let end = CGPoint(x: start.x + 210, y: start.y + 115)
            loop(trail, "position", [start, end, end], 9, times: [0, 0.09, 1], from: 1 + Double(i) * 4.4)
            loop(trail, "opacity", [0.0, 1.0, 0.0, 0.0], 9, times: [0, 0.03, 0.09, 1], from: 1 + Double(i) * 4.4)
        }
    }

    private func glass() {
        sky([0xd9e8f4, 0xb9d3e8])
        for (color, x, y, r, dx, dy, time) in [(0xff9a7a, 0.82, 0.25, 150.0, -130.0, 60.0, 13.0), (0x5aa2e8, 0.15, 0.75, 170, 110, -70, 16),
                                               (0xffd24d, 0.62, 1.0, 120, -90, -80, 11), (0xb79cff, 0.38, 0.05, 110, 120, 80, 18)] {
            let blob = glow(UIColor(hex: color), 0.85, r, at: CGPoint(x: w * x, y: h * y))
            loop(blob, "position", [blob.position, CGPoint(x: blob.position.x + dx, y: blob.position.y + dy), blob.position], time)
        }
        // Light that slides over the glass now and then.
        let shine = CAGradientLayer()
        shine.colors = [0, 0.5, 0].map { UIColor(white: 1, alpha: $0).cgColor }
        shine.startPoint = CGPoint(x: 0, y: 0.5)
        shine.endPoint = CGPoint(x: 1, y: 0.5)
        shine.bounds = CGRect(x: 0, y: 0, width: 90, height: h * 2)
        shine.position = CGPoint(x: -160, y: h / 2)
        shine.setAffineTransform(CGAffineTransform(rotationAngle: 0.35))
        scene.addSublayer(shine)
        loop(shine, "position.x", [-160, w + 160, w + 160], 8, times: [0, 0.25, 1])
    }

    private func stage() {
        sky([0x050505, 0x121016])
        let colors = [0, 2, 5, 6, 8].map { Theme.lights[$0] }
        for (i, color) in colors.enumerated() {
            let beam = ray(color, 0.7, top: 14, bottom: 150, length: h * 1.25)
            beam.position = CGPoint(x: w * (0.1 + 0.2 * Double(i)), y: -14)
            beam.compositingFilter = "screenBlendMode"
            let swing = i % 2 == 0 ? 0.42 : -0.42
            beam.setAffineTransform(CGAffineTransform(rotationAngle: swing / 2))
            scene.addSublayer(beam)
            loop(beam, "transform.rotation.z", [-swing, swing, -swing], 5.2 + Double(i) * 0.7, from: Double(i))
            loop(beam, "opacity", [1.0, 0.45, 1.0], 2.6 + Double(i) * 0.4)
        }
    }

    private func rain() {
        sky([0x020a05, 0x06190c])
        var dice = Dice(3)
        let signs = Array("אבגדהוזחטיכלמנ0123456789<>/{}$#=+")
        let font = UIFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
        let tall = 190.0
        let columns = (0 ..< 7).map { _ in
            draw(CGSize(width: 14, height: tall)) { _ in
                for row in 0 ..< 14 {
                    let isHead = row == 13
                    let color = isHead ? UIColor(hex: 0xd8ffe4) : UIColor(hex: 0x3dff7a).withAlphaComponent(Double(row) / 13 * 0.85)
                    NSString(string: String(signs[dice.pick(signs.count)])).draw(at: CGPoint(x: 3, y: Double(row) * 13.4), withAttributes: [.font: font, .foregroundColor: color])
                }
            }
        }
        let count = Int(w / 15)
        for i in 0 ..< count {
            let column = CALayer()
            column.contents = columns[i % columns.count].cgImage
            column.opacity = Float(dice.next(0.35, 0.95))
            let x = (Double(i) + 0.5) * w / Double(count)
            column.bounds = CGRect(x: 0, y: 0, width: 14, height: tall)
            column.position = CGPoint(x: x, y: dice.next(0, h))
            scene.addSublayer(column)
            let time = dice.next(3.2, 7)
            loop(column, "position.y", [-tall / 2, h + tall / 2], time, from: dice.next(0, time), smooth: false)
        }
        let lines = CALayer()
        lines.backgroundColor = UIColor(patternImage: draw(CGSize(width: 3, height: 3)) { pen in
            pen.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor)
            pen.fill(CGRect(x: 0, y: 0, width: 3, height: 1))
        }).cgColor
        place(lines, bounds)
    }

    private func sea() {
        sky([0x0b7a94, 0x05405e, 0x021a30])
        for i in 0 ..< 4 {
            let ray = self.ray(UIColor(hex: 0xb8fff4), 0.42, top: 22, bottom: 60 + 22 * Double(i % 3), length: h * 1.1)
            ray.position = CGPoint(x: w * (0.14 + 0.25 * Double(i)), y: -12)
            ray.setAffineTransform(CGAffineTransform(rotationAngle: 0.28))
            scene.addSublayer(ray)
            loop(ray, "transform.rotation.z", [0.2, 0.36, 0.2], 7 + Double(i), from: Double(i) * 2)
            loop(ray, "opacity", [1.0, 0.35, 1.0], 4 + Double(i))
        }
        // Two fish on their way to somewhere.
        for (i, color) in [0xffb65c, 0x7ff0e0].enumerated() {
            let fish = picture(CGSize(width: 40, height: 22)) { pen in
                pen.setFillColor(UIColor(hex: color).cgColor)
                pen.fillEllipse(in: CGRect(x: 10, y: 3, width: 28, height: 16))
                pen.addLines(between: [CGPoint(x: 14, y: 11), CGPoint(x: 1, y: 2), CGPoint(x: 4, y: 11), CGPoint(x: 1, y: 20)])
                pen.fillPath()
                pen.setFillColor(UIColor(hex: 0x021a30).cgColor)
                pen.fillEllipse(in: CGRect(x: 30, y: 8, width: 3.4, height: 3.4))
            }
            let y = h * (i == 0 ? 0.36 : 0.8), left = i == 1
            place(fish, CGRect(x: w * (left ? 0.3 : 0.62) - 20, y: y - 11, width: 40, height: 22))
            if left { fish.setAffineTransform(CGAffineTransform(scaleX: -0.8, y: 0.8)) }
            let path = [-30, w * 0.35, w * 0.7, w + 30].enumerated().map { CGPoint(x: left ? w - $1 : $1, y: y + ($0 % 2 == 0 ? -9 : 9)) }
            loop(fish, "position", path, left ? 17 : 13, from: left ? 6 : 4, smooth: false)
        }
        guard !isStill else { return }
        let bubble = picture(CGSize(width: 18, height: 18)) { pen in
            pen.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
            pen.setLineWidth(1.4)
            pen.strokeEllipse(in: CGRect(x: 1, y: 1, width: 16, height: 16))
            pen.setFillColor(UIColor(white: 1, alpha: 0.7).cgColor)
            pen.fillEllipse(in: CGRect(x: 5, y: 4, width: 4, height: 4))
        }
        emit(bubble, from: CGPoint(x: w / 2, y: h + 12), perSecond: 4, lifetime: 7) {
            $0.velocity = 42; $0.velocityRange = 18; $0.emissionLongitude = -.pi / 2; $0.emissionRange = 0.25
            $0.scale = 0.5; $0.scaleRange = 0.35; $0.scaleSpeed = 0.03; $0.alphaSpeed = -0.08
        }
    }

    private func sunset() {
        let horizon = h * 0.5
        sky([0x1a0633, 0x6a1380, 0xff4f9a], height: horizon)
        let halo = glow(UIColor(hex: 0xff7ac0), 0.55, 130, at: CGPoint(x: w / 2, y: horizon - 34))
        loop(halo, "opacity", [1.0, 0.6, 1.0], 4)
        let sun = picture(CGSize(width: 120, height: 120)) { pen in
            pen.addEllipse(in: CGRect(x: 0, y: 0, width: 120, height: 120))
            pen.clip()
            let colors = [UIColor(hex: 0xffe27a).cgColor, UIColor(hex: 0xff3d9a).cgColor] as CFArray
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                pen.drawLinearGradient(shade, start: .zero, end: CGPoint(x: 0, y: 105), options: .drawsAfterEndLocation)
            }
            pen.setBlendMode(.clear)
            for (i, y) in [52.0, 64, 76, 88].enumerated() { pen.fill(CGRect(x: 0, y: y, width: 120, height: 2 + Double(i))) }
        }
        place(sun, CGRect(x: w / 2 - 60, y: horizon - 94, width: 120, height: 120))

        let floor = CALayer()
        floor.frame = CGRect(x: 0, y: horizon, width: w, height: h - horizon)
        floor.backgroundColor = UIColor(hex: 0x12021f).cgColor
        floor.masksToBounds = true
        scene.addSublayer(floor)
        let deep = h - horizon, neon = UIColor(hex: 0x35f2ff)
        let lanes = CAShapeLayer(), path = CGMutablePath()
        for i in -12 ... 12 {
            path.move(to: CGPoint(x: w / 2 + Double(i) * 12, y: 0))
            path.addLine(to: CGPoint(x: w / 2 + Double(i) * 62, y: deep))
        }
        lanes.path = path
        lanes.strokeColor = neon.withAlphaComponent(0.5).cgColor
        lanes.lineWidth = 1
        floor.addSublayer(lanes)
        // Every line comes closer and gets faster, and the next one is right behind it.
        let count = 8, time = 6.4
        for i in 0 ..< count {
            let line = CALayer()
            line.backgroundColor = neon.withAlphaComponent(0.75).cgColor
            let part = Double(i) / Double(count)
            line.frame = CGRect(x: 0, y: part * part * deep, width: w, height: 1.2)
            floor.addSublayer(line)
            let steps = stride(from: 0.0, through: 1, by: 0.125).map { $0 * $0 * deep }
            loop(line, "position.y", steps, time, from: part * time, smooth: false)
        }
    }

    private func petals() {
        sky([0x2b0d1b, 0x5c1f3a, 0x8f3b55])
        let light = glow(UIColor(hex: 0xffb199), 0.4, 170, at: CGPoint(x: w * 0.2, y: h * 0.1))
        loop(light, "opacity", [1.0, 0.55, 1.0], 6)
        func petal(_ color: Int) -> CALayer {
            picture(CGSize(width: 16, height: 16)) { pen in
                pen.move(to: CGPoint(x: 8, y: 0))
                pen.addCurve(to: CGPoint(x: 8, y: 16), control1: CGPoint(x: 18, y: 5), control2: CGPoint(x: 13, y: 14))
                pen.addCurve(to: CGPoint(x: 8, y: 0), control1: CGPoint(x: 3, y: 14), control2: CGPoint(x: -2, y: 5))
                pen.setFillColor(UIColor(hex: color).cgColor)
                pen.fillPath()
            }
        }
        // Some lie still, so that the first look isn't empty.
        var dice = Dice(11)
        for i in 0 ..< 18 {
            let one = petal(i % 2 == 0 ? 0xffc4d2 : 0xff9db4)
            let side = dice.next(9, 19)
            place(one, CGRect(x: dice.next(0, w), y: dice.next(0, h), width: side, height: side))
            one.opacity = Float(dice.next(0.6, 0.95))
            let time = dice.next(6, 10), at = one.position, turn = dice.next(1, 5)
            one.setAffineTransform(CGAffineTransform(rotationAngle: turn))
            loop(one, "position", [CGPoint(x: at.x - 40, y: -12), CGPoint(x: at.x + 25, y: h * 0.35), CGPoint(x: at.x - 5, y: h * 0.7), CGPoint(x: at.x + 60, y: h + 12)],
                 time, from: time * at.y / h, smooth: false)
            loop(one, "transform.rotation.z", [turn, turn + .pi * 2], time * 0.8, smooth: false)
        }
        guard !isStill else { return }
        emit(petal(0xffc4d2), from: CGPoint(x: w * 0.4, y: -14), perSecond: 2.6, lifetime: 9) {
            $0.velocity = 34; $0.velocityRange = 12; $0.emissionLongitude = .pi / 2; $0.emissionRange = 0.5
            $0.xAcceleration = 3; $0.spin = 1.2; $0.spinRange = 2; $0.scale = 0.85; $0.scaleRange = 0.35
        }
    }

    private func aurora() {
        let hue = theme.hue
        func color(_ shift: Double, _ saturation: Double, _ brightness: Double) -> UIColor {
            UIColor(hue: (hue + shift + 1).truncatingRemainder(dividingBy: 1), saturation: saturation, brightness: brightness, alpha: 1)
        }
        sky(colors: [color(0, 0.7, 0.1), color(0.04, 0.6, 0.24)])
        for (shift, x, y, r, dx, dy, time) in [(-0.09, 0.15, 0.2, 170.0, 150.0, 60.0, 11.0), (0, 0.6, 0.85, 190, -120, -90, 14), (0.1, 0.95, 0.15, 150, -170, 70, 9)] {
            let cloud = glow(color(shift, 0.65, 0.95), 0.62, r, at: CGPoint(x: w * x, y: h * y))
            loop(cloud, "position", [cloud.position, CGPoint(x: cloud.position.x + dx, y: cloud.position.y + dy), cloud.position], time)
            loop(cloud, "transform.scale", [1.0, 1.3, 0.9, 1.0], time * 0.8)
        }
    }

    // MARK: Building blocks

    private func sky(_ colors: [Int], height: Double? = nil) { sky(colors: colors.map { UIColor(hex: $0) }, height: height) }

    private func sky(colors: [UIColor], height: Double? = nil) {
        let sky = CAGradientLayer()
        sky.colors = colors.map(\.cgColor)
        sky.frame = CGRect(x: 0, y: 0, width: w, height: height ?? h)
        scene.addSublayer(sky)
    }

    /// A soft round light.
    private func glow(_ color: UIColor, _ alpha: Double, _ radius: Double, at center: CGPoint) -> CALayer {
        let light = Self.light(color, alpha, radius)
        light.position = center
        scene.addSublayer(light)
        return light
    }

    static func light(_ color: UIColor, _ alpha: Double, _ radius: Double) -> CAGradientLayer {
        let light = CAGradientLayer()
        light.type = .radial
        light.colors = [alpha, alpha * 0.4, 0].map { color.withAlphaComponent($0).cgColor }
        light.locations = [0, 0.5, 1]
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 1)
        light.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        return light
    }

    /// A beam of light with soft sides that hangs from its top. It has no sharp edges, so a small picture is enough.
    private func ray(_ color: UIColor, _ alpha: Double, top: Double, bottom: Double, length: Double) -> CALayer {
        let size = CGSize(width: bottom, height: length), steps = 16
        let image = draw(size, scale: 1) { pen in
            // Narrower and narrower cones on top of each other add up to a bright middle.
            pen.setFillColor(color.withAlphaComponent(1 - pow(1 - alpha, 1 / Double(steps))).cgColor)
            for step in 1 ... steps {
                let part = Double(step) / Double(steps) / 2
                pen.addLines(between: [CGPoint(x: bottom / 2 - top * part, y: 0), CGPoint(x: bottom / 2 + top * part, y: 0),
                                       CGPoint(x: bottom / 2 + bottom * part, y: length), CGPoint(x: bottom / 2 - bottom * part, y: length)])
                pen.closePath()
                pen.fillPath()
            }
            pen.setBlendMode(.destinationIn)
            let fade = [UIColor.black.cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: fade, locations: nil) {
                pen.drawLinearGradient(shade, start: .zero, end: CGPoint(x: 0, y: length), options: [])
            }
        }
        let ray = CALayer()
        ray.contents = image.cgImage
        ray.bounds = CGRect(origin: .zero, size: size)
        ray.anchorPoint = CGPoint(x: 0.5, y: 0)
        return ray
    }

    private func place(_ layer: CALayer, _ frame: CGRect) {
        layer.frame = frame
        scene.addSublayer(layer)
    }

    private func draw(_ size: CGSize, scale: Double? = nil, _ work: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale ?? detail
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { work($0.cgContext) }
    }

    private func picture(_ size: CGSize, _ work: (CGContext) -> Void) -> CALayer {
        let layer = CALayer()
        layer.contents = draw(size, work).cgImage
        return layer
    }

    /// `from` starts it that many seconds in, so that things don't all move together.
    private func loop(_ layer: CALayer, _ key: String, _ values: [Any], _ seconds: Double, times: [Double]? = nil, from start: Double = 0, smooth: Bool = true) {
        guard !isStill else { return }
        let move = CAKeyframeAnimation(keyPath: key)
        move.values = values
        move.keyTimes = times?.map { NSNumber(value: $0) }
        move.duration = seconds
        move.timeOffset = start
        move.repeatCount = .infinity
        move.isRemovedOnCompletion = false
        if smooth { move.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1) }
        layer.add(move, forKey: key)
    }

    private func emit(_ look: CALayer, from place: CGPoint, perSecond: Float, lifetime: Float, _ change: (CAEmitterCell) -> Void) {
        let cell = CAEmitterCell()
        cell.contents = look.contents
        cell.contentsScale = detail
        cell.birthRate = perSecond
        cell.lifetime = lifetime
        cell.lifetimeRange = lifetime / 4
        change(cell)
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = place
        emitter.emitterSize = CGSize(width: w, height: 1)
        emitter.emitterCells = [cell]
        emitter.beginTime = CACurrentMediaTime()
        scene.addSublayer(emitter)
    }
}

/// The scene behind the keys, with the flashes from the keys on top. The gray above and below belongs to iOS, and it lets
/// no keyboard draw there, so the scene fades into it.
final class Backdrop: UIView {
    let flashes = UIView()
    private(set) var scene: SceneView
    var isStill = false { didSet { scene.isStill = isStill } }

    init(_ theme: Theme) {
        scene = SceneView(theme)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.masksToBounds = true
        layer.cornerCurve = .continuous
        flashes.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        for part in [scene, flashes] { addSubview(part) }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in self.fade() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit(scene)
        fade()
    }

    /// The scene keeps its size and only grows with the taller emoji panel, because another size would start it over.
    private func fit(_ scene: SceneView) {
        guard bounds.height > 0 else { return }
        let k = max(bounds.height / Apple.height, 1)
        scene.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: Apple.height)
        scene.center = CGPoint(x: bounds.midX, y: bounds.midY)
        scene.transform = CGAffineTransform(scaleX: k, y: k)
    }

    private func fade() {
        guard scene.theme.scene != .none, bounds.height > 0 else { layer.mask = nil; return }
        // A long fade needs a gray that the letters can be read on too: a dark theme on a dark iPhone.
        let isAlike = scene.theme.isLight == (traitCollection.userInterfaceStyle != .dark)
        // A light theme on a dark iPhone stays a card instead, with round corners and soft edges.
        layer.cornerRadius = isAlike ? 0 : 20
        let reach = (isAlike ? 32 : 15) / bounds.height
        let mask = layer.mask as? CAGradientLayer ?? CAGradientLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.frame = bounds
        // Slow at both ends, so that there is no line where it starts.
        let steps = [(0.0, 0.0), (0.25, 0.1), (0.5, 0.42), (0.75, 0.82), (1, 1)]
        mask.colors = (steps + steps.reversed()).map { UIColor(white: 0, alpha: $0.1).cgColor }
        mask.locations = (steps.map { $0.0 * reach } + steps.reversed().map { 1 - $0.0 * reach }).map { NSNumber(value: $0) }
        layer.mask = mask
        CATransaction.commit()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    /// The new scene opens in a circle from where the finger was.
    func wear(_ theme: Theme, from point: CGPoint?) {
        guard let point, !isStill, bounds.width > 0 else { scene.theme = theme; fade(); return }
        let old = scene
        scene = SceneView(theme)
        fit(scene)
        insertSubview(scene, belowSubview: flashes)
        fade()
        let far = hypot(max(point.x, bounds.width - point.x), max(point.y, bounds.height - point.y))
        func circle(_ r: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2), transform: nil) }
        let hole = CAShapeLayer()
        hole.path = circle(far)
        scene.layer.mask = hole
        let open = CABasicAnimation(keyPath: "path")
        open.fromValue = circle(8)
        open.duration = 0.5
        open.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        hole.add(open, forKey: "open")
        // Apple's look has nothing to open, so the old scene fades instead.
        if theme.scene == .none { UIView.animate(withDuration: 0.35) { old.alpha = 0 } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) { [weak new = scene] in
            new?.layer.mask = nil
            old.removeFromSuperview()
        }
    }
}

/// Always the same luck, so that the stars stay where they were.
struct Dice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9e3779b97f4a7c15 | 1 }

    private mutating func roll() -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Double(state % 100_000) / 100_000
    }
    mutating func next(_ from: Double, _ to: Double) -> Double { from + roll() * (to - from) }
    mutating func pick(_ count: Int) -> Int { min(Int(roll() * Double(count)), count - 1) }
}
