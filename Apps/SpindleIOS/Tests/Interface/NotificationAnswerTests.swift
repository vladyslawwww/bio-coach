import XCTest

/// Answers a real notification the way a person does. Unit tests cannot build the response iOS sends.
@MainActor
final class NotificationAnswerTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
    }

    /// `scripts/test-interface.sh` runs this one first, by itself.
    func testPermissionCanBeGiven() {
        leaveOnceReady("--spindle-reminder-permission")
    }

    func testTapOpensTheScreenOfTheReminder() {
        reminder().tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(app.navigationBars["Training"].waitForExistence(timeout: 20))
    }

    func testTapStartsAClosedApp() {
        leaveOnceReady("--spindle-reminder")
        app.terminate()
        element("Sample reminder", timeout: 75).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        // iOS starts it without the scenario. On a new simulator the setup comes first and keeps the link.
        let close = app.buttons["Close"]
        if close.waitForExistence(timeout: 10) {
            close.tap()
        }
        XCTAssertTrue(app.navigationBars["Training"].waitForExistence(timeout: 20))
        assertKeepsRunning()
    }

    func testAskingAgainLaterComesBackInAnHour() {
        press("In 1 hour")
        assertKeepsRunning()
        assertOutcome("later 3600, done 0")
    }

    func testFinishingTheStepSavesIt() {
        press("Sample done")
        assertKeepsRunning()
        assertOutcome("later 0, done 1")
    }

    private func assertOutcome(_ expected: String) {
        let sent = send("--spindle-reminder-outcome", title: "Outcome:")
        XCTAssertTrue(sent.label.contains(expected), sent.label)
    }

    private func press(_ button: String) {
        reminder().press(forDuration: 1.5)
        let action = springboard.buttons[button]
        XCTAssertTrue(action.waitForExistence(timeout: 10), "\(button) is missing")
        action.tap()
    }

    private func reminder() -> XCUIElement {
        send("--spindle-reminder", title: "Sample reminder")
    }

    /// Leaves the app, because iOS shows its banner only while another screen is open.
    private func send(_ argument: String, title: String) -> XCUIElement {
        leaveOnceReady(argument)
        let sent = element(title, timeout: 75)
        XCTAssertTrue(sent.exists, "The reminder never came")
        return sent
    }

    private func leaveOnceReady(_ argument: String) {
        app.launchArguments = ["--spindle-scenario", "todayPopulated", argument]
        app.launch()
        // A slow simulator asks for permission late, and leaving before that would lose the reminder.
        let ready = app.staticTexts["Reminder ready"]
        let allow = springboard.buttons["Allow"]
        for _ in 0 ..< 30 {
            if ready.waitForExistence(timeout: 3) {
                break
            }
            if allow.exists {
                allow.tap()
            }
        }
        XCTAssertTrue(ready.exists, "The app never got its permission or never sent the reminder")
        XCUIDevice.shared.press(.home)
    }

    /// The reminder as a banner, or in Notification Center once a slow runner has missed the banner.
    private func element(_ title: String, timeout: TimeInterval) -> XCUIElement {
        let sent = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if !sent.waitForExistence(timeout: timeout) {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0))
                .press(
                    forDuration: 0.1,
                    thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9))
                )
            _ = sent.waitForExistence(timeout: 10)
        }
        return sent
    }

    private func assertKeepsRunning() {
        let stopped = expectation(
            for: NSPredicate { app, _ in
                MainActor.assumeIsolated { (app as? XCUIApplication)?.state == .notRunning }
            },
            evaluatedWith: app
        )
        stopped.isInverted = true
        wait(for: [stopped], timeout: 8)
    }
}
