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

/// Works when the finger lands, and again and again while it stays.
final class HoldButton: UIButton {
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

/// All of the emoji in one long scroll, with a button for each group.
final class EmojiPanel: UICollectionView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    let groupButtons = UIStackView()
    private let groups: [Emoji.Group]
    private let theme: Theme
    private let isHebrew: Bool
    private let pick: (String) -> Void, search: () -> Void
    private var hold: ToneHold?
    private var current = -1

    init(theme: Theme, language: Page, search: @escaping () -> Void, pick: @escaping (String) -> Void) {
        self.theme = theme
        isHebrew = language == .hebrew
        self.search = search
        self.pick = pick
        let recent = Remembered.emoji
        groups = (recent.isEmpty ? [] : [Emoji.Group(name: "Recent", symbol: "clock", all: recent)]) + Emoji.groups
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        super.init(frame: .zero, collectionViewLayout: layout)
        backgroundColor = .clear
        showsVerticalScrollIndicator = false
        topEdgeEffect.isHidden = true // iOS blurs the first row otherwise
        semanticContentAttribute = .forceLeftToRight
        register(EmojiCell.self, forCellWithReuseIdentifier: "emoji")
        register(SearchButton.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "search")
        dataSource = self
        delegate = self
        groupButtons.distribution = .fillEqually
        groupButtons.semanticContentAttribute = .forceLeftToRight
        for (i, group) in groups.enumerated() {
            let button = UIButton(type: .custom)
            button.setImage(group.symbol.isEmpty ? .smiley(19) : UIImage(systemName: group.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
            button.accessibilityLabel = group.name
            button.addAction(UIAction { [weak self] _ in self?.jump(to: i) }, for: .touchUpInside)
            groupButtons.addArrangedSubview(button)
        }
        mark(0)
        hold = ToneHold(self, theme: theme, emoji: { [weak self] in self?.shown($0) ?? "" }, pick: { [weak self] in
            self?.take($0)
            self?.reloadData()
        })
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private func jump(to group: Int) {
        layoutIfNeeded()
        guard let place = layoutAttributesForItem(at: IndexPath(item: 0, section: group)) else { return }
        // The first one goes all the way up, to the search field.
        setContentOffset(CGPoint(x: 0, y: min(group == 0 ? 0 : place.frame.minY, max(contentSize.height - bounds.height, 0))), animated: false)
        mark(group)
    }

    private func mark(_ group: Int) {
        guard group != current else { return }
        current = group
        for (i, button) in groupButtons.arrangedSubviews.enumerated() { button.tintColor = i == group ? theme.accent : theme.dim }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard isDragging || isDecelerating, let first = indexPathForItem(at: CGPoint(x: 10, y: contentOffset.y + 24)) else { return }
        mark(first.section)
    }

    func numberOfSections(in _: UICollectionView) -> Int { groups.count }
    func collectionView(_: UICollectionView, numberOfItemsInSection section: Int) -> Int { groups[section].all.count }

    func collectionView(_: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = dequeueReusableCell(withReuseIdentifier: "emoji", for: path) as! EmojiCell
        cell.show(shown(path), size: 30)
        return cell
    }

    func collectionView(_: UICollectionView, viewForSupplementaryElementOfKind kind: String, at path: IndexPath) -> UICollectionReusableView {
        let field = dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "search", for: path) as! SearchButton
        field.show(theme, isHebrew: isHebrew, open: search)
        return field
    }

    func collectionView(_: UICollectionView, layout _: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        section == 0 ? CGSize(width: bounds.width, height: 42) : .zero
    }

    /// The recent ones are kept in the tone they had.
    private func shown(_ path: IndexPath) -> String {
        let group = groups[path.section], emoji = group.all[path.item]
        return group.name == "Recent" ? emoji : Remembered.worn(emoji)
    }

    func collectionView(_: UICollectionView, layout _: UICollectionViewLayout, sizeForItemAt _: IndexPath) -> CGSize {
        CGSize(width: (bounds.width / 8).rounded(.down), height: 44)
    }

    func collectionView(_: UICollectionView, didSelectItemAt path: IndexPath) { take(shown(path)) }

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
