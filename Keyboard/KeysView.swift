import UIKit

/// Draws the keys and turns touches into them. A touch between two keys goes to the nearest one, so there are no dead gaps.
/// Letters count when the finger lifts, so it can still slide to the right one. Shift, delete and 123 count when it lands.
/// A finger that goes on across the letters swipes a whole word instead.
final class KeysView: UIView {
    enum Shift { case off, on, locked }

    var page = Page.english { didSet { if page != oldValue { rebuild() } } }
    /// The language that the language key and the space bar speak of. On the numbers page it is the one to go back to.
    var language = Page.english { didSet { if language != oldValue { sayLanguage() } } }
    /// Return with nothing to send, in a field that asks for that. Apple greys it out and lets it do nothing.
    var isReturnOff = false { didSet { if isReturnOff != oldValue { greyReturn() } } }
    var shift = Shift.off { didSet { if shift != oldValue { retitle() } } }
    var press: (Key.Job) -> Void = { _ in }
    /// Holding delete: true once whole words should go.
    var erase: (Bool) -> Void = { _ in }
    /// Holding space: how many letters to the right on screen.
    var slide: (Int) -> Void = { _ in }
    var feel: Feel?
    /// A finger was drawn across the letters. The places are in widths of a key. False if that's no word.
    var swiped: ([Swiper.Place]) -> Bool = { _ in false }
    /// Asked once for each finger that may be swiping.
    var canSwipe: () -> Bool = { false }
    var theme = Theme.apple { didSet { popup.paint(theme); trail.paint(theme); rebuild() } }

    private struct Hold {
        var index: Int
        /// The key already did its work when the finger landed. Only sliding to another one does more.
        var done: Bool
        var isFromNumbersKey = false
        /// Where a finger that landed on a letter has been so far, and since when.
        var path: [CGPoint] = [], start = 0.0
        /// Nil until it's far enough from where it landed to tell.
        var isSwipe: Bool?
    }

    /// How long a key and its big letter stay lit after the finger lifts. Filmed: Apple's go two frames later than ours did.
    fileprivate static let linger = 0.033
    private var keys: [(key: Key, view: UIView)] = []
    private var held: [UITouch: Hold] = [:]
    private let popup = Popup()
    /// Under the big letter and over the keys, for sparks.
    let effects = UIView()
    /// A finger landed on a key or slid to it.
    var touched: (CGRect) -> Void = { _ in }
    /// No pulse in Stage's lights.
    var isStill = false { didSet { if isStill != oldValue, theme.hasLights { rebuild() } } }
    private lazy var trail = Trail(in: effects.layer)
    private var popupOwner: UITouch?
    private var erasing: Timer?
    private var spaceWait: Timer?
    /// While the space bar says its language in full.
    private var isNaming = true
    private var naming: Timer?
    /// The finger that moves the cursor, and where it last moved it.
    private var trackpad: (touch: UITouch, x: Double)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        effects.isUserInteractionEnabled = false
        effects.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(effects)
        addSubview(popup)
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private func rebuild() {
        letGo()
        keys.forEach { $0.view.removeFromSuperview() }
        keys = page.keys(in: language).map { key in
            let view = face(key.job)
            view.backgroundColor = fill(key.job)
            view.layer.cornerRadius = theme.corner
            view.layer.borderWidth = theme.edge == nil ? 0 : 1
            view.layer.borderColor = theme.edge?.cgColor
            if theme.hasLights, hasLight(key.job) { addLight(to: view, at: key.frame.midX) }
            view.layer.cornerCurve = .continuous
            view.isUserInteractionEnabled = false
            insertSubview(view, belowSubview: effects)
            return (key, view)
        }
        retitle()
        greyReturn()
        nameSpace(animated: false)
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

    private func fill(_ job: Key.Job) -> UIColor {
        switch job {
        case .type, .space: theme.key
        default: theme.function
        }
    }

    private func hasLight(_ job: Key.Job) -> Bool {
        if case .type = job { return true }
        return job == .space
    }

    /// A colored line at the bottom of the key.
    private func addLight(to view: UIView, at x: Double) {
        let light = UIView()
        light.backgroundColor = Theme.light(at: x / Apple.width)
        light.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(light)
        NSLayoutConstraint.activate([
            light.leadingAnchor.constraint(equalTo: view.leadingAnchor), light.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            light.bottomAnchor.constraint(equalTo: view.bottomAnchor), light.heightAnchor.constraint(equalToConstant: 3),
        ])
        guard !isStill else { return }
        // They dim one after the other, like a chase from left to right.
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [1, 0.3, 1]
        pulse.duration = 2.4
        pulse.timeOffset = 2.4 * (1 - x / Apple.width)
        pulse.repeatCount = .infinity
        pulse.isRemovedOnCompletion = false
        light.layer.add(pulse, forKey: "pulse")
    }

    private func title(_ letter: String) -> String {
        // Apple's keys show the slanted ones. What gets typed is the plain one, and iOS bends it where the text field wants that.
        if page.isSigns { return ["\"": "”", "'": "’"][letter] ?? letter }
        return page == .english && shift != .off ? letter.uppercased() : letter
    }

    /// Shift only changes what the keys say, so they stay where they are.
    private func retitle() {
        for (key, view) in keys {
            if case .type(let letter) = key.job, let label = view as? UILabel { label.text = title(letter) }
            if key.job == .shift, let image = view as? UIImageView {
                image.image = Self.symbol([.off: "shift", .on: "shift.fill", .locked: "capslock.fill"][shift]!)
            }
        }
    }

    private static func symbol(_ name: String) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 19))
    }

    private func face(_ job: Key.Job) -> UIView {
        func named(_ view: UIView, _ name: String) -> UIView {
            view.isAccessibilityElement = true
            view.accessibilityLabel = name
            view.accessibilityTraits = .keyboardKey
            return view
        }
        func text(_ text: String, _ size: Double, _ name: String? = nil) -> UIView {
            let label = UILabel()
            label.text = text
            label.font = theme.font(size)
            label.textColor = theme.text
            label.textAlignment = .center
            label.clipsToBounds = true
            return named(label, name ?? text)
        }
        func symbol(_ symbol: String, _ name: String) -> UIView {
            let image = UIImageView(image: Self.symbol(symbol))
            image.contentMode = .center
            image.tintColor = theme.text
            return named(image, name)
        }
        let hebrew = language == .hebrew
        switch job {
        case .type(let letter): return text(letter, 23)
        case .shift: return symbol("shift", "shift")
        case .delete: return symbol(hebrew ? "delete.right" : "delete.left", "delete")
        case .numbers: return text("123", 18)
        case .symbols: return text("#+=", 14)
        case .letters: return text(hebrew ? "אבג" : "ABC", 18)
        case .language: return text(hebrew ? "EN" : "עב", 18, "language")
        case .space:
            let space = SpaceFace(name: text(hebrew ? "עברית" : "English", 17), sign: text(hebrew ? "א" : "A", 14))
            space.clipsToBounds = true
            return named(space, "space")
        case .enter:
            // In a view of its own, so that the sign can go grey without the key.
            let key = UIView(), sign = symbol(hebrew ? "return.right" : "return.left", "return")
            sign.isAccessibilityElement = false
            sign.frame = key.bounds // it starts at the symbol's own size, and would end up off center
            sign.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            key.addSubview(sign)
            return named(key, "return")
        }
    }

    private func view(_ job: Key.Job) -> UIView? { keys.first { $0.key.job == job }?.view }

    /// The Nyxlight bar uses return itself.
    private var isGrey: Bool { isReturnOff && page != .math }

    private func greyReturn() { view(.enter)?.subviews.first?.alpha = isGrey ? 0.13 : 1 }

    /// Like Apple's: the language in full for a moment, then only a small sign in the corner.
    func sayLanguage() {
        isNaming = true
        nameSpace(animated: false)
        naming?.invalidate()
        naming = timer(1.5) { [weak self] in
            self?.isNaming = false
            self?.nameSpace(animated: true)
        }
    }

    private func nameSpace(animated: Bool) {
        guard let space = view(.space) as? SpaceFace else { return }
        UIView.animate(withDuration: animated ? 0.3 : 0) { [isNaming] in
            space.name.alpha = isNaming ? 1 : 0
            space.sign.alpha = isNaming ? 0 : 0.35
        }
    }

    /// A letter also shows big in the pop-up.
    private func light(_ i: Int, for touch: UITouch) {
        if keys[i].key.job == .enter, isGrey { return }
        keys[i].view.layer.removeAllAnimations()
        keys[i].view.backgroundColor = theme.pressed
        if case .type(let letter) = keys[i].key.job {
            popupOwner = touch
            popup.show(title(letter), over: keys[i].view.frame, in: bounds)
        }
        touched(keys[i].view.frame)
    }

    private func dim(_ i: Int, for touch: UITouch) {
        if popupOwner === touch { popupOwner = nil; popup.hide() }
        guard keys.indices.contains(i) else { return }
        // Not at once and without a fade, just like Apple's. By then another finger may be on it.
        _ = timer(Self.linger) { [weak self, view = keys[i].view, fill = fill(keys[i].key.job)] in
            guard let self, !held.values.contains(where: { self.keys[$0.index].view === view }) else { return }
            view.backgroundColor = fill
        }
    }

    // MARK: Touches

    /// This view also covers the strip, so that a big letter can reach over it. Touches up there are the strip's.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        super.point(inside: point, with: event) && point.y > Apple.strip - 4
    }

    private func nearest(_ point: CGPoint) -> Int? {
        layoutIfNeeded() // new keys have no place until then
        func distance(_ frame: CGRect) -> Double {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        return keys.indices.min { distance(keys[$0].view.frame) < distance(keys[$1].view.frame) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard trackpad == nil else { return }
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            // Fast typing: the next finger lands before the last one lifts. The last one counts first.
            for earlier in Array(held.keys) where held[earlier]?.done == false { finish(earlier) }
            guard let i = nearest(touch.location(in: self)) else { continue }
            let job = keys[i].key.job
            switch job {
            case .type: feel?.key(.letter)
            case .delete: feel?.key(.delete)
            default: feel?.key(.other)
            }
            held[touch] = Hold(index: i, done: false)
            if case .type = job, page == .english || page == .hebrew {
                held[touch]?.path = [touch.location(in: self)]
                held[touch]?.start = touch.timestamp
            }
            light(i, for: touch)
            switch job {
            case .shift:
                held[touch]?.done = true
                press(job)
            case .delete:
                held[touch]?.done = true
                erase(false)
                startErasing()
            case .numbers, .symbols, .letters:
                press(job) // Makes new keys, so this finger has to be put on one of them again.
                if let new = nearest(touch.location(in: self)) {
                    held[touch] = Hold(index: new, done: true, isFromNumbersKey: job == .numbers)
                    light(new, for: touch)
                }
            case .space: waitForTrackpad(touch)
            default: break
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            if let pad = trackpad, pad.touch === touch {
                let steps = Int((point.x - pad.x) / 9)
                if steps != 0 {
                    trackpad?.x += Double(steps) * 9
                    slide(steps)
                }
                continue
            }
            if follow(touch, with: event) { continue }
            guard let hold = held[touch], keys[hold.index].key.job != .delete,
                  let new = nearest(point), new != hold.index, keys[new].key.job != .delete else { continue }
            // A finger rolls a little while it types. Only a real move goes to the next key.
            guard !keys[hold.index].view.frame.insetBy(dx: -5, dy: -7).contains(point) else { continue }
            spaceWait?.invalidate()
            dim(hold.index, for: touch)
            held[touch]?.index = new
            held[touch]?.done = false
            light(new, for: touch)
        }
    }

    /// How far a finger goes before it's a swipe, in points: more than a key and a half, so past any roll or slide to the key next to it.
    private static let swipeFrom = 66.0

    /// Collects where the finger goes. True once it's swiping, and then the keys under it don't matter anymore.
    private func follow(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard var hold = held[touch], let first = hold.path.first, hold.isSwipe != false else { return false }
        defer { held[touch] = hold }
        for part in event?.coalescedTouches(for: touch) ?? [touch] { hold.path.append(part.location(in: self)) }
        if hold.isSwipe == nil {
            let point = touch.location(in: self), far = hypot(point.x - first.x, point.y - first.y)
            // Who rests on a letter first is looking for the right one, like before.
            if far < 20, touch.timestamp - hold.start > 0.45 { hold.isSwipe = false; return false }
            guard far > Self.swipeFrom * bounds.width / Apple.width else { return false }
            hold.isSwipe = canSwipe()
            guard hold.isSwipe == true else { return false }
            dim(hold.index, for: touch)
        }
        trail.draw(hold.path)
        return true
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { touches.forEach(finish) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if trackpad?.touch === touch { endTrackpad() }
            if let hold = held.removeValue(forKey: touch) {
                dim(hold.index, for: touch)
                if hold.isSwipe == true { trail.fade() }
            }
        }
        stopErasing()
        spaceWait?.invalidate()
    }

    private func finish(_ touch: UITouch) {
        if trackpad?.touch === touch { endTrackpad(); return }
        guard var hold = held.removeValue(forKey: touch) else { return }
        if hold.isSwipe == true {
            trail.fade()
            hold.path.append(touch.location(in: self))
            let k = bounds.width / Apple.width
            if swiped(hold.path.map { Swiper.Place(Float($0.x / k / Apple.step), Float($0.y / Apple.step)) }) { return }
            // No such word: then it's the letter where the finger is, like any slide.
            guard let last = nearest(hold.path.last!), case .type = keys[last].key.job else { return }
            hold.index = last
        }
        let job = keys[hold.index].key.job
        dim(hold.index, for: touch)
        if job == .delete { stopErasing() }
        if job == .space { spaceWait?.invalidate() }
        guard !hold.done else { return }
        press(job)
        // From 123 straight to a sign, and back to the letters.
        if hold.isFromNumbersKey, case .type = job { press(.letters) }
    }

    /// Forgets every finger, for when the keys under them change.
    private func letGo() {
        stopErasing()
        spaceWait?.invalidate()
        if trackpad != nil { endTrackpad() }
        held = [:]
        popupOwner = nil
        popup.hide()
        trail.clear()
    }

    // MARK: Holding

    /// In `common`, so that it goes on while something scrolls.
    private func timer(_ seconds: Double, repeats: Bool = false, _ work: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: repeats) { _ in work() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// Letter by letter at first, and word by word after two seconds.
    private func startErasing() {
        stopErasing()
        erasing = timer(0.5) { [weak self] in
            var count = 0
            self?.erasing = self?.timer(0.1, repeats: true) { [weak self] in
                count += 1
                let words = count > 20
                if words, count % 3 != 0 { return }
                self?.feel?.key(.delete)
                self?.erase(words)
            }
        }
    }

    private func stopErasing() {
        erasing?.invalidate()
        erasing = nil
    }

    private func waitForTrackpad(_ touch: UITouch) {
        spaceWait?.invalidate()
        spaceWait = timer(0.4) { [weak self] in
            guard let self, let hold = held.removeValue(forKey: touch) else { return }
            dim(hold.index, for: touch)
            trackpad = (touch, touch.location(in: self).x)
            feel?.bump()
            fade(to: 0.25)
        }
    }

    private func endTrackpad() {
        trackpad = nil
        fade(to: 1)
    }

    private func fade(to alpha: Double) {
        UIView.animate(withDuration: 0.15) { for (_, view) in self.keys { view.alpha = alpha } }
    }
}

private final class SpaceFace: UIView {
    let name: UIView, sign: UIView

    init(name: UIView, sign: UIView) {
        (self.name, self.sign) = (name, sign)
        super.init(frame: .zero)
        for part in [name, sign] { part.isAccessibilityElement = false; addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        name.frame = bounds
        let size = sign.sizeThatFits(bounds.size)
        sign.frame = CGRect(x: bounds.maxX - 5.5 - size.width, y: bounds.maxY - 3.5 - size.height, width: size.width, height: size.height)
    }
}

/// The big letter in a bubble that floats just above the key, like Apple's since iOS 26. The key stays in sight under it.
private final class Popup: UIView {
    private static let gap = 3.0, width = 60.7, corner = 15.0
    private let label = UILabel()
    /// Makes what is behind the bubble shine through softly, in Apple's own look.
    private let blur = UIVisualEffectView()
    private let tint = UIView()
    private var hiding: Timer?

    init() {
        super.init(frame: .zero)
        isHidden = true
        isUserInteractionEnabled = false
        layer.cornerRadius = Self.corner
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 10
        layer.shadowOffset = .zero
        label.textAlignment = .center
        blur.layer.cornerRadius = Self.corner
        blur.layer.cornerCurve = .continuous
        blur.clipsToBounds = true
        tint.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blur.contentView.addSubview(tint)
        for part in [blur, label] { addSubview(part) }
        paint(.apple)
    }

    func paint(_ theme: Theme) {
        blur.effect = theme.blursPopup ? UIBlurEffect(style: .systemUltraThinMaterial) : nil
        tint.backgroundColor = theme.popup
        label.textColor = theme.popupText
        label.font = theme.font(39)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    func show(_ text: String, over key: CGRect, in all: CGRect) {
        hiding?.invalidate()
        // Measured: on Apple's Hebrew page the bubble is a little shorter and its letter sits higher.
        let isHebrew = text.unicodeScalars.first.map { ("א" ... "ת").contains($0) } == true
        let height = isHebrew ? 63.6 : 66, lift = isHebrew ? -3.7 : -0.3
        let width = max(key.width + 12, Self.width)
        let left = min(max(key.midX - width / 2, 0), all.width - width)
        UIView.performWithoutAnimation {
            // Apple's reaches above the keyboard on the first row, but iOS cuts ours off there. So that one is lower:
            // it hides the top of the key, down to just above its letter.
            let top = key.minY - Self.gap - height, fits = top >= 0
            frame = CGRect(x: left, y: fits ? top : 0, width: width, height: fits ? height : key.minY + 13)
            layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: Self.corner).cgPath
            blur.frame = bounds
            label.text = text
            label.frame = bounds.offsetBy(dx: 0, dy: fits ? lift : -1)
            isHidden = false
        }
    }

    func hide() {
        hiding?.invalidate()
        let timer = Timer(timeInterval: KeysView.linger, repeats: false) { [weak self] _ in self?.isHidden = true }
        RunLoop.main.add(timer, forMode: .common)
        hiding = timer
    }
}
