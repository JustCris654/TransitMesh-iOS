import XCTest

/// From a stop to a trip and back, and the settings, with the audit of each page. The answers are recorded.
@MainActor
final class StopAndTripTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testStopTripAndBack() throws {
        let app = launch(page: Self.piazzaleRoma)
        XCTAssertTrue(app.staticTexts["Piazzale Roma, Venezia"].waitForExistence(timeout: 10))
        let departure = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '")).firstMatch
        XCTAssertTrue(departure.waitForExistence(timeout: 5))
        try audit(app)

        departure.tap()
        // Whatever the departure, the answer is the one recorded trip: its stops may not include this one.
        let call = app.buttons.matching(NSPredicate(format: "label CONTAINS ', alle ' AND NOT label CONTAINS ' per '")).firstMatch
        XCTAssertTrue(call.waitForExistence(timeout: 5))
        try audit(app)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(departure.waitForExistence(timeout: 5))
    }

    func testLinesFilterWithoutLosingTheOthers() {
        let app = launch(page: Self.piazzaleRoma)
        let departures = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '"))
        XCTAssertTrue(departures.firstMatch.waitForExistence(timeout: 10))
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Solo '")).firstMatch
        let line = chip.label.dropFirst(5)

        chip.tap()
        XCTAssertTrue(chip.isSelected)
        XCTAssertEqual(departures.matching(NSPredicate(format: "NOT label BEGINSWITH %@", String(line))).count, 0)
        chip.tap()
        XCTAssertFalse(chip.isSelected)
    }

    func testSettings() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["Impostazioni"].waitForExistence(timeout: 10))
        try audit(app)
        app.buttons["Impostazioni"].tap()
        let sources = app.buttons["Fonti dei dati"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5))
        try audit(app)
        sources.tap()
        XCTAssertTrue(app.staticTexts["Fonti dei dati"].waitForExistence(timeout: 5))
    }

    // MARK: Helpers

    /// Without the two checks of large text: they report texts that do grow, as screenshots at the largest size show.
    private func audit(_ app: XCUIApplication) throws {
        let bottom = app.frame.maxY - 40
        try app.performAccessibilityAudit(for: .all.subtracting([.dynamicType, .textClipped])) { issue in
            // A row cut by the edge of the panel has no background to compare with.
            issue.auditType == .contrast && issue.element.map { $0.frame.maxY > bottom } == true
        }
    }

    private func launch(page: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        // The simulator reads the files of the Mac.
        app.launchArguments = ["-recordedAnswers", repository.appending(path: "Core/Tests/BackendTests/Recorded").path()]
        // Nothing is left of the test before.
        app.launchArguments += ["-open pages", ""]
        if let page { app.launchArguments += ["-openPage", page] }
        app.launch()
        return app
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
