import XCTest

/// Turns the keyboard on like a person would, types with it, opens its tools, and runs the sharing test with Full Access on.
/// Each test starts on its own fresh iPhone, so they can run at the same time.
/// The pictures are looked at by hand, next to Apple's keyboard.
final class Checks: XCTestCase {
    private let app = XCUIApplication()
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")

    override func setUp() { continueAfterFailure = true }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    private func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name; picture.lifetime = .keepAlways
        add(picture)
    }

    private func note(_ name: String, _ text: String) {
        let file = XCTAttachment(string: text)
        file.name = name; file.lifetime = .keepAlways
        add(file)
    }

    /// Adds the keyboard in Settings, once.
    private func addKeyboard() -> Bool {
        app.launch()
        wait(2); shot("01-app")
        settings.launch()
        for row in ["General", "Keyboard", "Keyboards", "Add New Keyboard", "Keyboard Test"] { guard open(row) else { return false } }
        shot("03-keyboards")
        return true
    }

    func testTyping() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        shot("02-access-off"); note("tree", app.debugDescription)
        type()
        habits()
        note("verdict-off", verdict)
    }

    func testWords() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        func write(_ text: String) { for letter in text { press(letter == " " ? "space" : String(letter)) } }
        func offers() -> String { (0 ..< 3).map { app.buttons["offer\($0)"] }.map { $0.exists ? $0.label : "-" }.joined(separator: " | ") }

        write("teh"); wait(0.4); shot("30-teh"); note("typed-offers-teh", offers())
        XCTAssertEqual(app.buttons["offer1"].label, "the".capitalized)
        write(" "); XCTAssertEqual(typed, "The ")
        wait(1); shot("31-undo"); tap("undo"); XCTAssertEqual(typed, "Teh ")
        // It was put back once, so now it stays.
        write("teh dont "); XCTAssertEqual(typed, "Teh teh don't ")

        write("tomo"); wait(0.4); shot("32-tomo"); note("typed-offers-tomo", offers())
        app.buttons["offer1"].tap(); wait(0.4); XCTAssertEqual(typed, "Teh teh don't tomorrow ")
        write(" "); XCTAssertEqual(typed, "Teh teh don't tomorrow ", "The space after a picked word is there already")

        // In the middle of a word the tools are one tap away.
        write("wor"); tap("Tools"); XCTAssertTrue(app.buttons["Snippets"].isHittable); shot("33-tools")
        write("d ")

        press("language"); write("שלןם"); wait(0.4); shot("34-hebrew"); note("typed-offers-hebrew", offers())
        write(" "); XCTAssertEqual(typed, "Teh teh don't tomorrow word שלום ")
        // Erasing a fix and typing it the same way again says no to it.
        write("תןדה "); for _ in 0 ..< 5 { press("delete") }
        write("תןדה "); XCTAssertTrue(typed.hasSuffix("שלום תןדה "), typed)
        write("תןדה "); XCTAssertTrue(typed.hasSuffix("תןדה תןדה "), "Saved for good: \(typed)")
        // As fast as it goes: nothing may get lost or fixed halfway.
        press("language")
        for name in ["a", "n", "d", "space"] { key(name)?.tap() }
        note("typed-words", typed); XCTAssertTrue(typed.hasSuffix(" and "), typed)
    }

    /// With emoji search open, a tap on the text goes back to typing there.
    func testSearchTap() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        for key in ["h", "i", "space"] { press(key) }
        wait(1.2) // until the tools are back
        for (name, x) in [("moved", 0.02), ("same place", 0.9), ("same place again", 0.9)] {
            if app.buttons["Tools"].exists { tap("Tools") }
            tap("Emoji"); tap("Search emoji"); wait(1)
            XCTAssertTrue(app.buttons["Close search"].exists, "The search didn't open")
            press("f"); wait(1)
            app.textFields["field"].coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap(); wait(1)
            let isOpen = app.buttons["Close search"].exists
            note("typed-search-\(name)", isOpen ? "still in the search" : "back to typing"); shot("95-\(name)")
            XCTAssertFalse(isOpen, "\(name): the search stayed open")
            if isOpen { tap("Close search") }
        }
        press("u"); XCTAssertTrue(typed.contains("u"), typed)
    }

    /// Closed in Hebrew, it opens in Hebrew, also in a new process.
    func testLanguage() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        press("language"); wait(0.5)
        for turn in ["again", "and again"] {
            app.terminate(); wait(2); app.launch(); wait(1); openKeyboard(); wait(1)
            shot("96-\(turn)")
            XCTAssertNotNil(key("ש"), "It opened in English \(turn)")
        }
        press("language"); app.terminate(); wait(2); app.launch(); wait(1); openKeyboard(); wait(1)
        XCTAssertNotNil(key("q"), "It should open in English after English")
    }

    /// The ones with Nyx and the rain, with everything there is to choose. The pictures are for looking at.
    func testNyxThemes() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        func openPanel() {
            if app.buttons["Tools"].exists { tap("Tools") }
            tap("Themes")
        }
        openPanel()
        for _ in 0 ..< 3 where !app.buttons["3 AM"].firstMatch.isHittable { place(215, 780).press(forDuration: 0.05, thenDragTo: place(215, 660)); wait(0.8) }
        shot("60-cards")
        for (name, short) in [("Nyx's Room", "room"), ("3 AM", "lofi"), ("Rainy Window", "rainy")] {
            tap(name); wait(1); shot("61-\(short)-panel")
            openPanel(); wait(1.5); shot("62-\(short)-keys") // the panel closed
            press("h"); press("i"); press("space"); wait(1.5); shot("63-\(short)-typed")
            openPanel()
            for i in 0 ..< 2 {
                let choice = app.buttons["choice\(i)"]
                guard choice.exists else { continue }
                let first = choice.label
                choice.tap(); wait(1); shot("64-\(short)-choice\(i)")
                XCTAssertNotEqual(app.buttons["choice\(i)"].label, first, "\(name): the choice didn't change")
            }
            place(100, 827).press(forDuration: 0.05, thenDragTo: place(150, 827)); wait(1)
            openPanel(); wait(1); shot("65-\(short)-changed")
            if short == "room" { wait(8); shot("66-asleep") }
            openPanel()
        }
        openPanel()
        app.swipeDown(); app.swipeUp(velocity: .fast); app.swipeUp(velocity: .fast); wait(1.5)
        let memory = app.staticTexts["memory"]
        note("verdict-memory", memory.exists ? memory.label : "hidden")
    }

    /// The test finger can only go straight, so these are words on one line. tools/swipe-test.sh tries the others.
    func testSwipe() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        func swipe(_ from: String, _ to: String, slow: Bool = false) {
            guard let a = key(from), let b = key(to) else { XCTFail("No \(from) or \(to)"); return }
            let middle = CGVector(dx: 0.5, dy: 0.5)
            a.coordinate(withNormalizedOffset: middle).press(forDuration: 0.05, thenDragTo: b.coordinate(withNormalizedOffset: middle),
                                                             withVelocity: XCUIGestureVelocity(slow ? 90 : 500), thenHoldForDuration: 0)
            wait(0.4)
        }
        func offers() -> String { (0 ..< 3).map { app.buttons["offer\($0)"] }.map { $0.exists ? $0.label : "-" }.joined(separator: " | ") }

        let done = expectation(description: "trail")
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.8) { self.shot("90-trail"); done.fulfill() }
        swipe("t", "p", slow: true); wait(for: [done], timeout: 8)
        shot("91-top"); note("typed-offers-top", offers())
        XCTAssertEqual(typed, "Top ")
        app.buttons["offer1"].tap(); wait(0.4); XCTAssertEqual(typed, "Tip ", "Another word from the strip takes its place")

        // Spaces come by themselves, a period goes before them, and delete takes the whole word.
        swipe("t", "o"); XCTAssertEqual(typed, "Tip to ")
        press("delete"); XCTAssertEqual(typed, "Tip ")
        swipe("t", "o"); press("123"); press("."); press("ABC"); XCTAssertEqual(typed, "Tip to.")

        // To the key next to it is still a slide, and tapping is as it was.
        press("space"); press("shift"); press("shift"); wait(0.3)
        let before = typed
        swipe("e", "r"); XCTAssertEqual(typed.lowercased(), (before + "r").lowercased())
        press("u"); press("n"); swipe("t", "o"); XCTAssertEqual(typed.lowercased(), (before + "run to ").lowercased())

        press("language"); swipe("ש", "ל"); shot("92-hebrew"); note("typed-offers-shel", offers())
        XCTAssertTrue(typed.hasSuffix(" של "), typed)
        note("typed-swipe", typed)
    }

    func testTools() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        tools()
    }

    /// Made-up copies, timers and commands, so this needs no Mac and no mailbox.
    func testMac() {
        app.launchArguments = ["-madeUpMac"]
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        tap("Mac"); wait(1); shot("90-mac-copies")
        press("Good night, see you at 8"); wait(0.5)
        XCTAssertTrue(typed.contains("Good night, see you at 8"), typed)
        tap("Mac"); tap("Timers"); shot("91-mac-timers")
        tap("10 min"); wait(0.5); shot("92-mac-timer-started")
        XCTAssertTrue(app.buttons["Stop Pasta"].exists)
        tap("Commands"); shot("93-mac-commands")
        tap("Mute or unmute"); wait(1.5); shot("94-mac-answer")
        XCTAssertTrue(app.staticTexts["Muted"].exists)
        tap("ABC"); press("q"); XCTAssertTrue(typed.hasSuffix("q"), typed)
        note("typed-mac", typed)
    }

    func testEmoji() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        emoji()
    }

    func testThemes() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        themes()
    }

    func testFullAccess() {
        guard addKeyboard() else { return }
        guard open("Keyboard Test") else { return }
        flip("Allow Full Access")
        for from in [settings, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let allow = from.alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap(); break }
        }
        wait(2); shot("04-access-on")

        app.launch()
        openKeyboard()
        wait(2); shot("05-access-on-keyboard")
        note("verdict-on", verdict)
        XCTAssertTrue(verdict.hasPrefix("YES"), verdict)
        ownSnippet()
    }

    /// Not a test of ours: Apple's own keyboard, filmed for its pop-up and timing. Our keyboard gets the same taps.
    func testApple() {
        app.launch(); wait(2)
        app.textFields["field"].tap(); wait(2)
        shot("50-apple-rest")
        measure("apple")
        guard addKeyboard() else { return }
        app.terminate(); app.launch(); wait(1) // The open field only knows the keyboards from before.
        openKeyboard()
        measure("ours")
    }

    /// By place, so that both keyboards get exactly the same fingers.
    private func measure(_ who: String) {
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
        // Q and P at the sides, T on the first row, G on the second, V on the third.
        for (name, x, y) in [("q", 24.7, 659.0), ("t", 193.8, 659), ("p", 405.5, 659), ("g", 215, 715), ("a", 45.8, 715), ("v", 215, 771), ("space", 215, 827), ("delete", 399, 771)] {
            let done = expectation(description: name)
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.9) { self.shot("5-\(who)-\(name)"); done.fulfill() }
            at(x, y).press(forDuration: name == "delete" ? 1.4 : 2)
            wait(for: [done], timeout: 6)
            wait(0.6)
        }
        // Quick taps, for the film: how long does a letter stay?
        wait(1)
        for x in [215.0, 257, 172] { at(x, 715).tap(); wait(0.8) }
    }

    /// One written in the app shows up in the keyboard.
    private func ownSnippet() {
        app.terminate(); app.launch(); wait(1)
        for _ in 0 ..< 4 where !app.buttons["Snippets"].isHittable { app.swipeUp(velocity: .slow); wait(1) }
        tap("Snippets"); tap("New snippet")
        let texts = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Text to put in'"))
        let field = texts.element(boundBy: texts.count - 1)
        field.tap(); wait(1); field.typeText("made in the app"); wait(1)
        shot("40-app-snippets")
        app.terminate(); app.launch(); openKeyboard()
        tap("Snippets"); wait(0.5); shot("41-own-snippet")
        XCTAssertTrue(app.descendants(matching: .any)["made in the app"].firstMatch.exists, "The new snippet isn't in the keyboard")
    }

    private var verdict: String {
        let line = app.staticTexts["verdict"]
        return line.exists ? line.label : "hidden"
    }

    private func type() {
        for key in ["h", "i", "space"] { press(key) }
        shot("06-english")
        press("language"); wait(0.7); shot("07-hebrew")
        for key in ["ש", "ל", "ו", "ם"] { press(key) }
        press("123"); wait(0.7); shot("08-numbers"); press("#+="); wait(0.7); shot("08-symbols"); press("123")
        note("typed", typed)
    }

    private var typed: String { app.textFields["field"].value as? String ?? "" }

    private func key(_ name: String) -> XCUIElement? {
        app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", name)).allElementsBoundByIndex.last(where: \.isHittable)
    }

    /// Everything that opens from the strip.
    private func tools() {
        tap("Nyxlight bar"); shot("20-bar-empty")
        for key in ["2", "4", "0", "+", "1", "8", "%"] { press(key) }
        shot("21-bar")
        XCTAssertEqual(app.buttons["answer"].label, "= 283.2")
        app.buttons["answer"].tap(); wait(0.5)
        XCTAssertTrue(typed.contains("283.2"), typed)

        tap("Snippets"); shot("25-snippets")
        press("On my way, 10 minutes"); wait(0.5)
        XCTAssertTrue(typed.contains("On my way, 10 minutes"), typed)
        // The next tap up there is for a tool, not for a word that came in its place.
        XCTAssertTrue(app.buttons["Themes"].isHittable, "Words cover the tools after a snippet")
        press("space"); XCTAssertTrue(typed.hasSuffix("On my way, 10 minutes "), typed)

        // The signs: money by language, a second page, and space goes back to the letters.
        press("123"); wait(0.5); shot("26-numbers"); XCTAssertNotNil(key("$"))
        press("#+="); wait(0.5); shot("27-symbols"); press("€"); press("space"); wait(0.3)
        XCTAssertTrue(typed.hasSuffix("€ "), typed)
        XCTAssertNotNil(key("q"), "Space should go back to the letters")
        note("typed-tools", typed)
    }

    /// By place, because the test goes through every emoji there is when it looks for one by name.
    private func emoji() {
        func touch(_ x: Double, _ y: Double) { place(x, y).tap(); wait(0.6) }
        // The panel is taller than the keys: the search field at 577, the rows from 623 on, the groups at 844.
        func close() { touch(28, 844) }
        tap("Emoji"); shot("22-emoji")
        touch(34, 623); touch(179, 844); shot("23-group"); touch(88, 677)
        shot("24-picked"); close()
        tap("Emoji"); shot("25-recent"); close()
        note("typed-emoji", typed)
        XCTAssertTrue(typed.hasPrefix("😂") && typed.count == 2, typed)

        // Search: tap the first result, then return takes it once more and goes back to the keys.
        func search(_ word: String, _ name: String) {
            tap("Emoji"); touch(215, 577)
            if name == "hebrew" || name == "tones" { press("language") } // there and back
            for letter in word { press(String(letter)) }
            shot("26-search-\(name)")
        }
        search("fir", "english"); touch(217, 617); press("return"); wait(0.5)
        XCTAssertTrue(typed.hasSuffix("🔥🔥"), typed)
        // More results than fit: they slide sideways. Compare the two pictures.
        search("heart", "many"); place(380, 617).press(forDuration: 0.05, thenDragTo: place(230, 617)); wait(0.8); shot("26-search-many-slid")
        press("return"); wait(0.5)
        search("לב", "hebrew"); press("return"); wait(0.5)
        XCTAssertTrue(typed.hasSuffix("❤️"), typed)
        search("קרר", "nothing"); place(33, 617).tap(); wait(0.6)

        // Skin tones: hold the waving hand, let go, tap the middle one. It stays that way.
        search("wav", "tones")
        place(217, 617).press(forDuration: 0.9); shot("27-tones"); touch(239, 662)
        press("return"); wait(0.5)
        tap("Emoji"); shot("28-toned"); touch(34, 623); close()
        note("typed-search", typed)
        XCTAssertTrue(typed.hasSuffix("👋🏽👋🏽"), typed)
    }

    private func place(_ x: Double, _ y: Double) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// Puts every theme on and types with it. The film shows how they move.
    private func themes() {
        func openPanel() {
            if app.buttons["Tools"].exists { app.buttons["Tools"].tap(); wait(0.3) } // after letters the words are there
            place(371, 617).tap(); wait(0.8)
        }
        func swipe(up: Bool) {
            place(215, up ? 780 : 660).press(forDuration: 0.05, thenDragTo: place(215, up ? 640 : 800))
            wait(0.8)
        }
        let top = 675.0, bottom = 759.0
        let steps: [(name: String, x: Double, y: Double, swipe: Bool?)] = [
            ("midnight", 215, top, nil), ("glass", 355, top, nil), ("stage", 75, bottom, nil), ("terminal", 215, bottom, nil), ("sea", 355, bottom, nil),
            ("neon", 75, bottom, true), ("petals", 215, bottom, nil), ("own", 355, bottom, nil), ("apple", 75, top, false)]
        for (i, step) in steps.enumerated() {
            openPanel()
            if i == 0 { shot("60-cards"); wait(2.5) } // the memory is noted after two seconds
            if let up = step.swipe { swipe(up: up) }
            if i == 5 { shot("61-more-cards") }
            place(step.x, step.y).tap(); wait(1)
            if step.name == "own" {
                shot("62-colors")
                place(100, 827).press(forDuration: 0.05, thenDragTo: place(290, 827)); wait(0.8); shot("63-other-color")
            }
            openPanel()
            wait(0.4); shot("7\(i)-\(step.name)")
            for x in [215.0, 257, 172, 299] { place(x, 715).tap() }
            // Held, so the picture shows the big letter too.
            let done = expectation(description: step.name)
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { self.shot("8\(i)-\(step.name)-held"); done.fulfill() }
            place(130, 715).press(forDuration: 1.2)
            wait(for: [done], timeout: 6)
        }
        note("typed-themes", typed)
        XCTAssertEqual(typed.count, steps.count * 5, "Every key counts, whatever moves behind it")
        app.swipeDown(); app.swipeUp(velocity: .fast); app.swipeUp(velocity: .fast); wait(1.5)
        let memory = app.staticTexts["memory"]
        note("verdict-memory", memory.exists ? memory.label : "hidden")
    }

    private func tap(_ button: String) {
        let found = app.buttons[button].firstMatch
        if found.waitForExistence(timeout: 3) { found.tap() } else { XCTFail("No button \(button)") }
        wait(0.6)
    }

    /// The small things that Apple's keyboard does by itself.
    private func habits() {
        press("אבג"); press("language")
        key("delete")?.press(forDuration: 5)
        wait(0.5); note("typed-erased", typed == "Tap here" ? "empty" : typed)
        XCTAssertEqual(typed, "Tap here", "Holding delete should empty the field")

        press("o"); press("k")
        if let space = key("space") { space.doubleTap() }
        wait(0.3); press("s"); press("o")
        note("typed-period", typed)
        XCTAssertEqual(typed, "Ok. So")

        if let shift = key("shift") { shift.doubleTap() }
        wait(0.3); shot("10-caps-lock"); press("a"); press("b")
        XCTAssertEqual(typed, "Ok. SoAB", "Double tap on shift should lock it")
        press("shift")

        if let space = key("space") {
            let from = space.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5))
            from.press(forDuration: 0.8, thenDragTo: from.withOffset(CGVector(dx: -40, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        wait(0.3); press("x")
        note("typed-cursor", typed)
        XCTAssertNotEqual(typed.last, "x", "Holding space should move the cursor")

        // Pictures while the finger is down show the big letter, also on the first row and at its end.
        for name in ["g", "y", "p"] {
            guard let letter = key(name) else { continue }
            let done = expectation(description: name)
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) { self.shot("11-popup-\(name)"); done.fulfill() }
            letter.press(forDuration: 2.5)
            wait(for: [done], timeout: 5)
        }
    }

    /// Opens a row in Settings, scrolling to it if it has to.
    private func open(_ name: String) -> Bool {
        for turn in 0 ..< 8 {
            let found = settings.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.last(where: \.isHittable)
            // The search bar lies over the lowest rows and takes their taps, so those come up a bit first.
            if let found, found.frame.maxY < settings.frame.height * 0.88 || turn > 5 { found.tap(); wait(2.5); return true }
            settings.swipeUp(velocity: .slow); wait(1.5)
        }
        note("no-\(name)", settings.debugDescription); shot("no-\(name)")
        XCTFail("No row \(name) in Settings")
        return false
    }

    private func flip(_ name: String) {
        let toggle = settings.switches[name].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 8), "No switch \(name)")
        guard toggle.exists else { note("no-\(name)", settings.debugDescription); return }
        if toggle.value as? String != "1" {
            // The middle of the row doesn't flip it, the switch at its end does.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        wait(1.5)
    }

    /// Taps the field and goes around with the globe until our strip is there.
    private func openKeyboard() {
        // Coming back from Settings, a tap can get lost.
        for _ in 0 ..< 4 {
            app.textFields["field"].tap()
            if app.buttons["Nyxlight bar"].waitForExistence(timeout: 3) || app.keyboards.firstMatch.exists { break }
        }
        wait(1)
        for i in 0 ..< 8 where !app.buttons["Nyxlight bar"].exists {
            shot("switching-\(i)")
            // With several languages, iOS first explains the globe key.
            let tip = app.buttons["Continue"]
            if tip.exists { tip.tap(); wait(1.5); if app.buttons["Nyxlight bar"].exists { break } }
            let globe = app.buttons["Next keyboard"]
            if globe.exists { globe.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.957)).tap() }
            wait(1.5)
        }
        XCTAssertTrue(app.buttons["Nyxlight bar"].exists, "Our keyboard didn't come up")
    }

    private func press(_ name: String) {
        let key = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", name)).allElementsBoundByIndex.last(where: \.isHittable)
        if let key { key.tap() } else { XCTFail("No key \(name)") }
        wait(0.25)
    }
}
