import Domain
import Foundation
import Testing

@testable import Guidance

// The app did not run for a while, and the traveller corrects the guide.

@Test func theTravellerIsFoundAgain() throws {
    // On board, and the alert to get off comes.
    var play = try busPlay()
    play.pauses = [at("16:53:00")..<at("17:03:00")]
    let aboard = play.run()
    #expect(aboard.ids == ["leave_now", "next_off", "last_stop", "off_here", "arrived"])
    #expect(aboard.phases[2] == (at("17:03:00"), .ride, 1))

    // Off with the phone locked, and led to the next ride: not put back on board.
    play = try busPlay(Plan(named: "mestre-rialto-4l-boat")) {
        $0.stay(80).walk(0).ride(1).walk(2).ride(3).walk(4).stay(60)
    }
    play.pauses = [at("17:10:00")..<at("17:13:00")]
    #expect(play.run().ids.dropFirst(5) == ["at_stop", "arriving", "boarded", "next_off", "off_here", "arrived"])

    // The same with the app awake and no position, as in the underground: the ride that nobody saw was not missed.
    play.pauses = []
    play.distort = { position, now in (at("16:54:00")..<at("17:13:00")).contains(now) ? nil : position }
    #expect(play.run().ids == ["leave_now", "at_stop", "arriving", "boarded", "next_off", "off_here", "arrived"])

    // Still at home: there is nothing to ask.
    play = try busPlay(from: "16:35:00") { $0.stay(920).walk(0).ride(1) }
    play.pauses = [at("16:36:00")..<at("16:46:00")]
    var questions = 0
    let home = play.run(until: at("16:52:00")) { if $0.question != nil { questions += 1 } }
    #expect(home.ids == ["leave_now"] && questions == 0)
    #expect(home.first("leave_now")! == (at("16:50:15"), "Parti ora per il bus 4L delle 16:58"))
}

/// iOS stops the app for a while on board. What was heard before is not heard again, and what is due since then comes.
@Test func aPauseOnBoardForgetsNothing() throws {
    // The alert came a stop earlier. The vehicle leaves the last one before theirs in the pause, or after it.
    var play = try busPlay()
    let whole = play.run()
    let (early, last) = (try #require(whole.first("next_off")).at, try #require(whole.first("last_stop")).at)
    for end in [last - 10, last + 3, last + 20] {
        play.pauses = [early + 3..<end]
        let played = play.run()
        #expect(played.alerts == whole.alerts)
        #expect(try #require(played.first("last_stop")).at == max(last, end))
    }

    /// Pauses in the minute after an alert.
    func expectNoRepeat(_ id: String, _ play: Play) throws {
        let whole = play.run()
        let said = try #require(whole.first(id)).at
        for (after, seconds) in [(5.0, 21.0), (10, 45), (40, 30)] {
            var paused = play
            paused.pauses = [said + after..<said + after + seconds]
            #expect(paused.run().alerts == whole.alerts)
        }
    }
    // Past the stop.
    play = Play(try Plan(named: "rovereto-marco-1"), from: at("16:28:00")) { $0.stay(80).walk(0).ride(1, stopsMore: 3) }
    try expectNoRepeat("passed", play)
    // On another road.
    play = try busPlay()
    play.distort = { position, now in
        var position = position
        if (at("17:03:00")..<at("17:06:00")).contains(now) { position.coordinate.latitude += 0.003 }
        return position
    }
    try expectNoRepeat("off_route", play)
    // The bus stands, and calls nowhere any more.
    let plan = try Plan(named: "mestre-venezia-4l")
    play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).leaving(at: at("17:00:40")).stay(300) }
    play.answer = { now in
        var bus = plan.trips[0].predicted(late: 0)
        if now > at("17:01:00") { for index in bus.calls.indices.dropFirst(4) { bus.calls[index].state = .canceled } }
        return ([bus], [])
    }
    try expectNoRepeat("exit_skipped", play)

    // On foot or still at home, too late for the only bus: the alert stays, else who has cleared it finds it there again.
    var alone = plan
    alone.journey.legs[1].change { $0.alternatives = [] }
    let late: [(Traveller) -> Traveller] = [{ $0.walk(0, speed: 1).stay(60) }, { $0.stay(400) }]
    for way in late {
        play = try busPlay(alone, from: "16:54:00", way)
        let missed = try #require(play.run().first("missed")).at
        play.pauses = [missed + 10..<missed + 35]
        var isGone = false
        let after = play.run(until: missed + 60) { isGone = isGone || ($0.now > missed && $0.alert?.id != "missed") }
        #expect(!isGone && after.searches.count == 1)
    }
}

/// The signal goes on the way down to the train, and comes back in the street: the clock says when to get off.
@Test func underground() throws {
    var plan = try Plan(named: "trento-rovereto-train")
    plan.journey.legs[1].change { $0.trainNumber = nil }
    var play = Play(plan, from: at("09:20:00", day: 24)) { $0.stay(150).walk(0).ride(1).walk(2).stay(60) }
    play.distort = { position, now in
        (at("09:30:00", day: 24)..<at("09:53:00", day: 24)).contains(now) ? nil : position
    }
    var questions: Set<[Placement]> = []
    let played = play.run { if let question = $0.question { questions.insert(question.options) } }
    #expect(played.ids == ["leave_now", "next_off", "arrived"])
    #expect(
        played.first("next_off")!.text == "La tua fermata, Rovereto, dovrebbe essere la prossima: controlla il nome")
    #expect(questions.contains([Placement(phase: .ride, leg: 1), Placement(phase: .wait, leg: 1)]))

    // Who says that they still wait is not put on the train again.
    play.taps = [(at("09:38:10", day: 24), .tap(.atStop))]
    #expect(play.run(until: at("09:41:00", day: 24)).guide.phase == .wait)
}

/// Who comes too late for a train of the underground takes the next one, and who does not come takes none.
@Test func theNextTrainOfTheUnderground() throws {
    var plan = try Plan(named: "trento-rovereto-train")
    plan.journey.legs[1].change {
        $0.trainNumber = nil
        // Too late for what would come after it: nobody sees which train they take.
        ($0.alternatives[0].trainNumber, $0.alternatives[0].keepsConnections) = (nil, false)
    }
    let next = try #require(plan.journey.legs[1].ride?.alternatives.first)
    let stop = plan.journey.legs[1].from.coordinate
    // At the stop a minute and a half after the train has left, without a signal since the stairs.
    var play = Play(plan, from: at("09:25:00", day: 24)) { $0.stay(161).walk(0).ride(1, late: 1140).walk(2).stay(60) }
    play.distort = { position, now in now > at("09:38:10", day: 24) ? nil : position }
    let played = play.run(until: next.arrival.best.instant)
    #expect(played.ids == ["leave_now", "late_risk", "missed", "next_off"] && played.alerts == ["leave_now", "next_off"])
    #expect(try #require(played.first("missed")).text.hasSuffix("Il prossimo passa alle 09:56"))
    #expect(try #require(played.first("next_off")).at > at("10:09:00", day: 24))

    // Still at home, where the phone has given no position for a while.
    play.traveller = Traveller(plan, from: play.start).stay(4000)
    play.distort = { position, now in now > at("09:28:00", day: 24) ? nil : position }
    #expect(play.run().alerts == ["leave_now"])

    // For a coffee on the way, 400 m before the stop, and only coarse positions come from there.
    play.traveller = Traveller(plan, from: play.start).walk(0, until: 450).stay(3000)
    play.distort = { position, now in
        var position = position
        if now > at("09:31:00", day: 24) { position.accuracy = 120 }
        // The first one comes only when the train has left, and the clock has put them on it.
        return (at("09:31:00", day: 24)..<at("09:39:00", day: 24)).contains(now) ? nil : position
    }
    let coffee = play.run()
    #expect(coffee.guide.fix.map { $0.coordinate.distance(to: stop) > 300 } == true)
    #expect(coffee.alerts == ["leave_now"] && coffee.phases.contains { $0.phase == .ride })
}

/// Two lines of an underground, with a walk between them and no signal from the first platform to the street. The answers of
/// the traveller must not take away the alert to get off.
@Test func fromOneUndergroundToTheNext() throws {
    var plan = try Plan(named: "mestre-rialto-4l-boat")
    for leg in plan.journey.rides { plan.journey.legs[leg].change { $0.line.mode = .rail } }
    let rides = plan.journey.rides.map { plan.journey.legs[$0] }
    let end = rides[1].arrival.best.instant
    var play = try busPlay(plan) {
        let waits = $0.stay(80).walk(0)
        return waits.stay(end.timeIntervalSince(waits.now)).walk(4).stay(60)
    }
    func silence(from start: Date) -> (Position, Date) -> Position? {
        { position, now in (start..<end + 60).contains(now) ? nil : position }
    }
    play.distort = silence(from: at("16:56:00"))
    func alerts() -> [Date] { play.run().messages.filter { $0.message.id == "next_off" }.map(\.at) }
    let whole = alerts()
    #expect(whole.count == 2)
    for (alert, ride) in zip(whole, rides) { #expect((30...240).contains(ride.arrival.best.instant.timeIntervalSince(alert))) }

    // The walk counts from there, not from the last position, that is from before the first ride.
    let off = rides[0].arrival.best.instant + 20
    play.taps = [(off, .tap(.gotOff))]
    let walks = play.run(until: off + 60).guide
    guard case .walk(let walking) = walks.screen.instruction, case .stop(_, _, _, .early) = walking.goal else {
        Issue.record("not on the way to the next train")
        return
    }
    #expect(abs(walking.metres - plan.journey.legs[2].distance) <= 5)
    #expect(alerts() == whole)

    // The time that they have waited is no delay of the train. When it leaves early, only they can say it.
    play.taps = [(at("16:58:15"), .tap(.boarded))]
    #expect(alerts() == whole)
    play.taps = [(at("16:56:30"), .tap(.boarded))]
    #expect(alerts() == [whole[0] - 90, whole[1]])
    // Also when the app does not run for a while after it.
    play.pauses = [at("17:02:00")..<at("17:02:30")]
    #expect(alerts() == [whole[0] - 90, whole[1]])

    // The app did not run for a while, and the last position is forgotten: before the departure, across it, on the train.
    play.taps = []
    for pause in [at("16:57:00")..<at("16:57:30"), at("16:57:50")..<at("16:59:10"), at("17:02:00")..<at("17:02:30")] {
        play.pauses = [pause]
        #expect(alerts() == whole)
    }
    // Across the second departure: they are not on the walk to it only since then, whether they have said that they got off
    // or not.
    play.pauses = [at("17:21:40")..<at("17:22:50")]
    #expect(alerts() == whole)
    play.taps = [(off, .tap(.gotOff))]
    #expect(alerts() == whole)
    play.taps = []
    // On the first metres of the ride, where they are seen and it is not sure yet.
    var moving = try busPlay(plan) { $0.stay(80).walk(0).ride(1) }
    moving.distort = silence(from: at("16:58:12"))
    moving.pauses = [at("16:58:13")..<at("16:59:10")]
    let board = moving.run()
    #expect(board.phases.contains { $0.phase == .board } && board.first("next_off")?.at == whole[0])
    // On the stairs, before they were seen at the stop.
    play.distort = silence(from: at("16:54:50"))
    play.pauses = [at("16:54:55")..<at("16:55:25")]
    #expect(alerts() == whole)
    play.distort = silence(from: at("16:56:00"))

    // One position of the cells is a kilometre away, on each train.
    play.pauses = []
    play.distort = { position, now in
        guard (at("16:56:00")..<end + 60).contains(now) else { return position }
        guard now == at("17:01:00") || now == at("17:26:00") else { return nil }
        return Position(
            coordinate: Coordinate(latitude: position.coordinate.latitude + 0.01, longitude: position.coordinate.longitude),
            accuracy: 300, measuredAt: position.measuredAt)
    }
    #expect(alerts() == whole)
    play.distort = silence(from: at("16:56:00"))

    // The guidance begins on the platform.
    play.start = at("16:56:00")
    play.taps = [(at("16:56:10"), .tap(.atStop))]
    #expect(alerts() == whole)
}

/// On the first train they hear that they lose the second one. The next one takes its place by the clock, and is not lost.
@Test func theNextTrainAfterALostOne() throws {
    var plan = try Plan(named: "mestre-rialto-4l-boat")
    for leg in plan.journey.rides { plan.journey.legs[leg].change { $0.line.mode = .rail } }
    plan.journey.legs[3].change {
        for index in $0.alternatives.indices {
            // They are too late for what would come after it.
            ($0.alternatives[index].line.mode, $0.alternatives[index].keepsConnections) = (.rail, false)
        }
    }
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 420).walk(2).ride(3, late: 720).walk(4).stay(60) }
    play.answer = { now in ([plan.trips[0].predicted(late: now < at("17:00:00") ? 0 : 420)] + plan.trips.dropFirst(), []) }
    play.distort = { position, now in (at("17:06:00")..<at("17:50:00")).contains(now) ? nil : position }
    let played = play.run()
    #expect(
        played.messages.filter { $0.message.id == "change_lost" }.map(\.message.sentence)
            == ["Perdi il treno della linea 2 delle 17:22. Cerco un altro percorso"])
    #expect(played.guide.journey.legs[3].departure.best.instant == at("17:34:00") && played.alerts.last == "next_off")
}

/// On a late bus, or still at the stop, and the first positions are too coarse to be used.
@Test func aPositionAfterAGuessByTheClock() throws {
    func played(_ way: (Traveller) -> Traveller, back: String, _ taps: [(at: Date, event: Event)] = []) throws -> Play {
        var play = Play(try Plan(named: "rovereto-marco-1"), from: at("16:28:00"), way)
        play.pauses = [at("16:36:00")..<at(back)]
        play.distort = { position, now in
            var position = position
            if (at(back)..<at(back) + 12).contains(now) { position.accuracy = 1200 }
            return position
        }
        play.taps = taps
        return play
    }
    // By the clock they are off, by the first good position still on it.
    let late = try played({ $0.stay(150).walk(0).ride(1, late: 240).walk(2).stay(60) }, back: "16:57:30").run()
    #expect(late.phases.contains { $0.phase == .walk })
    #expect(late.ids.suffix(3) == ["next_off", "off_here", "arrived"])
    let waiting = try played({ $0.stay(150).walk(0).stay(900) }, back: "16:38:00").run()
    #expect(waiting.ids == ["leave_now", "at_stop", "arriving", "gone"])

    // The traveller knows better than any position, and can still say that they are on the bus.
    let confirmed = try played(
        { $0.stay(150).walk(0).ride(1, late: 240) }, back: "16:57:30", [(at("16:57:41"), .tap(.confirm))]
    ).run(until: at("16:58:00"))
    var guide = confirmed.guide
    #expect(guide.phase == .walk && guide.screen.answers == [.stillAboard])
    _ = guide.take(.tap(Answer.stillAboard.tap), at: guide.now)
    #expect(guide.phase == .ride && guide.leg == 1)
}

/// The walk comes to the stop along the road that the bus takes from there.
@Test func aQuestionThatOnlyTheTravellerCanAnswer() throws {
    var plan = try Plan(named: "mestre-venezia-4l")
    let road = Array(plan.journey.legs[1].path.prefix(12).reversed())
    plan.journey.legs[0].path = road
    let now = at("16:58:20")
    var guide = try #require(Guide(plan.journey, from: plan.request, at: now))
    _ = guide.take(.position(Position(coordinate: road[4], accuracy: 10, measuredAt: now)), at: now)
    let question = try #require(guide.question)
    #expect(!question.isClear && question.options == [Placement(phase: .walk, leg: 0), Placement(phase: .ride, leg: 1)])
    #expect(
        question.options.map(guide.question)
            == ["Stai andando a piedi verso la fermata Corso del Popolo Mestrina?", "Sei a bordo del bus 4L?"])
    _ = guide.take(.place(question.options[1]), at: now)
    #expect(guide.phase == .ride && guide.leg == 1 && guide.question == nil)
}

/// A bus is twenty minutes late, and the train after it, that some feeds draw with two points, is about to leave.
@Test func aRoughLineTakesNobodyWhoIsFarFromItsStops() throws {
    var plan = try Plan(named: "mestre-rialto-4l-boat")
    plan.journey.legs[3].path = [plan.journey.legs[3].from.coordinate, plan.journey.legs[3].to.coordinate]
    let now = at("17:21:30")
    var guide = try #require(Guide(plan.journey, from: plan.request, at: now))
    let stop = plan.journey.legs[1].from.coordinate
    _ = guide.take(.position(Position(coordinate: stop, accuracy: 10, measuredAt: now)), at: now)
    #expect(guide.phase == .walk && guide.leg == 0)
}

@Test func correctionsByTheTraveller() throws {
    // At the stop, where the position is 200 m away.
    var play = try busPlay(from: "16:50:00") { $0.walk(0, until: 250).stay(400) }
    play.taps = [(at("16:54:00"), .tap(.atStop))]
    #expect(play.run(until: at("16:57:50")).guide.phase == .wait)

    // Off, tapped on the alert and before the stop: the alert stays, and the ride is not lost.
    play = try busPlay()
    let tapped = play.run().first("next_off")!.at + 4
    play.taps = [(tapped, .tap(.gotOff))]
    #expect(play.run(until: tapped + 15).guide.words.title == "Scendi tra 2 fermate")
    #expect(play.run().ids == whole)

    // Off the boat at the pier before theirs, tapped two seconds after it has stopped: how it came there does not take that
    // back, only a boat that goes on with them does.
    let boats = try Plan(named: "mestre-rialto-4l-boat")
    let pier = boats.trips.first { $0.run == boats.journey.legs[3].ride?.run }!.calls[boats.track(3).alight - 1]
    play = try busPlay(boats) { $0.stay(80).walk(0).ride(1).walk(2).ride(3).walk(4).stay(60) }
    var stopped: Date?
    _ = play.run {
        let isThere = $0.isAboard && $0.fix!.coordinate.distance(to: pier.stop.coordinate) < 15
        if stopped == nil, isThere { stopped = $0.now }
    }
    let landed = try #require(stopped) + 2
    play.taps = [(landed, .tap(.gotOff))]
    var isEarly = true
    _ = play.run(until: landed + 45) { if $0.now > landed { isEarly = isEarly && $0.loss == .early } }
    #expect(isEarly)
    #expect(play.run().ids.suffix(3) == ["next_off", "off_here", "arrived"])
    play.traveller = play.traveller.leaving(at: landed).stay(400)
    #expect(play.run().guide.loss == .early)

    // Off, tapped a moment after the guide has seen it: the walk that follows is not left out.
    play = try busPlay(Plan(named: "mestre-rialto-4l-boat")) { $0.stay(80).walk(0).ride(1).walk(2).ride(3) }
    let off = play.run().phases.first { $0.leg == 2 }!.at
    play.taps = [(off + 1, .tap(.gotOff))]
    #expect(play.run(until: off + 5).guide.leg == 2)

    // On along the road of the bus that has left without them.
    play = try timetablePlay()
    play.traveller = Traveller(play.plan, from: play.start).stay(80).walk(0).stay(150).walk(along: 1, 220).stay(600)
    var asked: Date?
    _ = play.run { if asked == nil, $0.screen.answers == [.aboard, .waitingForNext] { asked = $0.now } }
    let tap = try #require(asked) + 5
    play.taps = [(tap, .tap(Answer.waitingForNext.tap))]
    let waits = play.run(until: tap + 1)
    #expect(waits.guide.journey.legs[1].departure.best.instant == at("17:45:00"))

    // Started on board.
    let plan = try Plan(named: "mestre-venezia-4l")
    play = Play(plan, from: at("17:02:00")) { _ in
        Traveller(plan, from: at("16:50:00")).ride(1).walk(2).stay(60)
    }
    play.taps = [(at("17:02:05"), .tap(.boarded))]
    #expect(play.run().ids == ["boarded", "next_off", "last_stop", "off_here", "arrived"])
}

/// The traveller reports being on board the bus by mistake. Meanwhile the boat is canceled, and the response with its
/// alternative departures has none for the bus, because the backend does not search for those of a ride under way.
@Test func theNextDepartureForWhoIsNotOnBoard() throws {
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    var play = try busPlay(plan) { $0.stay(80).walk(0).stay(520) }
    play.answer = { now in
        var trips = plan.trips
        if now >= at("16:59:00") {
            for index in trips.indices where trips[index].run == plan.journey.legs[3].ride?.run { trips[index].state = .canceled }
        }
        // The backend does not respond after the correction.
        return now < at("17:03:30") ? (trips, []) : nil
    }
    play.taps = [(at("16:58:30"), .tap(.boarded)), (at("17:03:30"), .tap(Answer.stillAtStop.tap))]
    let played = play.run()
    #expect(played.guide.journey.legs[3].departure.best.instant == at("17:34:00"))
    let gone = try #require(played.first("gone"))
    #expect(gone.text.hasSuffix("Il prossimo passa alle 17:08") && gone.at < at("17:03:45"))
}

/// "Annulla" takes back the answer, and nothing that was told of the rides in the meantime.
@Test func anAnswerIsTakenBack() throws {
    var plan = try Plan(named: "mestre-rialto-4l-boat")
    plan.journey.legs[3].change { $0.alternatives = [] }
    let boat = try #require(plan.journey.legs[3].ride).run
    func play(canceledFrom start: String) throws -> Play {
        var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(2).stay(60) }
        play.answer = { now in
            (
                plan.trips.map { trip in
                    var trip = trip
                    if trip.run == boat, now >= at(start) { trip.state = .canceled }
                    return trip
                }, []
            )
        }
        return play
    }
    // On the way to the stop. The second answer says that the boat is canceled, twenty seconds after the tap.
    var early = try play(canceledFrom: "16:51:50")
    let told = try #require(early.run().first("canceled")).at
    early.taps = [(told - 20, .tap(.atStop))]
    early.undo = told + 1
    let back = early.run(until: told + 1).guide
    #expect(back.phase == .walk && back.isWayNeeded && back.alert?.id == "canceled")
    #expect(early.run().alerts == ["leave_now", "canceled", "arriving", "next_off", "last_stop"])

    // Without a signal on the bus nobody sees that "Sono sceso" is wrong. The boat is the next ride then, for which one
    // answer is enough, and on board it takes two.
    var dark = try play(canceledFrom: "17:04:00")
    dark.distort = { position, now in (at("17:03:00")..<at("17:09:30")).contains(now) ? nil : position }
    dark.taps = [(at("17:03:50"), .tap(.gotOff))]
    let canceled = try #require(dark.run(until: at("17:05:00")).first("canceled")).at
    dark.undo = canceled + 1
    let aboard = dark.run(until: canceled + 1).guide
    #expect(aboard.phase == .ride && aboard.leg == 1 && aboard.question == nil && aboard.alert?.id == "canceled")
    #expect(dark.run().alerts.filter { $0 == "canceled" }.count == 1)

    // The alert to get off was due while they were off by mistake.
    dark = try play(canceledFrom: "18:00:00")
    dark.distort = { position, now in now > at("17:03:00") ? nil : position }
    let due = try #require(dark.run().first("next_off")).at
    dark.taps = [(due - 10, .tap(.gotOff))]
    #expect(!dark.run(until: due + 15).ids.contains("next_off"))
    dark.undo = due + 15
    #expect(dark.run().first("next_off")?.at == due + 15)
    // Heard before the answer, or with it, it is not heard again.
    dark.taps = [(due + 10, .tap(.gotOff))]
    #expect(dark.run().alerts.filter { $0 == "next_off" }.count == 1)

    // They say that they are on the bus before it is sure. The guide without that answer sees it some seconds later, and
    // waits for a second answer about what they have heard: the boat is lost, or the bus does not call at their stop.
    let bus = try #require(plan.journey.legs[1].ride)
    var ride = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 600).walk(2).stay(60) }
    let board = try #require(ride.run().phases.first { $0.phase == .board }).at
    ride.taps = [(board + 2, .tap(.boarded))]
    for id in ["change_lost", "exit_skipped"] {
        ride.answer = { now in
            var trips = plan.trips
            if id == "exit_skipped", now > board { trips[0].calls[bus.alight].state = .canceled }
            return (trips, [])
        }
        ride.undo = nil
        let heard = try #require(ride.run().first(id)).at
        ride.undo = heard + 1
        let taken = ride.run(until: heard + 1).guide
        #expect(taken.phase == .ride && taken.alert?.id == id)
        #expect(ride.run().alerts.filter { $0 == id }.count == 1)
    }
}
