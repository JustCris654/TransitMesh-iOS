import XCTest

/// What moves on the map and what can be rented, with the audit of the pages. The answers are recorded.
@MainActor
final class LayerTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTheVehicleOfATrip() throws {
        let app = launch(
            page: Self.lineOne,
            arguments: [
                "-now", "2026-12-24T08:51:00+01:00", "-GetTrip", "trip-followed", "-ListVehiclePositions", "vehicles-of-line",
            ])
        let vehicle = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Il mezzo è qui, Prossima fermata: S. Marcuola' AND label CONTAINS ' s fa'")
        ).firstMatch
        XCTAssertTrue(vehicle.waitForExistence(timeout: 10))
        try audit(app, without: .contrast)

        // The page is full: a tap makes place for the map.
        let layers = app.buttons["Livelli della mappa"]
        XCTAssertFalse(layers.isHittable)
        vehicle.tap()
        XCTAssertTrue(layers.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(vehicle.exists)

        // All the others of the line, for who wants them.
        layers.tap()
        app.buttons["Mezzi in tempo reale"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        // The one of the page is no element of the map: it has its row. The map tells how many there are.
        let map = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Mappa, ' AND label ENDSWITH 'tempo reale'"))
        XCTAssertTrue(map.firstMatch.waitForExistence(timeout: 5))
    }

    func testASharedVehicle() throws {
        let app = launch(arguments: ["-mapArea", Self.bergamo])
        let layers = app.buttons["Livelli della mappa"]
        XCTAssertTrue(layers.wait(for: \.isHittable, toEqual: true, timeout: 10))
        layers.tap()
        app.buttons["Mezzi condivisi"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
        XCTAssertEqual(layers.value as? String, "con i mezzi condivisi")

        let bicycle = app.buttons["Bici condivisa, nextbike Bergamo"]
        XCTAssertTrue(bicycle.waitForExistence(timeout: 5))
        bicycle.tap()
        XCTAssertTrue(app.navigationBars["Bici condivisa"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Apri in nextbike Bergamo"].exists)
        try audit(app, without: [.contrast, .elementDetection])

        app.buttons["Vai qui"].tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))
    }

    /// The run of `trip-followed.grpc`.
    private static let lineOne = """
        {"trip": {"_0": {"run": {"feed": "actv-nav", "trip": "NAV_ACTV_657_269", "serviceDate": "2026-12-24"}, \
        "line": {"id": {"feed": "actv-nav", "route": "1_UN"}, "shortName": "1", "mode": "ferry", "routeType": 4}, \
        "headsign": "P.le Roma"}}}
        """

    /// Around one bicycle of `shared-vehicles.grpc`, as the map keeps it: data in the form of a property list.
    private static let bergamo = {
        let area = #"{"south":45.6985,"west":9.6774,"north":45.7003,"east":9.6793}"#
        return "<\(area.utf8.map { String(format: "%02x", $0) }.joined())>"
    }()
}
