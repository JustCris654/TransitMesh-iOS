import XCTest

/// The own bicycle: chosen, left at a station, found again by the next search.
@MainActor
final class OwnVehicleTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testABicycleThatIsLeftAndTakenBack() throws {
        // A minute after the bicycle of the first journey was left: another recording has another time.
        let app = launch(
            page: Self.spineaToVenice,
            arguments: [
                "-GetInfo", "info-own-vehicle", "-Plan", "journeys-own-vehicle", "-RefreshItinerary", "refresh-own-vehicle",
                "-now", "2026-12-28T10:14:30+01:00",
            ])
        app.buttons["Opzioni"].tap()
        let vehicle = app.buttons["Mezzo, Nessuno"]
        XCTAssertTrue(vehicle.waitForExistence(timeout: 10))
        vehicle.tap()
        app.buttons["Bicicletta"].tap()
        XCTAssertTrue(app.switches["Fino alla fermata, poi parcheggio"].waitForExistence(timeout: 5))
        try audit(app)
        app.buttons["Fine"].tap()
        XCTAssertTrue(app.buttons["Opzioni: con la tua bici"].waitForExistence(timeout: 5))

        let journey = app.buttons.matching(
            NSPredicate(format: "label CONTAINS ' la tua bici per ' AND label CONTAINS ' Treno '")
        ).firstMatch
        XCTAssertTrue(journey.waitForExistence(timeout: 10))
        // With these journeys the edge of the screen cuts a clock, which the audit takes for a pale one. `JourneyTests` has
        // the contrast of both pages.
        try audit(app, without: .contrast)
        journey.tap()
        let memory = app.switches["Ricorda che la bici è qui"]
        XCTAssertTrue(memory.waitForExistence(timeout: 5))
        try audit(app, without: .contrast)
        memory.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()

        // The list was one for who has the bicycle with them. The next one goes by where it is, and says so.
        app.navigationBars.buttons.firstMatch.tap()
        let place = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'La tua bici è vicino a Spinea, dalle '"))
        XCTAssertTrue(place.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(journey.waitForExistence(timeout: 5))
        try audit(app, without: .contrast)
        app.buttons["È con me"].tap()
        XCTAssertTrue(place.firstMatch.waitForNonExistence(timeout: 5))
    }

    /// The ends of `journeys-own-vehicle.grpc`.
    private static let spineaToVenice = """
        {"journeys": {"_0": {"time": {"now": {}}, \
        "origin": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.492, "longitude": 12.16}}}}}, \
        "destination": {"chosen": {"_0": {"point": {"_0": {"latitude": 45.437, "longitude": 12.335}}}}}}}}
        """
}
