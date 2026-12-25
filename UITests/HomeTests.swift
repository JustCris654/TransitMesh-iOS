import CoreLocation
import XCTest

/// From the home to a journey and to a stop, with the audit of each page. The answers are recorded.
@MainActor
final class HomeTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testSearchOpensAJourneyAndIsRemembered() throws {
        let app = launch()
        // Without the position the home is still useful.
        XCTAssertTrue(app.buttons["Mostra le partenze vicino a te"].waitForExistence(timeout: 10))
        let field = app.searchFields["Dove vuoi andare?"]
        field.tap()
        XCTAssertTrue(app.buttons["Scegli sulla mappa"].waitForExistence(timeout: 5))
        // The key at the end closes the keyboard: with its cursor the audit never ends.
        field.typeText("merano\n")

        let station = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Merano, Stazione'")).firstMatch
        XCTAssertTrue(station.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Fermate e stazioni"].exists)
        let name = station.label
        try audit(app, without: .contrast)
        station.tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))

        // It is the destination now: the same text finds only the others.
        app.buttons["Partenza"].tap()
        app.searchFields["Da dove parti?"].typeText("merano\n")
        XCTAssertTrue(app.staticTexts["Fermate e stazioni"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[name].exists)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Recenti"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[name].exists)
    }

    func testDeparturesNearAndAFavourite() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.4384, longitude: 12.3190))
        let app = launch()
        let ask = app.buttons["Mostra le partenze vicino a te"]
        XCTAssertTrue(ask.waitForExistence(timeout: 10))
        ask.tap()
        // Its texts are in the language of the device: once, while the app is used, never.
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons.element(boundBy: 1).tap()

        let departure = app.buttons.matching(NSPredicate(format: "label CONTAINS ' per '")).firstMatch
        XCTAssertTrue(departure.waitForExistence(timeout: 10))
        try audit(app, without: .overMap)

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'P.le Roma, a '")).firstMatch.tap()
        let star = app.buttons["Aggiungi ai preferiti"]
        XCTAssertTrue(star.waitForExistence(timeout: 5))
        // A low panel has the room of one bar: nothing lies on the star.
        app.navigationBars["P.le Roma"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        XCTAssertTrue(app.buttons["Vai qui"].waitForNonExistence(timeout: 5))
        star.tap()
        XCTAssertTrue(app.buttons["Togli dai preferiti"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        let favorite = app.buttons["P.le Roma, fermata preferita"]
        XCTAssertTrue(favorite.waitForExistence(timeout: 5))
        favorite.tap()
        XCTAssertTrue(app.navigationBars["P.le Roma"].waitForExistence(timeout: 5))
    }

    func testAnotherPointTakesThePlaceOfTheFirst() throws {
        let app = launch()
        // Not while the app still opens: the finger would find nothing.
        XCTAssertTrue(app.searchFields["Dove vuoi andare?"].wait(for: \.isHittable, toEqual: true, timeout: 10))
        for x in [0.4, 0.6] {
            app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.3)).press(forDuration: 1)
            // The address next to each of the two: until it is there the title is "Punto sulla mappa".
            XCTAssertTrue(app.navigationBars["Via Piave 11"].waitForExistence(timeout: 5))
        }
        try audit(app, without: .overMap)
        app.buttons["Vai qui"].tap()
        XCTAssertTrue(app.navigationBars["Viaggi"].waitForExistence(timeout: 5))
    }
}
