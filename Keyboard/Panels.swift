import UIKit

/// Covers the keys while emoji, snippets or themes are open. The last row stays where the keyboard's last row was.
final class PanelView: UIView {
    var close: () -> Void = {}
    var erase: () -> Void = {}
    private let back = UIButton(type: .custom)
    private let delete = HoldButton(type: .custom)
    private let foot = UIStackView()
    private var content: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        foot.semanticContentAttribute = .forceLeftToRight
        foot.spacing = 6
        back.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        delete.work = { [weak self] in self?.erase() }
        delete.accessibilityLabel = "delete"
        foot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(foot)
        NSLayoutConstraint.activate([
            foot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Apple.side),
            foot.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Apple.side),
            foot.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Apple.foot),
            foot.heightAnchor.constraint(equalToConstant: Apple.row),
            back.widthAnchor.constraint(equalToConstant: 56),
            delete.widthAnchor.constraint(equalToConstant: 48),
        ])
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    /// `middle` goes between the two keys in the last row.
    func show(_ new: UIView, middle: UIView? = nil, theme: Theme, language: Page) {
        clear()
        content = new
        new.translatesAutoresizingMaskIntoConstraints = false
        addSubview(new)
        NSLayoutConstraint.activate([
            new.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            new.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Apple.side),
            new.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Apple.side),
            new.bottomAnchor.constraint(equalTo: foot.topAnchor, constant: -8),
        ])
        [back, middle ?? UIView(), delete].forEach(foot.addArrangedSubview)
        back.setTitle(language == .hebrew ? "אבג" : "ABC", for: .normal)
        back.titleLabel?.font = theme.font(18)
        back.setTitleColor(theme.text, for: .normal)
        delete.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19)), for: .normal)
        delete.tintColor = theme.text
        for button in [back, delete] {
            button.backgroundColor = theme.function
            button.layer.cornerRadius = theme.corner
            button.layer.cornerCurve = .continuous
        }
    }

    /// Without the last row, for something that brings its own.
    func fill(_ new: UIView) {
        clear()
        content = new
        new.frame = bounds
        new.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(new)
    }

    /// Comes up from below, quickly.
    func rise() {
        guard let content else { return }
        content.alpha = 0
        content.transform = CGAffineTransform(translationX: 0, y: 14)
        UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0, options: .allowUserInteraction) {
            content.alpha = 1
            content.transform = .identity
        }
    }

    func clear() {
        content?.removeFromSuperview()
        content = nil
        foot.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }
}

/// Easier to hit than it looks.
class WideButton: UIButton {
    override func point(inside point: CGPoint, with _: UIEvent?) -> Bool { bounds.insetBy(dx: -4, dy: -12).contains(point) }
}

/// Works when the finger lands, and again and again while it stays.
final class HoldButton: WideButton {
    var work: () -> Void = {}
    private var timer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addAction(UIAction { [weak self] _ in
            self?.work()
            self?.start(after: 0.5)
        }, for: .touchDown)
        addAction(UIAction { [weak self] _ in self?.stop() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        if window == nil { stop() }
    }

    private func start(after seconds: Double) {
        stop()
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            self?.work()
            self?.start(after: 0.1)
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stop() { timer?.invalidate(); timer = nil }
}

/// The emoji the way Apple has them: search on top, four rows that go on sideways, and the groups in the last row.
/// Measured from a screenshot of Apple's, in points of its 430 wide iPhone, from the top of our view.
final class EmojiPanel: UIView {
    private enum Size {
        static let field = CGRect(x: 9.3, y: 0, width: 411.4, height: 34)
        static let rows = 35.8, step = 53.67, first = 7.2, look = 37.0
        static let foot = 283.6, back = 28.5, groups = 72.7 ... 357.7, delete = 404.3
    }

    private let field: SearchButton
    private let list: EmojiList
    private let back = WideButton(type: .custom), delete = HoldButton(type: .custom)
    private let buttons: [UIButton]
    private let theme: Theme
    private var current = -1

    init(theme: Theme, language: Page, close: @escaping () -> Void, erase: @escaping () -> Void, search: @escaping () -> Void, pick: @escaping (String) -> Void) {
        self.theme = theme
        field = SearchButton(theme, isHebrew: language == .hebrew, open: search)
        let groups = [Emoji.Group(name: "Recent", symbol: "clock", all: Remembered.recent)] + Emoji.shown
        list = EmojiList(groups, theme: theme, step: Size.step, first: Size.first, look: Size.look, pick: pick)
        buttons = groups.map { group in
            let button = WideButton(type: .custom)
            button.setImage(group.symbol.isEmpty ? .smiley(20) : UIImage(systemName: group.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
            button.tintColor = theme.text
            button.accessibilityLabel = group.name
            button.layer.cornerRadius = 15
            return button
        }
        super.init(frame: .zero)
        for (i, button) in buttons.enumerated() { button.addAction(UIAction { [weak self] _ in self?.list.jump(to: i) }, for: .touchUpInside) }
        back.setTitle(language == .hebrew ? "אבג" : "ABC", for: .normal)
        back.titleLabel?.font = theme.font(15)
        back.setTitleColor(theme.text, for: .normal)
        back.addAction(UIAction { _ in close() }, for: .touchUpInside)
        delete.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
        delete.tintColor = theme.text
        delete.accessibilityLabel = "delete"
        delete.work = erase
        for part in [field, list, back, delete] + buttons { addSubview(part) }
        list.reached = { [weak self] in self?.mark($0) }
        mark(0)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let k = bounds.width / Apple.width
        field.frame = CGRect(x: Size.field.minX * k, y: Size.field.minY, width: Size.field.width * k, height: Size.field.height)
        list.frame = CGRect(x: 0, y: Size.rows, width: bounds.width, height: Size.step * 4 + 0.5)
        func put(_ view: UIView, _ x: Double, _ width: Double) { view.frame = CGRect(x: x * k - width / 2, y: Size.foot - 15, width: width, height: 30) }
        put(back, Size.back, 44)
        put(delete, Size.delete, 40)
        let step = (Size.groups.upperBound - Size.groups.lowerBound) / Double(buttons.count - 1)
        for (i, button) in buttons.enumerated() { put(button, Size.groups.lowerBound + step * Double(i), 30) }
    }

    private func mark(_ group: Int) {
        guard group != current else { return }
        current = group
        for (i, button) in buttons.enumerated() { button.backgroundColor = i == group ? theme.text.withAlphaComponent(0.18) : .clear }
    }
}

private final class EmojiList: UICollectionView, UICollectionViewDataSource, UICollectionViewDelegate {
    /// The first group on screen.
    var reached: (Int) -> Void = { _ in }
    private let groups: [Emoji.Group]
    private let first: Double, look: Double
    private let pick: (String) -> Void
    private var hold: ToneHold?

    init(_ groups: [Emoji.Group], theme: Theme, step: Double, first: Double, look: Double, pick: @escaping (String) -> Void) {
        (self.groups, self.first, self.look, self.pick) = (groups, first, look, pick)
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: step, height: step)
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 0, left: first, bottom: 0, right: first)
        super.init(frame: .zero, collectionViewLayout: layout)
        backgroundColor = .clear
        showsHorizontalScrollIndicator = false
        // iOS blurs the first ones otherwise.
        for edge in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { edge.isHidden = true }
        semanticContentAttribute = .forceLeftToRight
        register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        dataSource = self
        delegate = self
        hold = ToneHold(self, theme: theme, emoji: { [weak self] in self?.shown($0) ?? "" }, pick: { [weak self] in
            self?.take($0)
            self?.reloadData()
        })
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    func jump(to group: Int) {
        layoutIfNeeded()
        guard let place = layoutAttributesForItem(at: IndexPath(item: 0, section: group)) else { return }
        setContentOffset(CGPoint(x: min(place.frame.minX - first, max(contentSize.width - bounds.width, 0)), y: 0), animated: false)
        reached(group)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard isDragging || isDecelerating, let first = indexPathForItem(at: CGPoint(x: contentOffset.x + 40, y: 24)) else { return }
        reached(first.section)
    }

    func numberOfSections(in _: UICollectionView) -> Int { groups.count }
    func collectionView(_: UICollectionView, numberOfItemsInSection section: Int) -> Int { groups[section].all.count }

    func collectionView(_: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = dequeueReusableCell(withReuseIdentifier: "emoji", for: path) as! EmojiCell
        cell.show(shown(path), size: look)
        return cell
    }

    func collectionView(_: UICollectionView, didSelectItemAt path: IndexPath) { take(shown(path)) }

    /// The recent ones are kept in the tone they had.
    private func shown(_ path: IndexPath) -> String {
        let emoji = groups[path.section].all[path.item]
        return path.section == 0 ? emoji : Remembered.worn(emoji)
    }

    private func take(_ emoji: String) {
        Remembered.use(emoji)
        pick(emoji)
    }
}

final class SnippetsPanel: UIScrollView {
    init(_ snippets: [Snippet], theme: Theme, pick: @escaping (Snippet) -> Void) {
        super.init(frame: .zero)
        topEdgeEffect.isHidden = true
        let list = UIStackView()
        list.axis = .vertical
        list.spacing = 6
        list.translatesAutoresizingMaskIntoConstraints = false
        addSubview(list)
        NSLayoutConstraint.activate([
            list.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            list.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            list.widthAnchor.constraint(equalTo: frameLayoutGuide.widthAnchor),
        ])
        for snippet in snippets where !snippet.text.isEmpty {
            let name = UILabel(), text = UILabel()
            name.text = snippet.name
            name.font = theme.font(15, .bold)
            name.textColor = theme.accent
            name.widthAnchor.constraint(equalToConstant: 60).isActive = true
            text.text = snippet.text
            text.font = theme.font(15)
            text.textColor = theme.text
            text.textAlignment = .left
            let row = UIStackView(arrangedSubviews: [name, text])
            row.semanticContentAttribute = .forceLeftToRight
            row.spacing = 12
            list.addArrangedSubview(Card(row, theme: theme, height: 46, name: snippet.text) { _ in pick(snippet) })
        }
        if list.arrangedSubviews.isEmpty {
            let empty = UILabel()
            empty.text = "No snippets yet. Add them in the app."
            empty.font = theme.font(15)
            empty.textColor = theme.dim
            empty.textAlignment = .center
            empty.heightAnchor.constraint(equalToConstant: 120).isActive = true
            list.addArrangedSubview(empty)
        }
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }
}

/// A small keyboard for every theme, each with its own scene running.
final class ThemesPanel: UIScrollView {
    /// `pick` also gets the card, so that the new theme can open from it.
    init(_ themes: [Theme], current: Theme, isStill: Bool, pick: @escaping (Theme, UIView) -> Void) {
        super.init(frame: .zero)
        topEdgeEffect.isHidden = true
        bottomEdgeEffect.isHidden = true
        showsVerticalScrollIndicator = false
        let list = UIStackView()
        list.axis = .vertical
        list.spacing = 8
        list.translatesAutoresizingMaskIntoConstraints = false
        addSubview(list)
        NSLayoutConstraint.activate([
            list.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            list.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            list.widthAnchor.constraint(equalTo: frameLayoutGuide.widthAnchor),
        ])
        for start in stride(from: 0, to: themes.count, by: 3) {
            let row = UIStackView(arrangedSubviews: themes[start ..< min(start + 3, themes.count)].map { theme in
                let keys = UIStackView(arrangedSubviews: [theme.key, theme.key, theme.accent].map { color in
                    let key = UIView()
                    key.backgroundColor = color
                    key.layer.cornerRadius = min(theme.corner, 6)
                    key.widthAnchor.constraint(equalToConstant: 18).isActive = true
                    key.heightAnchor.constraint(equalToConstant: 22).isActive = true
                    return key
                } + [UIView()])
                keys.spacing = 4
                // The name sits on a space bar, so it can be read over any scene.
                let name = UILabel()
                name.text = theme.name
                name.font = theme.font(12, .semibold)
                name.textColor = theme.text
                name.textAlignment = .center
                name.adjustsFontSizeToFitWidth = true
                name.minimumScaleFactor = 0.8
                name.backgroundColor = theme.key
                name.layer.cornerRadius = min(theme.corner, 7)
                name.clipsToBounds = true
                name.heightAnchor.constraint(equalToConstant: 24).isActive = true
                let inside = UIStackView(arrangedSubviews: [keys, name])
                inside.axis = .vertical
                inside.distribution = .equalSpacing
                let card = Card(inside, theme: theme, height: 76, name: theme.name) { pick(theme, $0) }
                card.backgroundColor = theme.board ?? .modes(light: UIColor(hex: 0xd5d7dd), dark: UIColor(hex: 0x2b2b2d))
                card.showScene(theme, isStill: isStill)
                card.layer.borderWidth = theme.id == current.id ? 2.5 : 0
                card.layer.borderColor = current.accent.resolvedColor(with: traitCollection).cgColor
                if theme.id == current.id { card.accessibilityTraits.insert(.selected) }
                return card
            })
            row.spacing = 8
            row.distribution = .fillEqually
            row.semanticContentAttribute = .forceLeftToRight
            list.addArrangedSubview(row)
        }
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    /// Down to the chosen one, if it's further than the first look goes.
    func showChosen() {
        layoutIfNeeded()
        func find(in view: UIView) -> UIView? {
            view.accessibilityTraits.contains(.selected) ? view : view.subviews.lazy.compactMap(find).first
        }
        if let chosen = subviews.lazy.compactMap(find).first { scrollRectToVisible(chosen.convert(chosen.bounds, to: self), animated: false) }
    }
}

/// Every color there is, for the theme of your own.
final class HueSlider: UIControl {
    var hue: Double { didSet { place() } }
    private let rainbow = CAGradientLayer(), thumb = UIView()

    init(_ hue: Double) {
        self.hue = hue
        super.init(frame: .zero)
        rainbow.colors = (0 ... 12).map { UIColor(hue: Double($0) / 12, saturation: 0.65, brightness: 1, alpha: 1).cgColor }
        rainbow.startPoint = CGPoint(x: 0, y: 0.5)
        rainbow.endPoint = CGPoint(x: 1, y: 0.5)
        rainbow.cornerRadius = 9
        layer.addSublayer(rainbow)
        thumb.isUserInteractionEnabled = false
        thumb.bounds = CGRect(x: 0, y: 0, width: 28, height: 28)
        thumb.layer.cornerRadius = 14
        thumb.layer.borderWidth = 3
        thumb.layer.borderColor = UIColor.white.cgColor
        thumb.layer.shadowOpacity = 0.35
        thumb.layer.shadowRadius = 4
        thumb.layer.shadowOffset = CGSize(width: 0, height: 1)
        addSubview(thumb)
        isAccessibilityElement = true
        accessibilityLabel = "Color"
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override func layoutSubviews() {
        super.layoutSubviews()
        rainbow.frame = bounds.insetBy(dx: 10, dy: (bounds.height - 18) / 2)
        place()
    }

    private func place() {
        thumb.center = CGPoint(x: rainbow.frame.minX + rainbow.frame.width * hue, y: bounds.midY)
        thumb.backgroundColor = UIColor(hue: hue, saturation: 0.65, brightness: 1, alpha: 1)
        accessibilityValue = "\(Int(hue * 100))%"
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { follow(touch); return true }
    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { follow(touch); return true }

    private func follow(_ touch: UITouch) {
        guard rainbow.frame.width > 0 else { return }
        // Not quite to the end, where the red of the start comes back.
        hue = min(max((touch.location(in: self).x - rainbow.frame.minX) / rainbow.frame.width, 0), 0.999)
        sendActions(for: .valueChanged)
    }

    override func accessibilityIncrement() { hue = min(hue + 0.05, 0.999); sendActions(for: [.valueChanged, .editingDidEnd]) }
    override func accessibilityDecrement() { hue = max(hue - 0.05, 0); sendActions(for: [.valueChanged, .editingDidEnd]) }
}

/// A button with something laid out in it.
private final class Card: UIControl {
    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { [self] in
                transform = isHighlighted ? CGAffineTransform(scaleX: 0.95, y: 0.95) : .identity
            }
        }
    }

    init(_ inside: UIView, theme: Theme, height: Double?, name: String, _ work: @escaping (UIView) -> Void) {
        super.init(frame: .zero)
        backgroundColor = theme.panel
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        inside.isUserInteractionEnabled = false
        inside.translatesAutoresizingMaskIntoConstraints = false
        addSubview(inside)
        NSLayoutConstraint.activate([
            inside.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            inside.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            inside.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            inside.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])
        if let height { heightAnchor.constraint(equalToConstant: height).isActive = true }
        isAccessibilityElement = true
        accessibilityLabel = name
        accessibilityTraits = .button
        addAction(UIAction { [weak self] _ in if let self { work(self) } }, for: .touchUpInside)
    }

    private var scene: SceneView?

    func showScene(_ theme: Theme, isStill: Bool) {
        guard theme.scene != .none else { return }
        let scene = SceneView(theme, detail: 1)
        scene.isStill = isStill
        insertSubview(scene, at: 0)
        clipsToBounds = true
        self.scene = scene
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // The whole keyboard, made small enough to fill the card.
        let k = max(bounds.width / SceneView.size.width, bounds.height / SceneView.size.height)
        scene?.bounds = CGRect(origin: .zero, size: SceneView.size)
        scene?.center = CGPoint(x: bounds.midX, y: bounds.midY)
        scene?.transform = CGAffineTransform(scaleX: k, y: k)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }
}
