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

    func testTools() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        tools()
    }

    func testEmoji() {
        guard addKeyboard() else { return }
        app.activate(); wait(1)
        openKeyboard()
        emoji()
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
        press("123"); wait(0.7); shot("08-numbers")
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

        for (i, theme) in ["Midnight Moon", "Clear Glass", "Stage", "Terminal", "Your own, tap for a new color", "Like Apple's"].enumerated() {
            tap("Themes"); press(theme)
            if i == 0 { shot("26-themes") }
            tap("Themes"); shot("3\(i)-theme")
        }
        note("typed-tools", typed)
    }

    /// By place, because the test goes through every emoji there is when it looks for one by name.
    private func emoji() {
        func touch(_ x: Double, _ y: Double) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
            wait(0.6)
        }
        tap("Emoji"); shot("22-emoji")
        touch(397, 660); touch(180, 827); shot("23-group"); touch(84, 703)
        shot("24-picked")
        tap("Emoji"); tap("Emoji"); shot("25-recent"); tap("Emoji")
        note("typed-emoji", typed)
        XCTAssertTrue(typed.hasPrefix("😂") && typed.count == 2, typed)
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

        if let letter = key("g") {
            // A picture while the finger is down shows the big letter.
            let done = expectation(description: "held")
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.2) { self.shot("11-popup"); done.fulfill() }
            letter.press(forDuration: 2.5)
            wait(for: [done], timeout: 5)
        }
    }

    /// Opens a row in Settings, scrolling to it if it has to.
    private func open(_ name: String) -> Bool {
        for _ in 0 ..< 8 {
            let found = settings.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.last(where: \.isHittable)
            if let found { found.tap(); wait(2.5); return true }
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
        for i in 0 ..< 4 where !app.buttons["Nyxlight bar"].exists {
            shot("switching-\(i)")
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
