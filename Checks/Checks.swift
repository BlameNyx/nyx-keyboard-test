import XCTest

/// Turns the keyboard on like a person would, types with it, and runs the sharing test with Full Access off and on.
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

    func test1Typing() {
        app.launch()
        wait(2); shot("01-app")
        settings.launch()
        for row in ["General", "Keyboard", "Keyboards", "Add New Keyboard", "Keyboard Test"] { guard open(row) else { return } }
        shot("03-keyboards")
        app.activate(); wait(1)
        openKeyboard()
        shot("02-access-off"); note("tree", app.debugDescription)
        type()
        note("verdict-off", verdict)
    }

    func test2FullAccess() {
        settings.terminate(); settings.launch()
        for row in ["General", "Keyboard", "Keyboards"] { guard open(row) else { return } }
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
        let strip = app.buttons["strip"]
        if strip.exists { strip.tap(); wait(0.7); shot("09-details"); strip.tap() }
        note("typed", app.textFields["field"].value as? String ?? "")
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
        app.textFields["field"].tap(); wait(2)
        for i in 0 ..< 4 where !app.buttons["strip"].exists {
            shot("switching-\(i)")
            let globe = app.buttons["Next keyboard"]
            if globe.exists { globe.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.957)).tap() }
            wait(1.5)
        }
        XCTAssertTrue(app.buttons["strip"].exists, "Our keyboard didn't come up")
    }

    private func press(_ name: String) {
        let key = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", name)).allElementsBoundByIndex.last(where: \.isHittable)
        if let key { key.tap() } else { XCTFail("No key \(name)") }
        wait(0.25)
    }
}
