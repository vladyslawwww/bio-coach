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
        let reminder = reminder()
        app.terminate()
        reminder.tap()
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
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Sample reminder")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "The reminder never came")
        return banner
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
