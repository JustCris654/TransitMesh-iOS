import XCTest

/// From two ends to a journey and back, and a server that stops, with the audit of each page. The answers are recorded.
@MainActor
final class JourneyTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testJourneysOptionsAndBack() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-journeyOptions", ""])
        let journeys = journeys(in: app)
        XCTAssertTrue(journeys.firstMatch.waitForExistence(timeout: 10))
        try audit(app)

        // The answer is always the same one: nothing comes before it, and the list stays at its top.
        app.buttons["Viaggi prima"].tap()
        XCTAssertTrue(app.staticTexts["Nessun altro viaggio nelle 12 ore prima"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Partenza"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCUIDevice.shared.orientation = .portrait

        app.buttons["Opzioni"].tap()
        let buses = app.switches["Bus"]
        XCTAssertTrue(buses.waitForExistence(timeout: 5))
        try audit(app)
        buses.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.buttons["Fine"].tap()
        XCTAssertTrue(app.buttons["Opzioni: senza bus"].waitForExistence(timeout: 5))
        XCTAssertTrue(journeys.firstMatch.waitForExistence(timeout: 5))

        // Nothing comes after it either.
        let later = app.buttons["Viaggi dopo"]
        for _ in 0..<5 where !later.isHittable { app.swipeUp() }
        later.tap()
        XCTAssertTrue(app.staticTexts["Nessun altro viaggio nelle 12 ore dopo"].waitForExistence(timeout: 5))

        let journey = journeys.element(boundBy: journeys.count - 1)
        let (name, place) = (journey.label, journey.frame)
        journey.tap()
        XCTAssertTrue(app.navigationBars["Viaggio"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons[name].frame, place)
    }

    func testAFailureIsNotAnEmptyList() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-journeyOptions", "", "-answersOnce"])
        let journeys = journeys(in: app)
        XCTAssertTrue(journeys.firstMatch.waitForExistence(timeout: 10))
        let first = journeys.firstMatch.label

        app.buttons["Viaggi prima"].tap()
        let failure = app.staticTexts["Il server non risponde"]
        XCTAssertTrue(failure.waitForExistence(timeout: 5))
        XCTAssertEqual(journeys.firstMatch.label, first)

        // Who takes a choice back asks the first question again: its answer has gone with the choice.
        for options in ["Opzioni: senza bus", "Opzioni"] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Opzioni'")).firstMatch.tap()
            app.switches["Bus"].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            app.buttons["Fine"].tap()
            XCTAssertTrue(app.buttons[options].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Riprova"].waitForExistence(timeout: 5))
        }

        // Another time is another question: the old journeys do not answer it.
        app.buttons["Parti ora"].tap()
        app.buttons["Arriva entro…"].tap()
        XCTAssertTrue(app.buttons["Fine"].waitForExistence(timeout: 5))
        app.buttons["Fine"].tap()
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Arriva '")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Riprova"].waitForExistence(timeout: 5))
        XCTAssertTrue(failure.exists)
        XCTAssertEqual(journeys.count, 0)
        try audit(app)
    }

    private func journeys(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Parti ' AND label CONTAINS ' arrivi '"))
    }

    /// The ends of `journeys.grpc`.
    private static let mestreToLido = """
        {"journeys": {"_0": {"time": {"now": {}}, \
        "origin": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.4822, "longitude": 12.2318}}}}}, \
        "destination": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.417, "longitude": 12.369}}}}}}}}
        """
}
