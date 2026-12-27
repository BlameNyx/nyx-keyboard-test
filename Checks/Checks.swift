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

    func testSharing() {
        app.launch()
        wait(2); shot("01-app")

        app.buttons["Open Settings"].tap()
        wait(4); shot("02-settings")
        let row = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Keyboards'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No Keyboards row in Settings")
        guard row.exists else { note("settings", settings.debugDescription); return }
        row.tap(); wait(2)
        flip("Keyboard Test"); shot("03-keyboard-on")

        app.activate(); wait(1)
        openKeyboard()
        shot("04-access-off"); note("tree", app.debugDescription)
        let verdict = app.staticTexts["verdict"]
        note("verdict-off", verdict.exists ? verdict.label : "hidden")

        settings.activate(); wait(1.5)
        flip("Allow Full Access")
        for from in [settings, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let allow = from.alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: 3) { allow.tap(); break }
        }
        wait(1); shot("05-access-on")

        app.activate(); wait(1)
        openKeyboard()
        wait(2); shot("06-access-on-keyboard")
        for key in ["h", "i", "space"] { press(key) }
        press("language"); wait(0.7); shot("07-hebrew")
        for key in ["ש", "ל", "ו", "ם"] { press(key) }
        press("123"); wait(0.7); shot("08-numbers")
        let strip = app.buttons["strip"]
        if strip.exists { strip.tap(); wait(0.7); shot("09-details") }
        note("typed", app.textFields["field"].value as? String ?? "")
        app.swipeUp(); wait(1); shot("10-end")
        note("verdict-on", verdict.exists ? verdict.label : "hidden")
        XCTAssertTrue(verdict.label.hasPrefix("YES"), verdict.label)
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
