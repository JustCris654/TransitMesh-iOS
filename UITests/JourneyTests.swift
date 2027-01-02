import XCTest

/// From two ends to a journey and back, and a server that stops, with the audit of each page. The answers are recorded.
@MainActor
final class JourneyTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// The two-way test feed has a bus home a second too early, then one after 150, 160 and 180 minutes.
    func testAStayBetweenTwoJourneys() throws {
        let app = launch(
            page: Self.homeToGym,
            arguments: [
                "-now", "2027-01-03T17:00:00+01:00", "-PlanRoundTrip", "round-trip", "-RefreshItinerary", "refresh-round-trip",
            ])
        let add = app.buttons["Aggiungi ritorno"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.pickerWheels.firstMatch.waitForExistence(timeout: 5))
        app.buttons["Fine"].tap()
        let pairs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Andata.' AND label CONTAINS 'Ritorno.'"))
        XCTAssertTrue(pairs.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(pairs.firstMatch.label.contains("2 ore e 30 minuti"))
        try audit(app)
        pairs.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Andata e ritorno"].waitForExistence(timeout: 5))
        let alternatives = app.buttons["Altri ritorni"]
        // The floating guidance button can cover the centre of a row whose edges are hittable.
        for _ in 0..<5 where !alternatives.isHittable || alternatives.frame.maxY > app.frame.maxY - 100 {
            app.swipeUp(velocity: .slow)
        }
        alternatives.tap()
        let later = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Ritorno.' AND label CONTAINS '2 ore e 40 minuti'")
        ).firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        later.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(pairs.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(pairs.firstMatch.label.contains("2 ore e 40 minuti"))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ritorno dopo almeno'")).firstMatch.tap()
        app.buttons["Solo andata"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Viaggi prima"].waitForExistence(timeout: 5))
        XCTAssertFalse(pairs.firstMatch.exists)
    }

    static let homeToGym = """
        {"journeys": {"_0": {"time": {"now": {}}, \
        "origin": {"chosen": {"_0": {"address": {"_0": {"kind": "place", "name": "Casa", "isStreetOnly": false, \
        "coordinate": {"latitude": 45.49, "longitude": 12.24}}}}}}, \
        "destination": {"chosen": {"_0": {"address": {"_0": {"kind": "place", "name": "Palestra", "isStreetOnly": false, \
        "coordinate": {"latitude": 45.49, "longitude": 12.5528}}}}}}}}}
        """

    func testAnUnavailableServerIsNotAMissingReturn() throws {
        let app = launch(
            page: Self.homeToGym,
            arguments: [
                "-PlanRoundTrip", "no-return", "-answersOnce", "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityL",
            ])
        let add = app.buttons["Aggiungi ritorno"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let minutes = app.pickerWheels.element(boundBy: 1)
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.adjust(toPickerWheelValue: "35")
        app.buttons["Fine"].tap()
        let missing = app.staticTexts["Nessun ritorno compatibile"]
        XCTAssertTrue(missing.waitForExistence(timeout: 5))
        let change = app.buttons["Modifica durata"]
        for _ in 0..<4 where !change.isHittable { app.swipeUp(velocity: .slow) }
        change.tap()
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        XCTAssertTrue((minutes.value as? String)?.contains("35") == true)
        minutes.adjust(toPickerWheelValue: "30")
        app.buttons["Fine"].tap()
        XCTAssertTrue(app.staticTexts["Il server non risponde"].waitForExistence(timeout: 5))
        XCTAssertFalse(missing.exists)
    }

    func testJourneysOptionsAndBack() throws {
        let app = launch(page: Self.mestreToLido)
        let journeys = journeys(in: app)
        XCTAssertTrue(journeys.firstMatch.waitForExistence(timeout: 10))
        try audit(app)

        // Both ends are in one row, and only the one that is tapped opens.
        app.buttons["Partenza"].tap()
        XCTAssertTrue(app.navigationBars["Partenza"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))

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
        XCTAssertEqual(button(name, in: app).frame, place)
    }

    func testAFailureIsNotAnEmptyList() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-answersOnce"])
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

    /// The first journey of the list is a train and a boat.
    func testAnotherDepartureInAnOpenJourney() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-GetTrip", "trip-other"])
        let journey = journeys(in: app).firstMatch
        XCTAssertTrue(journey.waitForExistence(timeout: 10))
        let old = journey.label
        journey.tap()
        let boat = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Battello ' AND label CONTAINS ' parte da '"))
        XCTAssertTrue(boat.firstMatch.waitForExistence(timeout: 5))
        try audit(app)

        // On the map and back: the list is where it was.
        let place = boat.firstMatch.frame
        boat.firstMatch.tap()
        let back = app.buttons["Tutto il viaggio"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5))
        XCTAssertEqual(boat.firstMatch.frame, place)

        // The other boat has fewer stops: the rows of the last ones go away while they are on the screen.
        let departure = boat.firstMatch.label
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '7 fermate'")).firstMatch.tap()
        let others = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Altre partenze dello stesso operatore, '"))
        others.element(boundBy: others.count - 1).tap()
        let other = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Battello ' AND label CONTAINS ' dopo'"))
        for _ in 0..<3 where !other.firstMatch.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(other.firstMatch.waitForExistence(timeout: 5))
        other.firstMatch.tap()
        XCTAssertTrue(other.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(boat.firstMatch.label, departure)

        // The list behind it has the same journey.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))
        XCTAssertFalse(button(old, in: app).exists)
    }

    func testACanceledRideSaysWhatToDo() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-cancelsRide"])
        let journey = journeys(in: app).firstMatch
        XCTAssertTrue(journey.waitForExistence(timeout: 10))
        journey.tap()
        let warning = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Il viaggio si interrompe a '")).firstMatch
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        try audit(app)

        // The traveller is still at home: the same search again, whose list is the page before.
        app.buttons["Cerca altri viaggi"].tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))
        XCTAssertTrue(journey.waitForExistence(timeout: 5))
    }

    /// The line gets its grey while the rows open: colours that change are asked for outside the main thread.
    func testStopsOfARideUnderWay() throws {
        let app = launch(page: Self.mestreToLido, arguments: ["-now", "2026-12-23T20:22:00+01:00"])
        let journey = app.buttons.matching(NSPredicate(format: "label CONTAINS ' arrivi '")).firstMatch
        XCTAssertTrue(journey.waitForExistence(timeout: 10))
        journey.tap()
        let stops = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '7 fermate'")).firstMatch
        XCTAssertTrue(stops.waitForExistence(timeout: 5))
        for _ in 0..<3 where !stops.isHittable { app.swipeUp(velocity: .slow) }
        stops.tap()
        XCTAssertTrue(app.staticTexts["S. Marta"].waitForExistence(timeout: 5))
        try audit(app)
    }

    private func journeys(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Parti ' AND label CONTAINS ' arrivi '"))
    }

    /// `buttons[label]` takes at most 128 characters, and the sentence of a journey around midnight has more.
    private func button(_ label: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The ends of `journeys.grpc`.
    static let mestreToLido = """
        {"journeys": {"_0": {"time": {"now": {}}, \
        "origin": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.4822, "longitude": 12.2318}}}}}, \
        "destination": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.417, "longitude": 12.369}}}}}}}}
        """
}
