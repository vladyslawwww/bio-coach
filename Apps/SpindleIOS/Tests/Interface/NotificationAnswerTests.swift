import XCTest

/// Answers a real notification the way a person does. Unit tests cannot build the response iOS sends.
@MainActor
final class NotificationAnswerTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTapOpensTheScreenOfTheReminder() {
        reminder().tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        XCTAssertTrue(app.navigationBars["Training"].waitForExistence(timeout: 20))
    }

    func testTapStartsAClosedApp() {
        _ = reminder()
        app.terminate()
        // Closing the app can take longer than the banner stays.
        element(timeout: 1).tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        assertKeepsRunning()
    }

    func testAskingAgainLaterKeepsTheAppRunning() {
        press("In 1 hour")
        assertKeepsRunning()
    }

    func testFinishingTheStepKeepsTheAppRunning() {
        press("Sample done")
        assertKeepsRunning()
    }

    private func press(_ button: String) {
        reminder().press(forDuration: 1.5)
        let action = springboard.buttons[button]
        XCTAssertTrue(action.waitForExistence(timeout: 10), "\(button) is missing")
        action.tap()
    }

    /// Leaves the app, because iOS shows its banner only while another screen is open.
    private func reminder() -> XCUIElement {
        app.launchArguments = ["--spindle-scenario", "todayPopulated", "--spindle-reminder"]
        app.launch()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }
        XCUIDevice.shared.press(.home)
        let sent = element(timeout: 30)
        XCTAssertTrue(sent.exists, "The reminder never came")
        return sent
    }

    /// The reminder as a banner, or in Notification Center once a slow runner has missed the banner.
    private func element(timeout: TimeInterval) -> XCUIElement {
        let sent = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Sample reminder")).firstMatch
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
