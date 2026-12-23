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
        // Its rows change with every minute, and then the check of the contrast never ends.
        try audit(app, without: .contrast)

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
    private func audit(_ app: XCUIApplication, without skipped: XCUIAccessibilityAuditType = []) throws {
        let bottom = app.frame.maxY - 40
        // Told together at the end: a failure in the middle of an audit leaves the run hanging.
        var issues: [String] = []
        try app.performAccessibilityAudit(for: .all.subtracting([.dynamicType, .textClipped, skipped])) { issue in
            // A row cut by the edge of the panel has no background to compare with.
            let isCut = issue.auditType == .contrast && issue.element.map { $0.frame.maxY > bottom } == true
            if !isCut { issues.append("\(issue.compactDescription): \(issue.element?.label ?? "?")") }
            return true
        }
        XCTAssertEqual(issues, [])
    }

    private func launch(page: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["recordedAnswers": Self.recordedAnswers]
        // Nothing is left of the test before.
        app.launchArguments = ["-open pages", ""]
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
