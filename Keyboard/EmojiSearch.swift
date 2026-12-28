import UIKit

/// One emoji in the panel.
final class EmojiCell: UICollectionViewCell {
    let label = UILabel()
    override var isHighlighted: Bool { didSet { label.transform = isHighlighted ? CGAffineTransform(scaleX: 1.25, y: 1.25) : .identity } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.frame = contentView.bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(label)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    func show(_ emoji: String, size: Double) {
        label.font = .systemFont(ofSize: size)
        label.text = emoji
        accessibilityLabel = emoji
    }
}

/// Takes the strip's place: what's typed, and what that finds. The keys below it write in here.
final class EmojiSearch: UIView {
    var question = "" { didSet { look() } }
    private(set) var results: [String] = []
    private let words = EmojiWords.load()
    private let theme: Theme, language: () -> Page, pick: (String) -> Void
    private let line = UILabel(), nothing = UILabel()
    private let list = ResultRow()

    init(theme: Theme, language: @escaping () -> Page, close: @escaping () -> Void, pick: @escaping (String) -> Void) {
        (self.theme, self.language, self.pick) = (theme, language, pick)
        super.init(frame: .zero)

        let smiley = UIButton(type: .custom)
        smiley.setImage(.smiley(22), for: .normal)
        smiley.tintColor = theme.onAccent
        smiley.backgroundColor = theme.accent
        smiley.accessibilityLabel = "Close search"
        smiley.addAction(UIAction { _ in close() }, for: .touchUpInside)
        let field = UIView(), glass = UIImageView(image: .lens(13))
        field.backgroundColor = theme.panel
        for part in [smiley, field] {
            part.layer.cornerRadius = theme.corner
            part.layer.cornerCurve = .continuous
        }
        glass.tintColor = theme.dim
        glass.setContentHuggingPriority(.required, for: .horizontal)
        line.lineBreakMode = .byTruncatingHead
        line.accessibilityIdentifier = "emoji question"
        let inside = UIStackView(arrangedSubviews: [glass, line])
        inside.spacing = 5
        inside.alignment = .center
        inside.semanticContentAttribute = .forceLeftToRight
        inside.translatesAutoresizingMaskIntoConstraints = false
        field.addSubview(inside)

        list.theme = theme
        list.pick = { [weak self] emoji in
            guard let self else { return }
            self.pick(emoji)
            // In a new tone: the row and return should know it too.
            if !results.contains(emoji) { look() }
        }
        nothing.text = "Nothing found"
        nothing.font = theme.font(15)
        nothing.textColor = theme.dim
        nothing.textAlignment = .center
        nothing.isUserInteractionEnabled = false
        nothing.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView(arrangedSubviews: [smiley, field, list])
        row.spacing = 6
        row.semanticContentAttribute = .forceLeftToRight
        row.frame = bounds
        row.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(row)
        addSubview(nothing)
        NSLayoutConstraint.activate([
            nothing.centerXAnchor.constraint(equalTo: list.centerXAnchor),
            nothing.centerYAnchor.constraint(equalTo: list.centerYAnchor),
            smiley.widthAnchor.constraint(equalToConstant: 50),
            field.widthAnchor.constraint(equalToConstant: 132),
            inside.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 8),
            inside.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -8),
            inside.topAnchor.constraint(equalTo: field.topAnchor),
            inside.bottomAnchor.constraint(equalTo: field.bottomAnchor),
        ])
        look()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    /// Before the first letter it shows the ones used last.
    private func look() {
        let isEmpty = question.allSatisfy(\.isWhitespace), isHebrew = language() == .hebrew
        results = isEmpty ? Remembered.recent : words.find(question, most: 24).map(Remembered.worn)
        nothing.isHidden = isEmpty || !results.isEmpty
        list.show(results)

        let side = NSMutableParagraphStyle()
        side.baseWritingDirection = isHebrew ? .rightToLeft : .leftToRight
        side.alignment = isHebrew ? .right : .left
        side.lineBreakMode = .byTruncatingHead
        let text = NSMutableAttributedString(string: question, attributes: [.foregroundColor: theme.text, .font: theme.font(16, .semibold)])
        text.append(NSAttributedString(string: "|", attributes: [.foregroundColor: theme.accent, .font: theme.font(16)]))
        if question.isEmpty { text.append(NSAttributedString(string: isHebrew ? " חיפוש" : " Search", attributes: [.foregroundColor: theme.dim, .font: theme.font(15)])) }
        text.addAttribute(.paragraphStyle, value: side, range: NSRange(location: 0, length: text.length))
        line.attributedText = text
        line.accessibilityLabel = question
    }
}

/// The results, one after the other. They're controls and not a collection view: up here in the strip, iOS 27.3 lit up
/// a touched cell but then neither selected it nor let a long press begin.
private final class ResultRow: UIScrollView {
    var theme = Theme.apple
    var pick: (String) -> Void = { _ in }
    private var buttons: [ResultButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        showsHorizontalScrollIndicator = false
        delaysContentTouches = false
        // iOS blurs the whole row otherwise.
        for edge in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { edge.isHidden = true }
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    func show(_ emoji: [String]) {
        while buttons.count < emoji.count {
            let button = ResultButton(theme) { [weak self] in self?.pick($0) }
            buttons.append(button)
            addSubview(button)
        }
        for (i, button) in buttons.enumerated() {
            button.isHidden = i >= emoji.count
            button.emoji = i < emoji.count ? emoji[i] : ""
        }
        contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = 40.0
        for (i, button) in buttons.enumerated() { button.frame = CGRect(x: width * Double(i), y: 0, width: width, height: bounds.height) }
        contentSize = CGSize(width: width * Double(buttons.filter { !$0.isHidden }.count), height: bounds.height)
    }

    /// A swipe that starts on an emoji scrolls, but not while its tones are open.
    override func touchesShouldCancel(in view: UIView) -> Bool { (view as? ResultButton)?.isChoosing != true }
}

private final class ResultButton: UIControl {
    var emoji = "" { didSet { label.text = emoji; accessibilityLabel = emoji } }
    var isChoosing: Bool { picker != nil }
    override var isHighlighted: Bool { didSet { label.transform = isHighlighted ? CGAffineTransform(scaleX: 1.2, y: 1.2) : .identity } }
    private let label = UILabel()
    private let theme: Theme, pick: (String) -> Void
    private var waiting: Timer?
    private weak var picker: TonePicker?

    init(_ theme: Theme, pick: @escaping (String) -> Void) {
        (self.theme, self.pick) = (theme, pick)
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: 27)
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.frame = bounds
        addSubview(label)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func beginTracking(_ touch: UITouch, with _: UIEvent?) -> Bool {
        let start = touch.location(in: board)
        let timer = Timer(timeInterval: ToneHold.wait, repeats: false) { [weak self] _ in self?.openTones(from: start) }
        RunLoop.main.add(timer, forMode: .common)
        waiting?.invalidate()
        waiting = timer
        return true
    }

    private func openTones(from start: CGPoint) {
        guard let board else { return }
        picker = TonePicker.open(emoji, theme: theme, over: convert(bounds, to: board), from: start, on: board, pick: pick)
    }

    override func continueTracking(_ touch: UITouch, with _: UIEvent?) -> Bool {
        picker.map { $0.follow(touch.location(in: $0)) }
        return true
    }

    override func endTracking(_ touch: UITouch?, with _: UIEvent?) {
        waiting?.invalidate()
        if let picker {
            if let touch { picker.release(touch.location(in: picker)) }
        } else if let touch, bounds.insetBy(dx: -8, dy: -12).contains(touch.location(in: self)) {
            pick(emoji)
        }
    }

    override func cancelTracking(with _: UIEvent?) {
        waiting?.invalidate()
        picker?.removeFromSuperview()
    }

    override func accessibilityActivate() -> Bool { pick(emoji); return true }
}

/// The search field on top of the emoji. It only opens the search.
final class SearchButton: UIButton {
    init(_ theme: Theme, isHebrew: Bool, open: @escaping () -> Void) {
        super.init(frame: .zero)
        accessibilityLabel = "Search emoji"
        semanticContentAttribute = .forceLeftToRight
        contentHorizontalAlignment = .leading
        var look = UIButton.Configuration.plain()
        look.image = .lens(16)
        look.imagePadding = 6
        look.baseForegroundColor = theme.dim
        look.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 11, bottom: 0, trailing: 11)
        look.attributedTitle = AttributedString(isHebrew ? "חיפוש אימוג׳י" : "Search Emoji", attributes: AttributeContainer([.font: theme.font(17)]))
        look.background.backgroundColor = theme.panel
        look.background.cornerRadius = 13
        look.cornerStyle = .fixed
        configuration = look
        addAction(UIAction { _ in open() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }
}

private extension UIImage {
    static func lens(_ size: Double) -> UIImage? {
        UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
    }
}

/// Holding an emoji that has skin tones shows them. Slide to one and let go, or let go first and tap one.
final class ToneHold: NSObject {
    static let wait = 0.35
    private weak var list: UICollectionView?
    private let theme: Theme, emoji: (IndexPath) -> String, pick: (String) -> Void
    private weak var picker: TonePicker?

    /// `pick` gets the emoji in its new tone, which is remembered by then.
    init(_ list: UICollectionView, theme: Theme, emoji: @escaping (IndexPath) -> String, pick: @escaping (String) -> Void) {
        (self.list, self.theme, self.emoji, self.pick) = (list, theme, emoji, pick)
        super.init()
        let press = UILongPressGestureRecognizer(target: self, action: #selector(held))
        press.minimumPressDuration = Self.wait
        list.addGestureRecognizer(press)
    }

    @objc private func held(_ press: UILongPressGestureRecognizer) {
        switch press.state {
        case .began:
            guard let list, let path = list.indexPathForItem(at: press.location(in: list)), let cell = list.cellForItem(at: path), let board = list.board else { return }
            picker = TonePicker.open(emoji(path), theme: theme, over: cell.convert(cell.bounds, to: board), from: press.location(in: board), on: board, pick: pick)
        case .changed: picker.map { $0.follow(press.location(in: $0)) }
        case .ended: picker.map { $0.release(press.location(in: $0)) }
        default: picker?.removeFromSuperview()
        }
    }
}

private extension UIView {
    /// The keyboard's own view, so that the bubble can lie over the strip as well.
    var board: UIView? { sequence(first: self, next: \.superview).first { $0 is Board } }
}

/// The six tones in a bubble. It covers the whole keyboard, so a tap next to the bubble closes it.
final class TonePicker: UIView {
    private static let side = 44.0, height = 48.0, edge = 6.0
    private let bubble = UIVisualEffectView()
    private var looks: [UILabel] = []
    private let theme: Theme, over: CGRect, start: CGPoint, pick: (Int) -> Void
    private var hasMoved = false
    private var chosen: Int? { didSet { if chosen != oldValue { paint() } } }

    /// Nil for an emoji without tones. `pick` gets it in its new tone, which is remembered by then.
    static func open(_ emoji: String, theme: Theme, over: CGRect, from start: CGPoint, on board: UIView, pick: @escaping (String) -> Void) -> TonePicker? {
        guard Tone.has(emoji) else { return nil }
        let plain = Emoji.plain(emoji)
        let picker = TonePicker(plain, theme: theme, over: over, from: start) { tone in
            Remembered.setTone(tone, of: plain)
            pick(Tone.wear(plain, tone))
        }
        picker.frame = board.bounds
        board.addSubview(picker)
        return picker
    }

    private init(_ emoji: String, theme: Theme, over: CGRect, from start: CGPoint, pick: @escaping (Int) -> Void) {
        (self.theme, self.over, self.start, self.pick) = (theme, over, start, pick)
        super.init(frame: .zero)
        bubble.effect = theme.blursPopup ? UIBlurEffect(style: .systemMaterial) : nil
        bubble.contentView.backgroundColor = theme.popup
        bubble.layer.cornerRadius = 14
        bubble.layer.cornerCurve = .continuous
        bubble.clipsToBounds = true
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 10
        layer.shadowOffset = .zero
        addSubview(bubble)
        looks = Tone.all.map { tone in
            let label = UILabel()
            label.text = Tone.wear(emoji, tone)
            label.font = .systemFont(ofSize: 31)
            label.textAlignment = .center
            label.layer.cornerRadius = 10
            label.layer.cornerCurve = .continuous
            label.clipsToBounds = true
            label.isAccessibilityElement = true
            label.accessibilityLabel = label.text
            label.accessibilityTraits = .button
            bubble.contentView.addSubview(label)
            return label
        }
        chosen = Remembered.tone(of: emoji)
        paint()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = Self.side * Double(looks.count) + Self.edge * 2
        let left = min(max(over.midX - width / 2, Apple.side), bounds.width - width - Apple.side)
        // Above the emoji, or under it for the search results, which are at the very top.
        bubble.frame = CGRect(x: left, y: over.minY > 30 ? max(over.minY - Self.height - 4, 2) : over.maxY + 4, width: width, height: Self.height)
        for (i, label) in looks.enumerated() { label.frame = CGRect(x: Self.edge + Self.side * Double(i), y: 3, width: Self.side, height: Self.height - 6) }
        layer.shadowPath = UIBezierPath(roundedRect: bubble.frame, cornerRadius: 14).cgPath
    }

    private func paint() {
        for (i, label) in looks.enumerated() { label.backgroundColor = i == chosen ? theme.accent.withAlphaComponent(0.45) : .clear }
    }

    private func tone(at point: CGPoint) -> Int? {
        guard bubble.frame.insetBy(dx: 0, dy: -8).contains(point) else { return nil }
        return min(max(Int((point.x - bubble.frame.minX - Self.edge) / Self.side), 0), looks.count - 1)
    }

    /// The finger that opened it. It may just let go, and then the bubble waits for a tap.
    func follow(_ point: CGPoint) {
        if hypot(point.x - start.x, point.y - start.y) > 14 { hasMoved = true }
        if hasMoved, let tone = tone(at: point) { chosen = tone }
    }

    func release(_ point: CGPoint) {
        follow(point)
        if hasMoved, let tone = tone(at: point) { take(tone) }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { touchesMoved(touches, with: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent?) {
        if let point = touches.first?.location(in: self), let tone = tone(at: point) { chosen = tone }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent?) {
        if let point = touches.first?.location(in: self), let tone = tone(at: point) { take(tone) } else { removeFromSuperview() }
    }

    private func take(_ tone: Int) {
        removeFromSuperview()
        pick(tone)
    }
}
