import CoreLocation
import XCTest

/// A guidance from "Avvia" to "Termina", with the taps of a traveller. The answers are recorded.
@MainActor
final class GuidanceTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// A train and a boat, some minutes before the traveller has to leave for the train.
    func testAJourneyIsGuidedUntilTheTravellerEndsIt() throws {
        // Some hundred metres from the station: at the station the guide sees by itself that they wait.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.4850, longitude: 12.2318))
        let app = launch(page: JourneyTests.mestreToLido, arguments: ["-now", "2026-12-23T19:51:00+01:00"])
        let journey = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Parti ' AND label CONTAINS ' arrivi '"))
        XCTAssertTrue(journey.firstMatch.waitForExistence(timeout: 10))
        journey.firstMatch.tap()

        let start = app.buttons["Avvia la guida"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let reason = app.alerts["La guida segue la tua posizione"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        reason.buttons["Continua"].tap()
        // Its texts are in the language of the device: once, while the app is used, never.
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(instruction("Parti ", in: app).waitForExistence(timeout: 5))

        app.buttons["Sono alla fermata"].tap()
        let waiting = instruction("Stazione ", in: app)
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        app.buttons["Sono a bordo"].tap()
        XCTAssertTrue(instruction("A bordo del treno ", in: app).waitForExistence(timeout: 5))
        // It was a mistake.
        app.buttons["Annulla"].tap()
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Annulla"].exists)
        try audit(app, without: .overMap)

        // Behind it is the journey, and from there the way back.
        app.navigationBars.buttons.firstMatch.tap()
        let back = app.buttons["Torna alla guida"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(waiting.waitForExistence(timeout: 5))

        app.buttons["Termina"].tap()
        let end = app.buttons["Termina la guida"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }

    /// The whole instruction is one element.
    private func instruction(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '. '", start))
            .firstMatch
    }
}
