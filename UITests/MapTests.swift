import XCTest

/// The map when something is missing: the stops and the position.
@MainActor
final class MapTests: XCTestCase {
    func testMissingStopsAndPositionAreExplained() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        // No recorded answer: every request fails. No saved area: the map shows the whole of Italy.
        app.launchEnvironment = ["recordedAnswers": "{}"]
        app.launchArguments = ["-open pages", "", "-mapArea", ""]
        app.launch()
        XCTAssertTrue(app.staticTexts["Mancano delle fermate"].waitForExistence(timeout: 10))

        app.buttons["La mia posizione"].tap()
        // Its texts are in the language of the device: the last button refuses.
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        let answers = question.buttons
        answers.element(boundBy: answers.count - 1).tap()

        app.buttons["La mia posizione"].tap()
        let explanation = app.alerts["Posizione non consentita"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        explanation.buttons["Annulla"].tap()
        // The panel, which an alert from outside of it would take away.
        XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Vicino a te"].isHittable)
    }
}
