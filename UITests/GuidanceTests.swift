import CoreLocation
import XCTest

/// A guidance from "Avvia" to "Termina", with the taps of a traveller. The answers are recorded.
@MainActor
final class GuidanceTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Arrival at 17:45 instead of 17:30 rules out the first two returns. The new search finds a departure
    /// at 20:35, five minutes after the last option of the original list.
    func testADelayMovesTheReturn() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.49, longitude: 12.24))
        let app = launch(
            page: JourneyTests.homeToGym.replacing("\"time\":", with: "\"minimumStay\": 150, \"time\":"),
            arguments: [
                "-now", "2027-01-03T17:00:00+01:00", "-PlanRoundTrip", "round-trip", "-RefreshItinerary", "refresh-round-trip",
                "-RefreshItineraryLater", "refresh-delayed", "-Plan", "return-later",
            ])
        let trip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Andata.'")).firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 10))
        trip.tap()
        start(app)
        let changed = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Permanenza di 2 ore e 50 minuti'"))
        for _ in 0..<4 where !changed.firstMatch.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(changed.firstMatch.exists)
        end(app)
        XCTAssertTrue(changed.firstMatch.waitForExistence(timeout: 5))
    }

    /// Already at the door, with no need for the guide during the stay. Only the files of the test survive relaunch.
    func testTheReturnSurvivesClosingGuidance() async throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.49, longitude: 12.5528))
        let app = launch(
            page: JourneyTests.homeToGym.replacing("\"time\":", with: "\"minimumStay\": 150, \"time\":"),
            arguments: [
                "-now", "2027-01-03T17:28:00+01:00", "-PlanRoundTrip", "round-trip", "-RefreshItinerary", "refresh-round-trip",
            ])
        let trip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Andata.'")).firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 10))
        trip.tap()
        start(app)
        let close = app.buttons["Chiudi"]
        XCTAssertTrue(close.waitForExistence(timeout: 15))
        // After the one-minute undo window the page stays open but the session cannot save a choice on close.
        try await Task.sleep(for: .seconds(63))
        let others = app.buttons["Altri ritorni"]
        for _ in 0..<4 where !others.isHittable { app.swipeUp(velocity: .slow) }
        others.tap()
        let later = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Ritorno.' AND label CONTAINS 'Permanenza di'")
        ).firstMatch
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        let choice = try XCTUnwrap(later.label.components(separatedBy: ". Permanenza di").first)
        later.tap()
        close.tap()
        let back = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ritorno '")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        let saved = back.label
        app.terminate()
        app.launchArguments = ["-keepTestFiles"]
        app.launch()
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        XCTAssertEqual(back.label, saved)
        back.tap()
        XCTAssertTrue(app.navigationBars["Ritorno"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", choice)).firstMatch.exists)
        XCTAssertTrue(app.buttons["Altri ritorni"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Avvia la guida"].exists)
    }

    /// A train and a boat, some minutes before the traveller has to leave for the train.
    func testAJourneyIsGuidedUntilTheTravellerEndsIt() throws {
        let app = startGuidance(at: "19:51:00")
        XCTAssertTrue(instruction("Parti ", in: app).waitForExistence(timeout: 5))

        // With a good position the app sees by itself when they are at the station.
        XCTAssertTrue(app.buttons["Sono già a bordo"].exists)
        XCTAssertFalse(app.buttons["Sono alla fermata"].exists)
        walkWithTheMap(in: app)
        let waiting = instruction("Stazione ", in: app)
        // The guide believes such a jump only after some positions, and a simulator that does not move sends one.
        for step in 0..<10 where !waiting.exists {
            XCUIDevice.shared.location = XCUILocation(
                location: CLLocation(latitude: 45.48203 + Double(step % 2) * 0.00001, longitude: 12.23208))
            _ = waiting.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(waiting.exists)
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

        end(app)
        XCTAssertTrue(app.buttons["Avvia la guida"].waitForExistence(timeout: 5))
    }

    /// On foot the map goes along, until the traveller moves it or wants it back.
    private func walkWithTheMap(in app: XCUIApplication) {
        let position = app.buttons["La mia posizione"]
        var walked = 0.0
        func walk() {
            // About ten metres in a second and a half, on the way to the station.
            walked += 0.0001
            XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.4850 - walked, longitude: 12.2318))
        }
        func follows(within seconds: Int) -> Bool {
            for _ in 0..<seconds where position.value as? String != "La mappa ti segue" {
                walk()
                _ = position.wait(for: \.isSelected, toEqual: true, timeout: 1)
            }
            return position.value as? String == "La mappa ti segue"
        }
        XCTAssertTrue(follows(within: 15))
        // While the map moves by itself.
        walk()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            .press(forDuration: 0, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.35)))
        XCTAssertFalse(follows(within: 3))
        position.tap()
        XCTAssertTrue(follows(within: 1))
    }

    /// A minute later it is time to leave. The app is not in front any more, and its page of the guidance not open.
    func testAnAlertComesWithoutTheAppAndOpensThePage() throws {
        let app = startGuidance(at: "19:52:00")
        XCTAssertTrue(instruction("Parti ", in: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCUIDevice.shared.press(.home)

        let alert = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Parti ora per il treno '"))
        XCTAssertTrue(alert.firstMatch.waitForExistence(timeout: 120))
        // The card, in the island: the simulator of the tests is a phone that has one.
        let card = NSPredicate(format: "label CONTAINS '. Parti ora. '")
        XCTAssertTrue(springboard.descendants(matching: .any).matching(card).firstMatch.exists)
        alert.firstMatch.tap()
        XCTAssertTrue(instruction("Parti ora", in: app).waitForExistence(timeout: 10))
        end(app)
    }

    /// The train is canceled once the guidance runs, and another journey takes the place of the whole one.
    func testALostJourneyGoesOnWithAnotherOne() throws {
        let app = startGuidance(at: "19:51:00", "-cancelsRideLater")
        let lost = instruction("Serve un altro percorso", in: app)
        XCTAssertTrue(lost.waitForExistence(timeout: 10))
        try audit(app, without: .overMap)
        // "Il treno REG 16808 è soppresso".
        let reason = NSPredicate(format: "label CONTAINS %@", lost.label.components(separatedBy: ". ")[1])
        let canceled = app.descendants(matching: .any).matching(reason).firstMatch

        let ways = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Parti ' AND label CONTAINS ' arrivi '"))
        // The recorded answers offer the canceled train again, with the first one.
        let way = ways.element(boundBy: 1)
        XCTAssertTrue(way.waitForExistence(timeout: 5))
        way.tap()
        // The tap only asks.
        XCTAssertTrue(lost.exists)
        let follow = app.buttons["Segui questo viaggio"]
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        follow.tap()
        // And they cancel the train of the new journey too, as soon as it is asked for.
        XCTAssertTrue(canceled.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Annulla"].exists)
        end(app)
    }

    /// From the page of the journey, through the questions of the app and of iOS. `time`: on 23 December 2026.
    private func startGuidance(at time: String, _ arguments: String...) -> XCUIApplication {
        // Some hundred metres from the station: at the station the guide sees by itself that they wait.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 45.4850, longitude: 12.2318))
        let app = launch(page: JourneyTests.mestreToLido, arguments: ["-now", "2026-12-23T\(time)+01:00"] + arguments)
        let journey = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Parti ' AND label CONTAINS ' arrivi '"))
        XCTAssertTrue(journey.firstMatch.waitForExistence(timeout: 10))
        journey.firstMatch.tap()
        start(app)
        return app
    }

    private func start(_ app: XCUIApplication) {
        let start = app.buttons["Avvia la guida"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let reason = app.alerts["Ti avviso anche con il telefono in tasca"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        reason.buttons["Continua"].tap()
        // The texts of iOS are in the language of the device. The position: once, while the app is used, never.
        let question = springboard.alerts.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons.element(boundBy: 1).tap()
        // The notifications: no, yes. Asked only once after an installation, and a test cannot take the answer back.
        if question.wait(for: \.buttons.count, toEqual: 2, timeout: 3) { question.buttons.element(boundBy: 1).tap() }
    }

    private func end(_ app: XCUIApplication) {
        app.buttons["Termina"].tap()
        let end = app.buttons["Termina la guida"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
    }

    /// The whole instruction is one element.
    private func instruction(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS '. '", start))
            .firstMatch
    }
}
