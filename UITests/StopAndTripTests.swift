import XCTest

/// From a stop to a trip and back, a stop that is gone, a server that stops, and the settings, with the audit of each
/// page. The answers are recorded.
@MainActor
final class StopAndTripTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testStopTripAndBack() throws {
        let app = launch(page: Self.piazzaleRoma)
        XCTAssertTrue(app.navigationBars["Piazzale Roma"].waitForExistence(timeout: 10))
        let departure = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '")).firstMatch
        XCTAssertTrue(departure.waitForExistence(timeout: 5))
        try audit(app, without: .overMap)

        departure.tap()
        // Whatever the departure, the answer is the one recorded trip: its stops may not include this one.
        // By night: "a mezzanotte e 27", "all'una".
        let clock = ".*, (alle |all'una|a mezzanotte).*"
        let call = app.buttons.matching(NSPredicate(format: "label MATCHES %@ AND NOT label CONTAINS ' per '", clock)).firstMatch
        XCTAssertTrue(call.waitForExistence(timeout: 5))
        // Its rows change with every minute, and then the check of the contrast never ends.
        try audit(app, without: .contrast)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(departure.waitForExistence(timeout: 5))
    }

    func testLinesFilterWithoutLosingTheOthers() throws {
        let app = launch(page: Self.piazzaleRoma)
        let departures = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '"))
        XCTAssertTrue(departures.firstMatch.waitForExistence(timeout: 10))

        app.buttons["Ordine e linee"].tap()
        let line = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Battello '")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        let name = line.label
        line.tap()
        // The menu stays open for another line.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        let back = app.buttons["Mostra tutte"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        let others = departures.matching(NSPredicate(format: "NOT label BEGINSWITH %@", name))
        XCTAssertGreaterThan(departures.count, 0)
        XCTAssertEqual(others.count, 0)
        try audit(app, without: .overMap)

        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5))
        // Not how many: only the rows on the screen are here, and with a new minute one leaves and another comes into sight.
        XCTAssertTrue(others.firstMatch.waitForExistence(timeout: 5))
    }

    func testDeparturesStayWhenTheServerStops() throws {
        let app = launch(page: Self.piazzaleRoma, arguments: ["-answersOnce", "-departures.order.large", "line"])
        let departures = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '"))
        XCTAssertTrue(departures.firstMatch.waitForExistence(timeout: 10))

        // By time all the runs are needed: a new question, without an answer.
        app.buttons["Ordine e linee"].tap()
        app.buttons["Per orario"].tap()
        XCTAssertTrue(app.staticTexts["Impossibile aggiornare"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(departures.count, 0)
        try audit(app, without: .overMap)

        // Far from the first rows the bar still says how old they are, and the list where runs are missing.
        let gap = app.staticTexts["Da qui mancano delle partenze"]
        // A fast swipe goes past it: the panel shows less than it moves.
        for _ in 0..<20 where !gap.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(gap.exists)
        XCTAssertTrue(
            app.navigationBars["Piazzale Roma"].staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aggiornato '"))
                .firstMatch.exists)
    }

    func testAStopThatIsGoneIsNotOneWithoutDepartures() throws {
        let app = launch(page: Self.piazzaleRoma, arguments: ["-noStops"])
        XCTAssertTrue(app.staticTexts["Questa fermata non è più negli orari"].waitForExistence(timeout: 10))
        try audit(app, without: .overMap)
        app.buttons["Cerca un luogo"].tap()
        XCTAssertTrue(app.buttons["Scegli sulla mappa"].waitForExistence(timeout: 5))
    }

    func testSettings() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["Impostazioni"].waitForExistence(timeout: 10))
        try audit(app, without: .overMap)
        app.buttons["Impostazioni"].tap()
        let sources = app.buttons["Fonti dei dati"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5))
        try audit(app)
        sources.tap()
        XCTAssertTrue(app.staticTexts["Fonti dei dati"].waitForExistence(timeout: 5))
    }

    /// The stops of `board.grpc`.
    private static let piazzaleRoma = """
        {"place": {"_0": {\
        "name": "Piazzale Roma", "locality": "Venezia", "coordinate": {"latitude": 45.4382, "longitude": 12.3186}, \
        "modes": ["ferry", "bus"], "lineCount": 20, \
        "stops": [{"id": {"feed": "actv-nav", "stop": "5031"}, "name": "Piazzale Roma", \
        "coordinate": {"latitude": 45.4382, "longitude": 12.3186}}]}}}
        """
}
