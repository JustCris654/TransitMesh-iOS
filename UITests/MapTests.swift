import CoreLocation
import XCTest

/// The map when something is missing: the stops, the position, or an exact one.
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

    func testTheMapStaysWithARoughPosition() throws {
        continueAfterFailure = false
        // The accuracy of the metro.
        let app = launchAndFollow(accuracy: 1500)
        let map = app.otherElements["Mappa, 1 fermata visibile"]
        for _ in 0..<3 {
            XCTAssertTrue(following(in: app).waitForExistence(timeout: 5))
            XCTAssertTrue(map.waitForExistence(timeout: 5))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)))
            XCTAssertTrue(following(in: app).waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.otherElements["Mappa, 0 fermate visibili"].waitForExistence(timeout: 1))
            XCTAssertTrue(map.exists)
            tapPositionButton(of: app)
        }
    }

    func testTheMapFollowsWhenThePhoneTurns() throws {
        continueAfterFailure = false
        let app = launchAndFollow(accuracy: 10)
        XCTAssertTrue(following(in: app).waitForExistence(timeout: 5))
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeRight, .portrait] {
            // Not while the map is still on its way.
            sleep(2)
            XCUIDevice.shared.orientation = orientation
            XCTAssertFalse(following(in: app).waitForNonExistence(timeout: 2))
        }
    }

    /// At the one recorded place, with the map that follows.
    private func launchAndFollow(accuracy: Double) -> XCUIApplication {
        XCUIDevice.shared.location = XCUILocation(
            location: CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: 45.4384, longitude: 12.3190), altitude: 0,
                horizontalAccuracy: accuracy, verticalAccuracy: 10, timestamp: .now))
        let app = launch()
        tapPositionButton(of: app)
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons.element(boundBy: 1).tap()
        return app
    }

    private func following(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "value == 'La mappa ti segue'")).firstMatch
    }

    /// Just after a launch the simulator can tell places of a window three times smaller, where no tap finds its button.
    private func tapPositionButton(of app: XCUIApplication) {
        let button = app.buttons["La mia posizione"]
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 10))
        button.tap()
    }
}
