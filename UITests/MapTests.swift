import XCTest

/// The map when something is missing: the stops and the position.
@MainActor
final class MapTests: XCTestCase {
    func testMissingStopsAndPositionAreExplained() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        // No recorded answer: every request fails.
        app.launchEnvironment = ["recordedAnswers": "{}"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Mancano delle fermate"].waitForExistence(timeout: 10))

        tapPositionButton(of: app)
        // Its texts are in the language of the device: the last button refuses.
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        let answers = question.buttons
        answers.element(boundBy: answers.count - 1).tap()

        tapPositionButton(of: app)
        let explanation = app.alerts["Posizione non consentita"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        explanation.buttons["Annulla"].tap()
        // The panel, which an alert from outside of it would take away.
        XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Vicino a te"].isHittable)
    }

    /// Just after a launch the simulator can tell places of a window three times smaller, where no tap finds its button.
    private func tapPositionButton(of app: XCUIApplication) {
        let button = app.buttons["La mia posizione"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 10))
        button.tap()
    }
}
