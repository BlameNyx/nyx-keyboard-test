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
    private let pick: (String) -> Void
    private var current = -1

    init(theme: Theme, pick: @escaping (String) -> Void) {
        self.theme = theme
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
        register(Cell.self, forCellWithReuseIdentifier: "emoji")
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
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private func jump(to group: Int) {
        layoutIfNeeded()
        guard let place = layoutAttributesForItem(at: IndexPath(item: 0, section: group)) else { return }
        setContentOffset(CGPoint(x: 0, y: min(place.frame.minY, max(contentSize.height - bounds.height, 0))), animated: false)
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
        let cell = dequeueReusableCell(withReuseIdentifier: "emoji", for: path) as! Cell
        cell.label.text = groups[path.section].all[path.item]
        cell.accessibilityLabel = cell.label.text
        return cell
    }

    func collectionView(_: UICollectionView, layout _: UICollectionViewLayout, sizeForItemAt _: IndexPath) -> CGSize {
        CGSize(width: (bounds.width / 8).rounded(.down), height: 44)
    }

    func collectionView(_: UICollectionView, didSelectItemAt path: IndexPath) {
        let emoji = groups[path.section].all[path.item]
        Remembered.emoji = [emoji] + Remembered.emoji.filter { $0 != emoji }
        pick(emoji)
    }

    private final class Cell: UICollectionViewCell {
        let label = UILabel()
        override var isHighlighted: Bool { didSet { label.transform = isHighlighted ? CGAffineTransform(scaleX: 1.25, y: 1.25) : .identity } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 30)
            label.textAlignment = .center
            label.frame = contentView.bounds
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(label)
            isAccessibilityElement = true
            accessibilityTraits = .keyboardKey
        }

        required init?(coder: NSCoder) { fatalError("Made in code only") }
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
            list.addArrangedSubview(Card(row, theme: theme, height: 46, name: snippet.text) { pick(snippet) })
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

final class ThemesPanel: UIStackView {
    init(_ themes: [Theme], current: Theme, pick: @escaping (Theme) -> Void) {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 8
        distribution = .fillEqually
        for start in stride(from: 0, to: themes.count, by: 3) {
            let row = UIStackView(arrangedSubviews: themes[start ..< min(start + 3, themes.count)].map { theme in
                let keys = UIStackView(arrangedSubviews: [theme.key, theme.key, theme.accent].map { color in
                    let key = UIView()
                    key.backgroundColor = color
                    key.layer.cornerRadius = min(theme.corner, 5)
                    key.widthAnchor.constraint(equalToConstant: 18).isActive = true
                    key.heightAnchor.constraint(equalToConstant: 22).isActive = true
                    return key
                } + [UIView()])
                keys.spacing = 4
                let name = UILabel()
                name.text = theme.name
                name.font = theme.font(12, .semibold)
                name.textColor = theme.text
                name.numberOfLines = 2
                let inside = UIStackView(arrangedSubviews: [keys, name])
                inside.axis = .vertical
                inside.distribution = .equalSpacing
                let card = Card(inside, theme: theme, height: nil, name: theme.name) { pick(theme) }
                card.backgroundColor = theme.board ?? .modes(light: UIColor(hex: 0xd5d7dd), dark: UIColor(hex: 0x2b2b2d))
                card.layer.borderWidth = theme.id == current.id ? 2 : 0
                card.layer.borderColor = current.accent.resolvedColor(with: traitCollection).cgColor
                if theme.id == current.id { card.accessibilityTraits.insert(.selected) }
                return card
            })
            row.spacing = 8
            row.distribution = .fillEqually
            row.semanticContentAttribute = .forceLeftToRight
            addArrangedSubview(row)
        }
    }

    required init(coder: NSCoder) { fatalError("Made in code only") }
}

/// A button with something laid out in it.
private final class Card: UIControl {
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    init(_ inside: UIView, theme: Theme, height: Double?, name: String, _ work: @escaping () -> Void) {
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
        addAction(UIAction { _ in work() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }
}
