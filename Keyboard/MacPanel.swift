import UIKit

/// What's on the Mac: its clipboard, timers and a few commands. It only talks to the mailbox while it's open.
final class MacPanel: UIView {
    private enum Tab: Int, CaseIterable {
        case copies, timers, commands
        var name: String { ["Clipboard", "Timers", "Commands"][rawValue] }
        var icon: String { ["doc.on.clipboard", "timer", "command"][rawValue] }
    }

    /// Goes in the last row, between the two keys.
    let tabs = UISegmentedControl()
    /// It opens where it was.
    private static var tab = Tab.copies
    /// From the last time, so there's something right away. Only in memory, never in a file.
    private static var copies: [LinkTalk.Copy] = [], seen = 0, from = Data()

    private let theme: Theme
    private let click: () -> Void
    private let pick: (String) -> Void
    private let list = UIStackView()
    private let scroll = UIScrollView()
    private let status = UILabel()
    private var link: MacLink?
    private var isMadeUp = false
    private var isReady = false
    private var looking: Task<Void, Never>?
    private var everySecond: Timer?

    private var clocks: [LinkTalk.Clock] = []
    /// Started here, until the Mac says so too.
    private var pending: [LinkTalk.Clock] = []
    private var commands: [LinkTalk.Command] = []
    private var answers: [String: LinkTalk.Answer] = [:]
    private var pressed: String?
    private var countdowns: [(label: UILabel, ends: Date)] = []

    init(theme: Theme, shelf: Shelf?, hasFullAccess: Bool, click: @escaping () -> Void, pick: @escaping (String) -> Void) {
        self.theme = theme
        self.click = click
        self.pick = pick
        super.init(frame: .zero)
        build()
        #if DEBUG
        isMadeUp = shelf.flatMap { try? $0.read(MacLink.madeUp) } != nil
        #endif
        if isMadeUp {
            pretend()
        } else if !hasFullAccess {
            say("Turn on Allow Full Access for this keyboard in Settings, so it can reach your Mac.")
        } else if let shelf, let pairing = MacLink.load(shelf.group) {
            link = MacLink(pairing)
            if Self.from != pairing.key { (Self.copies, Self.seen, Self.from) = ([], 0, pairing.key) }
        } else {
            say("Pair this iPhone with your Mac first: open the app and tap Mac.")
        }
        isReady = isMadeUp || link != nil
        tabs.isEnabled = isReady
        if isReady { show() }
    }

    required init?(coder: NSCoder) { fatalError("Made in code only") }

    private func build() {
        for tab in Tab.allCases {
            let icon = UIImage(systemName: tab.icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium))
            icon?.accessibilityLabel = tab.name
            tabs.insertSegment(with: icon, at: tab.rawValue, animated: false)
        }
        tabs.selectedSegmentIndex = Self.tab.rawValue
        tabs.selectedSegmentTintColor = theme.accent
        tabs.setTitleTextAttributes([.foregroundColor: theme.text], for: .normal)
        tabs.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            click()
            Self.tab = Tab(rawValue: tabs.selectedSegmentIndex) ?? .copies
            say(nil)
            show()
            look()
        }, for: .valueChanged)

        status.font = theme.font(15)
        status.textColor = theme.dim
        status.textAlignment = .center
        status.numberOfLines = 4
        status.isHidden = true
        scroll.topEdgeEffect.isHidden = true
        list.axis = .vertical
        list.spacing = 6
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(list)
        let all = UIStackView(arrangedSubviews: [status, scroll])
        all.axis = .vertical
        all.spacing = 6
        all.translatesAutoresizingMaskIntoConstraints = false
        addSubview(all)
        NSLayoutConstraint.activate([
            all.topAnchor.constraint(equalTo: topAnchor), all.bottomAnchor.constraint(equalTo: bottomAnchor),
            all.leadingAnchor.constraint(equalTo: leadingAnchor), all.trailingAnchor.constraint(equalTo: trailingAnchor),
            list.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), list.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor), list.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            list.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
    }

    /// Looks while it's on screen, and not a second longer.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        everySecond?.invalidate()
        looking?.cancel()
        guard window != nil, isReady else { return }
        look()
        let clock = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(clock, forMode: .common)
        everySecond = clock
    }

    deinit { looking?.cancel(); everySecond?.invalidate() }

    private func say(_ text: String?) {
        status.text = text
        status.isHidden = text == nil
    }

    // MARK: News from the Mac

    private func look() {
        looking?.cancel()
        guard let link, window != nil else { return }
        let isCopies = Self.tab == .copies
        looking = Task { @MainActor [weak self] in
            var since = isCopies ? Self.seen : 0, isFirst = true
            while !Task.isCancelled {
                do {
                    let news = try await link.look(at: isCopies ? LinkTalk.copies : LinkTalk.state, since: since, wait: isFirst ? 0 : 20)
                    guard !Task.isCancelled, let self else { return }
                    since = news.seq
                    if isFirst || !news.boxes.isEmpty { isCopies ? self.takeCopies(news) : self.takeState(news) }
                    if self.isTrouble { self.isTrouble = false; self.say(nil) }
                    isFirst = false
                } catch {
                    guard !Task.isCancelled, let self else { return }
                    let trouble = error as? MacLink.Trouble ?? .unreachable
                    self.isTrouble = true
                    self.say(trouble.words)
                    if case .notPaired = trouble { return }
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        }
    }

    private var isTrouble = false

    private func takeCopies(_ news: MacLink.News) {
        let new = news.boxes.compactMap { try? JSONDecoder().decode(LinkTalk.Copy.self, from: $0.data) }
        let isThere = Set(news.ids), isNew = Set(new.map(\.id))
        Self.copies = (new + Self.copies.filter { isThere.contains($0.id) && !isNew.contains($0.id) }).sorted { $0.at > $1.at }
        Self.seen = news.seq
        show()
    }

    private func takeState(_ news: MacLink.News) {
        for box in news.boxes {
            switch box.id {
            case LinkTalk.timers:
                clocks = (try? JSONDecoder().decode([LinkTalk.Clock].self, from: box.data)) ?? []
                pending.removeAll { mine in clocks.contains { $0.id == mine.id } }
            case LinkTalk.commands: commands = (try? JSONDecoder().decode([LinkTalk.Command].self, from: box.data)) ?? []
            case LinkTalk.answer: if let answer = try? JSONDecoder().decode(LinkTalk.Answer.self, from: box.data) { heard(answer) }
            default: break
            }
        }
        show()
    }

    private func give(_ ask: LinkTalk.Ask, then done: @escaping (String) -> Void = { _ in }) {
        guard let link else { return done("") }
        Task { @MainActor [weak self] in
            do { done(try await link.give(ask)) } catch {
                self?.pressed = nil
                self?.pending.removeAll { $0.id == ask.id }
                self?.show()
                self?.say((error as? MacLink.Trouble ?? .unreachable).words.replacingOccurrences(of: " Trying again…", with: ""))
            }
        }
    }

    // MARK: Showing it

    private func show() {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        countdowns = []
        switch Self.tab {
        case .copies: showCopies()
        case .timers: showTimers()
        case .commands: showCommands()
        }
    }

    private func line(_ text: String, _ size: Double = 15, _ weight: UIFont.Weight = .regular, _ color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = theme.font(size, weight)
        label.textColor = color ?? theme.text
        return label
    }

    private func icon(_ name: String) -> UIImageView {
        let view = UIImageView(image: UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)))
        view.tintColor = theme.accent
        view.contentMode = .center
        view.widthAnchor.constraint(equalToConstant: 28).isActive = true
        return view
    }

    private func row(_ views: [UIView], name: String, _ work: @escaping () -> Void) {
        let row = UIStackView(arrangedSubviews: views)
        row.semanticContentAttribute = .forceLeftToRight
        row.spacing = 10
        list.addArrangedSubview(Card(row, theme: theme, height: 46, name: name) { _ in work() })
    }

    private func empty(_ text: String) {
        let label = line(text, 15, .regular, theme.dim)
        label.textAlignment = .center
        label.numberOfLines = 3
        label.heightAnchor.constraint(equalToConstant: 100).isActive = true
        list.addArrangedSubview(label)
    }

    private func showCopies() {
        row([icon("paperplane"), line("Throw what I copied to the Mac", 15, .medium)], name: "Throw to Mac") { [weak self] in self?.throwCopied() }
        for copy in Self.copies {
            let flat = copy.text.split(whereSeparator: \.isNewline).first { $0.contains { !$0.isWhitespace } }.map { String($0.prefix(120)).trimmingCharacters(in: .whitespaces) } ?? ""
            let text = line(flat)
            text.textAlignment = flat.unicodeScalars.contains { ("א" ... "ת").contains($0) } ? .right : .left
            row([icon(copy.kind == "link" ? "link" : copy.kind == "color" ? "paintpalette" : "text.alignleft"), text], name: flat) { [weak self] in self?.pick(copy.text) }
        }
        if Self.copies.isEmpty { empty("What you copy on the Mac shows up here.") }
    }

    private func throwCopied() {
        click()
        let board = UIPasteboard.general
        if board.hasImages, !board.hasStrings {
            // Straight from the clipboard's own data: a whole photo in memory could be too much for a keyboard.
            guard let type = board.types.first(where: { ["public.jpeg", "public.heic", "public.png"].contains($0) }), let photo = board.data(forPasteboardType: type) else { return say("That picture can’t be thrown.") }
            say("Throwing the photo…")
            Task { @MainActor [weak self] in
                guard let small = await Task.detached(operation: { MacLink.shrink(photo) }).value else { self?.say("That picture can’t be thrown."); return }
                self?.give(LinkTalk.Ask(.photo, photo: small)) { _ in self?.say("On its way to your Mac") }
            }
        } else if let text = board.string ?? board.url?.absoluteString, !text.isEmpty {
            give(LinkTalk.Ask(.text, text: text)) { [weak self] _ in self?.say("On its way to your Mac") }
        } else {
            say("There’s nothing copied on this iPhone.")
        }
    }

    // MARK: Timers

    private func showTimers() {
        let starts = UIStackView()
        starts.distribution = .fillEqually
        starts.spacing = 6
        starts.semanticContentAttribute = .forceLeftToRight
        for minutes in [5, 10, 20, 30, 60] {
            let label = line("\(minutes)", 18, .semibold)
            label.textAlignment = .center
            starts.addArrangedSubview(Card(label, theme: theme, height: 46, name: "\(minutes) min") { [weak self] _ in self?.begin(minutes) })
        }
        list.addArrangedSubview(starts)
        let shown = (clocks + pending).filter { $0.ends > Date() }.sorted { $0.ends < $1.ends }
        for clock in shown {
            let isPending = pending.contains { $0.id == clock.id }
            let left = line(Self.left(clock.ends), 18, .semibold)
            left.font = .monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
            left.setContentHuggingPriority(.required, for: .horizontal)
            left.setContentCompressionResistancePriority(.required, for: .horizontal)
            countdowns.append((left, clock.ends))
            let name = clock.label.isEmpty ? "\(max(1, clock.seconds / 60)) min" : clock.label
            let label = line(isPending ? name + " · waiting for the Mac" : name, 15, .regular, isPending ? theme.dim : nil)
            let row = UIStackView(arrangedSubviews: [left, label])
            row.spacing = 10
            row.semanticContentAttribute = .forceLeftToRight
            if !isPending {
                for (title, spoken, kind) in [("+1", "One more minute for \(name)", LinkTalk.Ask.Kind.minute), ("Stop", "Stop \(name)", .stop)] {
                    let button = UIButton(type: .custom)
                    button.setTitle(title, for: .normal)
                    button.titleLabel?.font = theme.font(15, .semibold)
                    button.setTitleColor(theme.accent, for: .normal)
                    button.accessibilityLabel = spoken
                    button.widthAnchor.constraint(equalToConstant: 52).isActive = true
                    button.addAction(UIAction { [weak self] _ in
                        self?.click()
                        self?.give(LinkTalk.Ask(kind, id: clock.id))
                        if kind == .stop { self?.clocks.removeAll { $0.id == clock.id }; self?.show() }
                    }, for: .touchUpInside)
                    row.addArrangedSubview(button)
                }
            }
            row.backgroundColor = theme.panel
            row.layer.cornerRadius = 12
            row.isLayoutMarginsRelativeArrangement = true
            row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 4)
            row.heightAnchor.constraint(equalToConstant: 46).isActive = true
            list.addArrangedSubview(row)
        }
        if shown.isEmpty { empty("Tap the minutes, and a timer starts on your Mac.") }
    }

    private func begin(_ minutes: Int) {
        click()
        let now = Date(), clock = LinkTalk.Clock(id: UUID().uuidString.lowercased(), label: "", seconds: minutes * 60, ends: now.addingTimeInterval(Double(minutes * 60)))
        pending.append(clock)
        show()
        give(LinkTalk.Ask(.timer, at: now, text: "", seconds: clock.seconds, id: clock.id))
    }

    private static func left(_ ends: Date) -> String {
        let s = max(0, Int(ends.timeIntervalSinceNow.rounded(.up)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    private func tick() {
        guard Self.tab == .timers else { return }
        if countdowns.contains(where: { $0.ends <= Date() }) { return show() }
        for one in countdowns { one.label.text = Self.left(one.ends) }
    }

    // MARK: Commands

    private func showCommands() {
        for command in commands {
            let views = [icon(command.icon), line(command.name)]
            row(views, name: command.name) { [weak self] in self?.press(command) }
        }
        if commands.isEmpty { empty("The commands you allow in Nyxlight show up here.") }
    }

    private func press(_ command: LinkTalk.Command) {
        click()
        guard pressed == nil else { return }
        pressed = ""
        say("\(command.name)…")
        if isMadeUp {
            pressed = nil
            return say("Muted")
        }
        give(LinkTalk.Ask(.press, id: command.id)) { [weak self] id in
            guard let self else { return }
            pressed = id
            if let answer = answers[id] { return heard(answer) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                guard let self, pressed == id else { return }
                pressed = nil
                say("No answer from the Mac. It may be asleep.")
            }
        }
    }

    /// The answer can be here before the mailbox said that it has the question.
    private func heard(_ answer: LinkTalk.Answer) {
        answers = [answer.to: answer]
        guard pressed == answer.to else { return }
        pressed = nil
        say(answer.text)
    }

    // MARK: Made up, for the checks

    private func pretend() {
        Self.copies = ["Good night, see you at 8", "https://example.com/moon", "נתראה מחר בשמונה", "#9d7bff"].enumerated().map { i, text in
            LinkTalk.Copy(id: "\(i)", text: text, kind: ["text", "link", "text", "color"][i], app: "Notes", at: Date().addingTimeInterval(-Double(i) * 60))
        }
        clocks = [LinkTalk.Clock(id: "a", label: "Pasta", seconds: 600, ends: Date().addingTimeInterval(431))]
        commands = [("play", "Play or pause Spotify", "playpause"), ("next", "Next song", "forward.end"), ("mute", "Mute or unmute", "speaker.slash"),
                    ("screen", "Turn the screen off", "display"), ("ring", "Make the Mac ring", "bell")].map { LinkTalk.Command(id: $0.0, name: $0.1, icon: $0.2) }
    }
}
