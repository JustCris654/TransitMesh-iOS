import XCTest

/// From a stop to a trip and back, a server that stops, and the settings, with the audit of each page. The answers are
/// recorded.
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
        try audit(app, without: .contrast)

        departure.tap()
        // Whatever the departure, the answer is the one recorded trip: its stops may not include this one.
        let call = app.buttons.matching(NSPredicate(format: "label CONTAINS ', alle ' AND NOT label CONTAINS ' per '")).firstMatch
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
        let all = departures.count

        app.buttons["Ordine e linee"].tap()
        let line = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Battello '")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        let name = line.label
        line.tap()
        // The menu stays open for another line.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        let back = app.buttons["Mostra tutte"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(departures.matching(NSPredicate(format: "NOT label BEGINSWITH %@", name)).count, 0)
        try audit(app, without: .contrast)

        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5))
        XCTAssertEqual(departures.count, all)
    }

    func testDeparturesStayWhenTheServerStops() throws {
        let app = launch(page: Self.piazzaleRoma, order: "line", arguments: ["-answersOnce"])
        let departures = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '"))
        XCTAssertTrue(departures.firstMatch.waitForExistence(timeout: 10))

        // By time all the runs are needed: a new question, without an answer.
        app.buttons["Ordine e linee"].tap()
        app.buttons["Per orario"].tap()
        XCTAssertTrue(app.staticTexts["Impossibile aggiornare"].waitForExistence(timeout: 10))
        XCTAssertGreaterThan(departures.count, 0)
        try audit(app, without: .contrast)

        // Far from the first rows the bar still says how old they are, and the list where runs are missing.
        let gap = app.staticTexts["Da qui mancano delle partenze"]
        for _ in 0..<10 where !gap.exists { app.swipeUp() }
        XCTAssertTrue(gap.exists)
        XCTAssertTrue(
            app.navigationBars["Piazzale Roma"].staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aggiornato '"))
                .firstMatch.exists)
    }

    func testSettings() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["Impostazioni"].waitForExistence(timeout: 10))
        try audit(app, without: .contrast)
        app.buttons["Impostazioni"].tap()
        let sources = app.buttons["Fonti dei dati"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5))
        try audit(app)
        sources.tap()
        XCTAssertTrue(app.staticTexts["Fonti dei dati"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    /// Without the two checks of large text: they report texts that do grow, as screenshots at the largest size show.
    ///
    /// The contrast is checked only on a full page. On the glass the audit fails black text on a nearly white row,
    /// because it takes the map for the background: `docs/design.md` has the contrasts measured on screenshots.
    private func audit(_ app: XCUIApplication, without skipped: XCUIAccessibilityAuditType = []) throws {
        // Told together at the end: a failure in the middle of an audit leaves the run hanging.
        var issues: [String] = []
        try app.performAccessibilityAudit(for: .all.subtracting([.dynamicType, .textClipped, skipped])) { issue in
            let label = issue.element?.label ?? "?"
            // The link that Apple puts on its map, and the secondary grey of the system, which has 4:1 on white.
            let isOfSystem = label == "Avvisi legali" || issue.compactDescription == "Contrast nearly passed"
            if !isOfSystem { issues.append("\(issue.compactDescription): \(label)") }
            return true
        }
        XCTAssertEqual(issues, [])
    }

    private func launch(page: String? = nil, order: String = "time", arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["recordedAnswers": Self.recordedAnswers]
        // Nothing is left of the test before.
        app.launchArguments = ["-open pages", "", "-departures.order.large", order] + arguments
        if let page { app.launchArguments += ["-openPage", page] }
        app.launch()
        return app
    }

    private static let recordedAnswers: String = {
        let files = Bundle(for: StopAndTripTests.self).urls(forResourcesWithExtension: "grpc", subdirectory: nil) ?? []
        let answers = files.map { ($0.deletingPathExtension().lastPathComponent, (try? Data(contentsOf: $0)) ?? Data()) }
        let json = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: answers))
        return String(decoding: json ?? Data(), as: UTF8.self)
    }()

    /// The stops of `board.grpc`.
    private static let piazzaleRoma = """
        {"place": {"_0": {\
        "name": "Piazzale Roma", "locality": "Venezia", "coordinate": {"latitude": 45.4382, "longitude": 12.3186}, \
        "modes": ["ferry", "bus"], "lineCount": 20, \
        "stops": [{"id": {"feed": "actv-nav", "stop": "5031"}, "name": "Piazzale Roma", \
        "coordinate": {"latitude": 45.4382, "longitude": 12.3186}}]}}}
        """
}
