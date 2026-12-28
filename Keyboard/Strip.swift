import UIKit

enum Tool: CaseIterable {
    case bar, emoji, snippets, mac, themes

    var name: String {
        switch self {
        case .bar: "Nyxlight bar"
        case .emoji: "Emoji"
        case .snippets: "Snippets"
        case .mac: "Mac"
        case .themes: "Themes"
        }
    }
    func icon(isOpen: Bool) -> UIImage? {
        let name = switch self {
        case .bar: "moon"
        case .emoji: ""
        case .snippets: "bolt"
        case .mac: "laptopcomputer"
        case .themes: "paintpalette"
        }
        if self == .emoji { return .smiley(22) }
        return UIImage(systemName: isOpen && self != .mac ? name + ".fill" : name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium))
    }
}

extension UIImage {
    /// Apple's own smiley comes out as a solid white disc in a keyboard, so this one is drawn.
    static func smiley(_ size: Double) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            let k = size / 24
            let lines = UIBezierPath(ovalIn: CGRect(x: 3 * k, y: 3 * k, width: 18 * k, height: 18 * k))
            lines.move(to: CGPoint(x: 8.2 * k, y: 14 * k))
            lines.addCurve(to: CGPoint(x: 15.8 * k, y: 14 * k), controlPoint1: CGPoint(x: 9.8 * k, y: 17 * k), controlPoint2: CGPoint(x: 14.2 * k, y: 17 * k))
            lines.lineWidth = 1.9 * k
            lines.lineCapStyle = .round
            lines.stroke()
            for x in [9.0, 15] { UIBezierPath(ovalIn: CGRect(x: (x - 1.2) * k, y: 8.6 * k, width: 2.4 * k, height: 2.8 * k)).fill() }
        }.withRenderingMode(.alwaysTemplate)
    }
}

/// The row above the keys: a button for each tool, or the Nyxlight bar once that is open.
final class StripView: UIView {
    var theme = Theme.apple { didSet { paint() } }
    var open: Tool? { didSet { paint() } }
    /// What's typed in the bar.
    var question = "" { didSet { showQuestion() } }
    var choose: (Tool) -> Void = { _ in }
    var takeAnswer: () -> Void = {}
    /// Something else in place of the whole row, for as long as it's set.
    var cover: UIView? {
        didSet {
            oldValue?.removeFromSuperview()
            showOffers()
            guard let cover else { return }
            cover.frame = bounds
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(cover)
        }
    }

    /// While a word is typed, what's offered for it stands where the tools are. Nil brings the tools back.
    var offers: [Offer]? { didSet { if offers != oldValue { showOffers() } } }
    /// The word that was just fixed, next to the tools, to put it back.
    var undo: String? { didSet { if undo != oldValue { showOffers() } } }
    var take: (Offer) -> Void = { _ in }
    /// True when something other than the tools is in the row.
    var filled: (Bool) -> Void = { _ in }
    var takeBack: () -> Void = {}

    struct Offer: Equatable {
        enum Kind { case typed, fix, other }
        let text: String, kind: Kind
    }

    private let buttons = Tool.allCases.map { tool in (tool: tool, button: UIButton(type: .custom)) }
    private let line = UILabel()
    private let answer = UIButton(type: .custom)
    private let row = UIStackView()
    private let back = UIButton(type: .custom)
    private let words = UIStackView()
    /// Next to the words, for a tool in the middle of one.
    private let more = UIButton(type: .custom)
    private let offerRow = UIStackView()
    private var slots: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The same order on a phone in Hebrew.
        row.semanticContentAttribute = .forceLeftToRight
        row.spacing = 6
        row.frame = bounds
        row.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(row)
        for (tool, button) in buttons {
            button.accessibilityLabel = tool.name
            button.layer.cornerCurve = .continuous
            button.addAction(UIAction { [weak self] _ in self?.choose(tool) }, for: .touchUpInside)
            row.addArrangedSubview(button)
        }
        line.accessibilityIdentifier = "question"
        line.lineBreakMode = .byTruncatingHead
        line.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        answer.accessibilityIdentifier = "answer"
        answer.layer.cornerCurve = .continuous
        answer.setContentHuggingPriority(.required, for: .horizontal)
        answer.addAction(UIAction { [weak self] _ in self?.takeAnswer() }, for: .touchUpInside)
        row.addArrangedSubview(line)
        row.addArrangedSubview(answer)
        back.accessibilityIdentifier = "undo"
        back.addAction(UIAction { [weak self] _ in self?.takeBack() }, for: .touchUpInside)
        row.addArrangedSubview(back)
        words.distribution = .fillEqually
        words.spacing = 4
        more.accessibilityLabel = "Tools"
        more.setImage(UIImage(systemName: "square.grid.2x2", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        more.addAction(UIAction { [weak self] _ in self?.offers = nil }, for: .touchUpInside)
        more.widthAnchor.constraint(equalToConstant: 38).isActive = true
        offerRow.semanticContentAttribute = .forceLeftToRight
        offerRow.spacing = 4
        offerRow.frame = bounds
        offerRow.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        offerRow.isHidden = true
        offerRow.addArrangedSubview(more)
        offerRow.addArrangedSubview(words)
        addSubview(offerRow)
        slots = (0 ..< 3).map { i in
            let slot = UIButton(type: .custom)
            slot.accessibilityIdentifier = "offer\(i)"
            slot.layer.cornerCurve = .continuous
            slot.addAction(UIAction { [weak self] _ in
                guard let self, let offers, offers.indices.contains(i) else { return }
                take(offers[i])
            }, for: .touchUpInside)
            words.addArrangedSubview(slot)
            return slot
        }
        buttons[0].button.widthAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        paint()
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    /// The icon jumps a little when its tool opens.
    func hop(_ tool: Tool) {
        guard let icon = buttons.first(where: { $0.tool == tool })?.button.imageView else { return }
        icon.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.45, initialSpringVelocity: 6, options: .allowUserInteraction) { icon.transform = .identity }
    }

    private func paint() {
        let isBar = open == .bar
        row.distribution = isBar ? .fill : .fillEqually
        for (tool, button) in buttons {
            button.isHidden = isBar && tool != .bar
            button.setContentHuggingPriority(isBar ? .required : .defaultLow, for: .horizontal)
            let isOpen = tool == open
            button.setImage(tool.icon(isOpen: isOpen), for: .normal)
            button.tintColor = isOpen ? theme.onAccent : theme.text
            button.backgroundColor = isOpen ? theme.accent : .clear
            button.layer.cornerRadius = theme.corner
            button.accessibilityTraits = isOpen ? [.button, .selected] : .button
        }
        line.isHidden = !isBar
        answer.layer.cornerRadius = theme.corner
        showQuestion()
        showOffers()
    }

    private func showOffers() {
        let isOffering = offers != nil && open == nil && cover == nil
        row.isHidden = isOffering || cover != nil
        offerRow.isHidden = !isOffering
        more.tintColor = theme.dim
        filled(isOffering || cover != nil || undo != nil || open == .bar)
        back.isHidden = undo == nil || open != nil
        if let undo { dress(back, "↩\u{FE0E} " + undo, isMarked: true); back.accessibilityLabel = "Undo \(undo)" }
        guard isOffering, let offers else { return }
        // Hebrew goes on from right to left.
        let isHebrew = offers.first?.text.unicodeScalars.contains { ("א" ... "ת").contains($0) } == true
        words.semanticContentAttribute = isHebrew ? .forceRightToLeft : .forceLeftToRight
        for (i, slot) in slots.enumerated() {
            let offer = offers.indices.contains(i) ? offers[i] : nil
            // The empty ones keep their place, so that the others don't jump around.
            slot.alpha = offer == nil ? 0 : 1
            slot.isUserInteractionEnabled = offer != nil
            slot.accessibilityElementsHidden = offer == nil
            guard let offer else { continue }
            dress(slot, offer.kind == .typed ? isHebrew ? "”\(offer.text)”" : "“\(offer.text)”" : offer.text, isMarked: offer.kind == .fix)
            slot.accessibilityLabel = offer.text
        }
    }

    private func dress(_ button: UIButton, _ text: String, isMarked: Bool) {
        UIView.performWithoutAnimation {
            button.setTitle(text, for: .normal)
            button.setTitleColor(theme.text, for: .normal)
            button.titleLabel?.font = theme.font(17)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.7
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.backgroundColor = isMarked ? theme.key : .clear
            button.layer.cornerRadius = theme.corner
            button.layoutIfNeeded()
        }
    }

    private func showQuestion() {
        let isEmpty = question.isEmpty
        let text = NSMutableAttributedString(string: isEmpty ? "" : "\u{200E}" + question, attributes: [.foregroundColor: theme.text, .font: theme.font(18, .semibold)])
        text.append(NSAttributedString(string: "|", attributes: [.foregroundColor: theme.accent, .font: theme.font(18)]))
        if isEmpty { text.append(NSAttributedString(string: " 240 + 18%", attributes: [.foregroundColor: theme.dim, .font: theme.font(16)])) }
        line.attributedText = text
        line.accessibilityLabel = question

        let result = Maths.answer(question)
        answer.isHidden = open != .bar || result == nil
        var look = UIButton.Configuration.plain()
        look.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12)
        var title: String, canTake = false
        switch result {
        case .number(let number): title = "= \(number)"; canTake = true
        case .divideByZero: title = "Can’t divide by 0"
        case nil: title = ""
        }
        look.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: theme.font(17, .semibold), .foregroundColor: canTake ? theme.onAccent : theme.dim]))
        look.titleLineBreakMode = .byTruncatingTail
        answer.configuration = look
        answer.backgroundColor = canTake ? theme.accent : .clear
        answer.isUserInteractionEnabled = canTake
        answer.accessibilityLabel = title
    }
}
