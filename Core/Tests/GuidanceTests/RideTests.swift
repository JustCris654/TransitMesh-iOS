import Domain
import Foundation
import Testing

@testable import Guidance

// Vehicles that are late, do not come, or take another way.

extension Plan {
    fileprivate func vehicle(at stop: Int, measured time: Date) -> Vehicle {
        Vehicle(
            id: .init(feed: "actv-aut", vehicle: "1"), coordinate: trips[0].calls[stop].stop.coordinate, run: trips[0].run,
            measuredAt: time)
    }

    /// The first bus and the one after it, as the backend has them once the first one runs again.
    var withBusAmongOthers: Plan {
        var plan = self
        plan.journey.legs[1].change {
            $0.alternatives[0].keepsConnections = true
            let next = $0.alternatives[0]
            var own = next
            (own.run, own.state, own.board, own.alight) = ($0.run, .live, $0.board, $0.alight)
            (own.departure, own.arrival) = (journey.legs[1].departure, journey.legs[1].arrival)
            $0.alternatives = [own, next]
        }
        return plan
    }
}

@Test func realTimeData() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    let onTheWay = whole.replacing(["leave_now"], with: ["leave_now", "delay"])

    // A delay is told once, and that the bus arrives only when it was seen at the stop before. The prediction comes when
    // the bus gets ready, and says one minute less than what happens.
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 300).walk(2).stay(60) }
    let late = plan.trips.map { $0.predicted(late: 240) }
    play.answer = { now in
        now < at("16:54:00") ? (plan.trips, []) : (late, [plan.vehicle(at: 0, measured: now - 25)])
    }
    let delayed = play.run()
    #expect(delayed.ids == onTheWay)
    #expect(delayed.first("delay")!.text == "Il bus 4L ora passa alle 17:02")
    #expect(delayed.first("arriving")!.at == at("17:01:00"))

    // The source loses the bus around its departure, as that of ACTV does: by the timetable it is gone when it comes.
    play.answer = { now in
        let isLost = now < at("16:54:00") || (at("17:02:10")..<at("17:03:50")).contains(now)
        return (isLost ? plan.trips : plan.trips.map { $0.predicted(late: 300) }, [])
    }
    let lost = play.run()
    #expect(lost.ids == onTheWay)
    #expect(lost.first("boarded")!.at < at("17:04:00"))

    // The bus has passed the stop, and the traveller is still there.
    var left = try busPlay(plan) { $0.stay(80).walk(0).stay(900) }
    left.answer = { now in (plan.trips, now < at("16:58:30") ? [] : [plan.vehicle(at: 3, measured: now - 25)]) }
    let gone = left.run(until: at("17:02:00"))
    #expect(gone.first("gone")!.at < at("17:00:00"))
    #expect(gone.guide.journey.legs[1].ride?.run == plan.trips[1].run)
}

/// Two minutes later than told are no delay to speak of, but it is not time any more. It is again when the page says so.
@Test func aDepartureThatMovesByTwoMinutes() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    func play(from start: String, _ late: @escaping (Date) -> Double, _ way: (Traveller) -> Traveller) throws -> Play {
        var play = try busPlay(plan, way)
        play.answer = { now in ([plan.trips[0].predicted(late: now < at(start) ? 0 : late(now))] + plan.trips.dropFirst(), []) }
        return play
    }
    func times(_ id: String, _ played: Played) -> [Date] { played.messages.filter { $0.message.id == id }.map(\.at) }

    // At home. In between the lock screen does not send them off.
    let home = try play(from: "16:50:30", { _ in 120 }) { $0.stay(200) }
    let early = home.run(until: at("16:51:10")).guide
    #expect(early.alert == nil && early.words.title == "Parti tra" && early.words.figure == "1 min")
    #expect(times("leave_now", home.run()) == [at("16:50:15"), at("16:52:15")])
    #expect(home.run().guide.alert?.id == "leave_now")
    // Seven minutes are told, and then taken back.
    let isBack = try play(from: "16:50:30", { $0 < at("16:52:30") ? 420 : 0 }) { $0.stay(240) }.run()
    #expect(isBack.ids == ["leave_now", "delay", "delay", "leave_now"] && isBack.guide.alert?.id == "leave_now")
    // Who has left does not hear it again, nor does anybody when the prediction goes back and forth.
    #expect(times("leave_now", try play(from: "16:50:30", { _ in 120 }) { $0.stay(80).walk(0) }.run()).count == 1)
    let wavers = try play(from: "16:50:20", { Int($0.timeIntervalSince(at("16:50:20"))) / 30 % 2 == 0 ? 100 : 0 }) {
        $0.stay(300)
    }
    #expect(times("leave_now", wavers.run()) == [at("16:50:15")])

    // At the stop.
    let stop = try play(from: "16:57:10", { _ in 120 }) { $0.stay(80).walk(0).ride(1, late: 120).walk(2).stay(60) }
    #expect(stop.run(until: at("16:57:50")).guide.alert == nil)
    let played = stop.run()
    #expect(times("arriving", played) == [at("16:57:00"), at("16:59:00")])
    #expect(played.alerts == ["leave_now", "arriving", "arriving", "next_off", "last_stop"])
}

@Test func aCanceledRide() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    var play = try busPlay(plan)
    var canceled = plan.trips[0]
    canceled.state = .canceled
    play.answer = { _ in ([canceled, plan.trips[1]], []) }
    let played = play.run(until: at("16:56:00"))
    #expect(played.ids.first == "canceled")
    #expect(played.first("canceled")!.text == "Il bus 4L delle 16:58 è soppresso. Il prossimo passa alle 17:08")
    #expect(played.guide.phase == .wait)

    // It runs, but without the stop to get off at.
    var short = plan.trips[0].predicted(late: 0)
    short.calls[try #require(plan.journey.legs[1].ride).alight].state = .canceled
    play.answer = { [short] _ in ([short, plan.trips[1]], []) }
    let skipped = play.run(until: at("16:56:00"))
    #expect(
        skipped.first("canceled")!.text
            == "Il bus 4L delle 16:58 salta la fermata a cui scendi. Il prossimo passa alle 17:08")
    #expect(skipped.alerts.first == "canceled")

    // The whole line is suspended: nobody hears of each of its departures.
    let runs = [plan.trips[0].run] + (plan.journey.legs[1].ride?.alternatives.map(\.run) ?? [])
    let suspended = runs.map { run in
        var trip = canceled
        trip.run = run
        return trip
    }
    play.answer = { now in (now < at("16:56:00") ? plan.trips : suspended, []) }
    #expect(
        play.run(until: at("16:57:30")).messages.filter { $0.message.id == "canceled" }.map(\.message.sentence)
            == ["Il bus 4L delle 16:58 è soppresso. Cerco un altro percorso"])

    // Told to miss it, they have run and are there in time: that it does not come after all is news again.
    play = Play(try Plan(named: "rovereto-marco-1"), from: at("16:30:00")) { $0.stay(220).walk(0, speed: 2.9).stay(300) }
    let trips = play.plan.trips
    play.answer = { now in
        var bus = trips[0].predicted(late: 0)
        if now > at("16:34:50") { bus.state = .canceled }
        return ([bus] + trips.dropFirst(), [])
    }
    let ran = play.run(until: at("16:36:00"))
    #expect(ran.ids == ["leave_now", "missed", "at_stop", "arriving", "canceled"])
    #expect(ran.alerts == ["leave_now", "arriving", "canceled"])
}

/// The whole line is suspended, and then its other buses run again. They hear nothing new when they are back at the stop.
@Test func aRideThatIsReplacedLater() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    let stop = plan.journey.legs[1].from.coordinate
    let away = Coordinate(latitude: stop.latitude + 0.0018, longitude: stop.longitude)
    let others = plan.journey.legs[1].ride?.alternatives.map(\.run) ?? []
    var play = try busPlay(plan) { $0.stay(80).walk(0).stay(150).walk(to: away).walk(to: stop).stay(90) }
    play.answer = { now in
        let canceled = [plan.trips[0].run] + (now < at("16:58:30") ? others : [])
        return (
            canceled.map { run in
                var trip = plan.trips[0]
                (trip.run, trip.state) = (run, now < at("16:56:00") ? .timetable : .canceled)
                return trip
            }, []
        )
    }
    let played = play.run()
    #expect(played.alerts == ["leave_now", "canceled"] && played.guide.phase == .wait && played.guide.loss == nil)
    #expect(played.first("canceled")!.text == "Il bus 4L delle 16:58 è soppresso. Cerco un altro percorso")
    let replaced = "Il bus 4L delle 16:58 è soppresso. Il prossimo passa alle 17:08"
    #expect(played.guide.alert?.sentence == replaced)
    // The same for the last news on the page.
    let news = try #require(played.messages.last { $0.message.id == "canceled" })
    #expect(played.guide.current(news.message)?.sentence == replaced)
}

/// The backend takes a cancellation back, as that of two boats in a night of December 2026.
@Test func aRideThatIsNotCanceledAnyMore() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    var alone = plan
    alone.journey.legs[1].change { $0.alternatives = [] }
    func play(_ plan: Plan, canceled: [ClosedRange<Date>], isSkipped: Bool = false) throws -> Play {
        var play = try busPlay(plan)
        let runs = plan.trips[0].predicted(late: 0)
        var bus = runs
        if isSkipped { bus.calls[plan.journey.legs[1].ride!.alight].state = .canceled } else { bus.state = .canceled }
        play.answer = { [bus] now in ([canceled.contains { $0 ~= now } ? bus : runs] + plan.trips.dropFirst(), []) }
        return play
    }

    // At the stop, where nothing else leaves: back to the wait, heard as the bad news was, and on to the arrival.
    let bad = at("16:55:30")...at("16:56:20")
    for isSkipped in [false, true] {
        let wait = try play(alone, canceled: [bad], isSkipped: isSkipped)
        #expect(wait.run(until: at("16:56:20")).guide.loss == .missed)
        let back = wait.run(until: at("16:57:20"))
        #expect(back.first("restored")!.text == "Il bus 4L delle 16:58 passa, puoi prenderlo")
        #expect(back.guide.phase == .wait && back.guide.loss == nil && !back.guide.isWayNeeded && back.guide.needs.search == nil)
        #expect(wait.run().alerts == ["leave_now", "canceled", "restored", "arriving", "next_off", "last_stop"])
    }

    // Each time that it changes is told, and the lock screen has the last one.
    let again = try play(alone, canceled: [at("16:52:00")...at("16:53:00"), at("16:55:00")...at("16:59:00")])
    #expect(again.run(until: at("16:57:00")).alerts == ["leave_now", "canceled", "restored", "canceled"])
    guard case .restored = again.run(until: at("16:54:50")).guide.alert else {
        Issue.record("the alert is not true any more")
        return
    }

    // On the way, and before it, for who is in time: else it is still lost, but not canceled.
    let start = try play(alone, canceled: [at("16:49:00")...at("16:50:00")])
    #expect(start.run().alerts == ["canceled", "restored", "leave_now", "arriving", "next_off", "last_stop"])
    var late = try play(alone, canceled: [at("16:49:00")...at("16:57:20")])
    late.traveller = late.traveller.leaving(at: at("16:49:00")).stay(600)
    let missed = late.run().guide
    #expect(missed.loss == .missed)
    guard case .givenUp(_, .missed, nil) = missed.alert else {
        Issue.record("said to be canceled")
        return
    }

    // The next one has taken its place. At the stop the backend has it among the other departures again.
    let first = try play(plan.withBusAmongOthers, canceled: [bad]).run()
    #expect(first.alerts == ["leave_now", "canceled", "restored", "arriving", "next_off", "last_stop"])
    #expect(first.first("canceled")!.text.hasSuffix("Il prossimo passa alle 17:08"))
    #expect(first.guide.journey.legs[1].ride?.run == plan.trips[0].run && first.guide.phase == .done)
}

@Test func aMissedRide() throws {
    var plan = try Plan(named: "mestre-venezia-4l")
    func found(leaving departure: String, arriving arrival: String) -> Journey {
        var journey = plan.journey
        journey.legs[1].departure.best.instant = at(departure)
        journey.legs[2].arrival.best.instant = at(arrival)
        return journey
    }
    // The next departure takes its place, and only what is much earlier is proposed.
    let (better, same) = (found(leaving: "17:05:00", arriving: "17:12:00"), found(leaving: "17:05:00", arriving: "17:21:00"))
    var play = try busPlay(plan, from: "16:54:00") { $0.walk(0, speed: 1).stay(60) }
    play.find = { _ in [better, same] }
    let played = play.run()
    #expect(played.ids == ["leave_now", "late_risk", "missed", "at_stop"])
    // The next one is on the screen already: nothing is heard.
    #expect(played.alerts == ["leave_now"])
    let missed = try #require(played.first("missed"))
    #expect(missed.text == "Non prendi il bus 4L delle 16:58. Il prossimo passa alle 17:08")
    #expect(played.searches.first?.time == .departure(missed.at))
    #expect(played.guide.proposals == [better])
    // On foot they are there earlier only when they set out soon.
    var walk = plan.journey
    walk.legs = [walk.legs[0]]
    walk.legs[0].departure.best.instant = missed.at
    walk.legs[0].arrival.best.instant = missed.at + 900
    play.traveller = play.traveller.stay(300)
    play.find = { [walk] _ in [walk] }
    #expect(play.run(until: at("17:01:00")).guide.proposals == [walk])
    #expect(play.run(until: at("17:07:00")).guide.proposals == nil)

    // Nothing else leaves: another journey from here is needed.
    plan.journey.legs[1].change { $0.alternatives = [] }
    let other = found(leaving: "17:08:00", arriving: "17:22:00")
    play = try busPlay(plan, from: "16:56:30") { $0.walk(0).stay(30) }
    play.find = { _ in [other] }
    let lost = play.run()
    #expect(lost.first("missed")!.text == "Non prendi il bus 4L delle 16:58. Cerco un altro percorso")
    #expect(lost.alerts.last == "missed")
    let onFoot = play.run(until: lost.first("missed")!.at + 5).guide
    #expect(onFoot.loss == .missed && onFoot.isWayNeeded && onFoot.proposals == [other])
    // By the timetable. At the stop it can still come.
    var guide = lost.guide
    guard case .wait(let waiting) = guide.screen.instruction else {
        Issue.record("not waiting")
        return
    }
    #expect(guide.loss == nil && guide.isWayNeeded && waiting.otherWays == .found)
    _ = guide.take(.choose(other), at: guide.now + 1)
    #expect(!guide.isWayNeeded && guide.proposals == nil && guide.phase == .wait)

    // From a stop a kilometre away: over when nobody can be there in time any more, not only when it leaves.
    var far = found(leaving: "17:15:00", arriving: "17:29:00")
    far.legs[1].from.coordinate.latitude += 0.01
    play.traveller = play.traveller.stay(300)
    play.find = { [far] _ in [far] }
    #expect(play.run(until: at("17:03:00")).guide.proposals == [far])
    #expect(play.run(until: at("17:06:00")).guide.proposals == [])
}

/// The next bus of the line is the first one of tomorrow.
private func lastBusPlay(late: Double = 0) throws -> Play {
    var play = try timetablePlay(late: late)
    play.plan.journey.legs[1].change {
        $0.alternatives[0].departure.best.instant += 45_000
        $0.alternatives[0].arrival.best.instant += 45_000
    }
    return play
}

/// The last bus of the evening, seven minutes late, and nobody knows it.
@Test func theLastBusIsLate() throws {
    var play = try lastBusPlay(late: 420)
    var alone = play
    alone.answer = { _ in nil }
    #expect(alone.run().ids == lateHop)
    let played = play.run()
    #expect(played.ids == lateHop && played.alerts == ["leave_now", "arriving", "next_off"])
    #expect(played.searches.count == 1 && played.guide.proposals == nil)
    // It is not taken away from who waits for it, and they can look for another way.
    let guide = play.run(until: at("16:41:00")).guide
    guard case .wait(let waiting) = guide.screen.instruction else {
        Issue.record("not waiting any more")
        return
    }
    #expect(waiting.ride.departure.instant == at("16:35:00") && waiting.minutes == nil && waiting.givenUp == nil)
    #expect(waiting.otherWays == .nothingFound && guide.loss == nil)
    // Without a signal the guide has to ask. The answer counts for as long as it has waited to ask.
    var unseen = play
    unseen.distort = { position, now in now > at("16:36:00") ? nil : position }
    #expect(unseen.run(until: at("16:41:00")).guide.screen.answers == [.aboard, .stillAtStop])
    unseen.taps = [(at("16:41:00"), .tap(Answer.stillAtStop.tap))]
    #expect(unseen.run(until: at("16:45:00")).guide.screen.answers == [.aboard])

    // Only its vehicle beyond the stop does it.
    play.traveller = Traveller(play.plan, from: play.start).stay(150).walk(0).stay(900)
    let bus = Vehicle(
        id: .init(feed: "", vehicle: "1"), coordinate: play.plan.trips[0].calls[play.plan.track(1).board + 3].stop.coordinate,
        run: play.plan.trips[0].run, measuredAt: at("16:39:30"))
    play.answer = { [plan = play.plan] now in (plan.trips, now < bus.measuredAt ? [] : [bus]) }
    let gone = play.run(until: at("16:41:00"))
    #expect(gone.alerts.last == "gone" && gone.guide.loss == .missed)
    #expect(gone.first("gone")!.text == "Il bus 1 delle 16:35 risulta passato. Cerco un altro percorso")

    // Who cannot be there in time hears that the journey does not go on.
    play = try lastBusPlay()
    play.traveller = Traveller(play.plan, from: play.start).stay(420).walk(0).stay(60)
    let missed = play.run()
    #expect(missed.alerts == ["leave_now", "missed"] && missed.searches.count == 1)
    #expect(missed.first("missed")!.text == "Non prendi il bus 1 delle 16:35. Cerco un altro percorso")

    // Who comes half an hour after it does not wait for it.
    play.start = at("17:00:00")
    play.traveller = Traveller(play.plan, from: play.start).walk(0).stay(900)
    let late = play.run()
    #expect(late.ids == ["missed"] && late.guide.phase == .wait && late.guide.loss == .missed)

    // Until its source says that it is still to come.
    play.answer = { [plan = play.plan] now in ([now < at("17:08:00") ? plan.trips[0] : plan.trips[0].predicted(late: 2400)], []) }
    let comes = play.run(until: at("17:14:30"))
    #expect(comes.alerts == ["missed", "restored", "arriving"] && comes.guide.loss == nil && !comes.guide.isWayNeeded)
}

/// The bus has left without them, and the next one leaves in an hour: a coffee 200 m down its road, and back.
@Test func aCoffeeDownTheRoad() throws {
    var play = try timetablePlay()
    play.traveller = Traveller(play.plan, from: play.start).stay(150).walk(0).stay(400).walk(along: 1, 220).stay(3000)
        .walk(to: play.plan.journey.legs[1].from.coordinate).ride(1, late: 4200).walk(2).stay(60)
    let played = play.run()
    #expect(played.ids == ["leave_now", "at_stop", "arriving", "gone"] + longHop[2...])
    // Once on the way along the road, and once with the next bus.
    #expect(played.phases.filter { $0.phase == .board }.count == 2)
    let coffee = play.run(until: at("17:00:00")).guide
    guard case .goBack(_, let ride, _, by: _) = coffee.screen.instruction else {
        Issue.record("not away from the stop")
        return
    }
    #expect(ride.departure.instant == at("17:45:00") && coffee.givenUp == nil)
}

@Test func aMissedStop() throws {
    let plan = try Plan(named: "rovereto-marco-1")
    let (stops, alight) = (plan.trips[0].calls.map(\.stop), try #require(plan.journey.legs[1].ride).alight)
    var play = Play(plan, from: at("16:28:00")) { $0.stay(80).walk(0).ride(1, stopsMore: 2) }
    let found = Journey(legs: [plan.journey.legs[2]]).moved(byLater: 4200)
    play.find = { _ in [found] }
    let played = play.run()
    #expect(played.ids.suffix(2) == ["off_here", "passed"])
    // The next one is some metres away: too late to press the button.
    #expect(played.first("passed")!.text == "Hai passato la tua fermata. Scendi a \(stops[alight + 2].name)")
    #expect(played.guide.loss?.isPassed == true && played.guide.proposals == [found])
    // The backend starts from the vehicle.
    #expect(played.searches.last?.onBoard == .init(run: plan.trips[0].run, nextStop: alight + 2))

    // Who stays on board hears of each stop only on the screen, with one search for each.
    play = Play(plan, from: at("16:28:00")) { $0.stay(80).walk(0).ride(1, stopsMore: 3) }
    play.find = { request in
        guard let next = request.onBoard?.nextStop else { return [] }
        // Off there, and back on foot. It stays until the vehicle is past that stop.
        var ride = plan.journey.legs[1]
        ride.change { ($0.board, $0.alight) = (next - 1, next) }
        return [Journey(legs: [ride] + found.legs)]
    }
    var alerts: Set<Message> = []
    let further = play.run { if $0.loss != nil, let alert = $0.alert { alerts.insert(alert) } }
    #expect(further.ids.filter { $0 == "passed" }.count == 1)
    let named = further.searches.compactMap { $0.onBoard?.nextStop }
    #expect(named.count > 1 && named == Array(Set(named)).sorted())
    // The lock screen always has the next one.
    #expect(alerts.count == named.count && alerts.allSatisfy { $0.id == "passed" })
}

/// As told: off at the next stop, and on foot from there.
@Test func theWayBackFromAStopTooFar() throws {
    let plan = try Plan(named: "rovereto-marco-1")
    let track = plan.track(1)
    let end = plan.journey.legs[2].to.coordinate
    var play = Play(plan, from: at("16:28:00")) { $0.stay(80).walk(0).ride(1, stopsMore: 2).walk(to: end).stay(60) }
    let missed = longHop[1..<longHop.count - 1] + ["passed"]
    let played = play.run()
    #expect(played.ids == missed + ["arrived"])
    // Only what is much faster than on foot is worth a proposal.
    let passed = try #require(played.first("passed")).at
    let walk = try #require(played.phases.last { $0.phase == .walk }).at
    let onFoot = play.run(until: walk + 5).guide
    #expect(walk > passed && onFoot.loss == nil && onFoot.alert == nil && !onFoot.isWayNeeded)
    #expect(onFoot.screen.answers == [.stillAboard])

    // On foot to the stop, and back with a bus on the same road.
    var back = Traveller(plan, from: play.start).stay(80).walk(0).ride(1, stopsMore: 2)
        .walk(to: track.stops[track.alight + 1].coordinate).stay(60)
    let from = track.path.nearest(to: back.position(at: back.now)).along
    for along in stride(from: from, to: track.alightAlong, by: -40) {
        back = back.walk(to: track.path.point(at: along)!, speed: 9)
    }
    play.traveller = back
    #expect(play.run().ids == missed + ["arrived"])

    // Still on board, in a jam that looks like a walk: once the bus goes on, the alert is there again with the next stop.
    play.traveller = Traveller(plan, from: play.start).stay(80).walk(0)
        .ride(1, stopsMore: 3, jam: (hop: track.alight - track.board + 1, metres: 90))
    let jam = play.run()
    #expect(jam.ids == missed + ["passed"] && jam.guide.loss?.isPassed == true)
}

/// The bus is told not to go as far as the stop of the traveller, while they are on it.
@Test func aSkippedExit() throws {
    let plan = try Plan(named: "mestre-venezia-4l")
    let (calls, alight) = (plan.trips[0].calls, try #require(plan.journey.legs[1].ride).alight)
    var play = try busPlay(plan) {
        $0.stay(80).walk(0).ride(1).leaving(at: at("17:11:55")).walk(to: plan.journey.legs[2].to.coordinate).stay(60)
    }
    func answer(until end: Date) -> (Date) -> (trips: [Trip], vehicles: [Vehicle])? {
        { now in
            var bus = plan.trips[0].predicted(late: 0)
            if (at("17:01:00")..<end).contains(now) { bus.calls[alight].state = .canceled }
            return ([bus] + plan.trips.dropFirst(), [])
        }
    }
    // One answer can be wrong.
    play.answer = answer(until: at("17:01:30"))
    #expect(!play.run(until: at("17:09:00")).ids.contains("exit_skipped"))

    play.answer = answer(until: .distantFuture)
    let played = play.run()
    #expect(played.ids.drop { $0 != "boarded" } == ["boarded", "exit_skipped", "next_off", "off_here", "arrived"])
    let told = try #require(played.first("exit_skipped"))
    let last = calls[alight - 1].stop.name
    #expect(told.text == "La fermata VENEZIA è soppressa. Scendi a \(last)" && told.at < at("17:02:00"))
    #expect(played.first("next_off")!.text == "Scendi alla prossima: \(last)")
    #expect(played.searches.first?.onBoard?.run == plan.trips[0].run)
    let guide = play.run(until: told.at + 60).guide
    #expect(guide.isWayNeeded && guide.alert?.id == "exit_skipped" && guide.stopsAhead?.stops.last?.name == last)
    #expect(guide.words.title == "Scendi a \(last)" && guide.words.details.contains("La fermata VENEZIA è soppressa."))

    // The next ride leaves from the stop that is skipped: they are not there.
    var change = try Plan(named: "mestre-rialto-4l-boat")
    change.journey.legs.remove(at: 2)
    change.journey.legs[2].from.coordinate = change.journey.legs[1].to.coordinate
    var back = play
    back.plan = change
    back.traveller = Traveller(change, from: play.start).stay(80).walk(0).ride(1).leaving(at: at("17:11:55"))
        .walk(to: change.journey.legs[1].to.coordinate)
    #expect(back.run().phases.first { $0.leg == 2 }?.phase == .walk)

    // Nothing is left where the train stands: only another way helps.
    let further = calls.indices.filter { $0 > 3 }
    play.traveller = Traveller(plan, from: play.start).stay(80).walk(0).ride(1).leaving(at: at("17:00:40")).stay(300)
    play.answer = { now in
        var bus = plan.trips[0].predicted(late: 0)
        if now > at("17:01:00") { for index in further { bus.calls[index].state = .canceled } }
        return ([bus], [])
    }
    let stands = play.run()
    #expect(stands.ids.suffix(2) == ["boarded", "exit_skipped"])
    #expect(stands.guide.loss == .missed && stands.guide.alert?.id == "exit_skipped")
}

@Test func offTheRoute() throws {
    // For two minutes on a road beside the line: it is said, and forgotten when the bus comes back.
    var play = try busPlay()
    play.distort = { position, now in
        var position = position
        if (at("17:03:00")..<at("17:05:00")).contains(now) { position.coordinate.latitude += 0.003 }
        return position
    }
    let played = play.run()
    #expect(played.ids == whole[..<4] + ["off_route"] + whole[4...])
    #expect(played.first("off_route")!.at < at("17:03:40"))
    #expect(played.guide.loss == nil)

    // Down from the bus at the second stop, and into a side street.
    let plan = try Plan(named: "mestre-venezia-4l")
    let stop = plan.trips[0].calls[3].stop.coordinate
    let early = try busPlay(plan) {
        $0.stay(80).walk(0).ride(1).leaving(at: at("17:00:00"))
            .walk(to: Coordinate(latitude: stop.latitude - 0.0012, longitude: stop.longitude + 0.0024))
    }.run()
    #expect(early.guide.phase == .ride && early.guide.loss == .early)
    var guide = early.guide
    _ = guide.take(.tap(.search), at: guide.now)
    #expect(guide.needs.search?.destination == plan.request.destination && guide.needs.search?.onBoard == nil)
}

/// The bus of the other direction, from across the street, for more than a kilometre. Theirs still leaves from its stop.
@Test func theWrongVehicle() throws {
    var play = try timetablePlay()
    let stop = play.plan.journey.legs[1].from.coordinate
    let onIt = Traveller(play.plan, from: play.start).stay(150).walk(0).stay(190).walk(along: 1, -1200, speed: 13)
    play.traveller = onIt.walk(to: stop).ride(1, late: 4200).walk(2).stay(60)
    let back = play.run()
    #expect(back.ids == ["leave_now", "at_stop", "arriving", "off_route", "gone"] + longHop[2...])

    // Still on it, and in the street: "Sono sceso" leads back.
    let led = ["leave_now", "at_stop", "arriving", "off_route", "missed"] + longHop[2...]
    for tap in [onIt.now - 20, onIt.now + 60] {
        play.taps = [(tap, .tap(.gotOff))]
        let guide = play.run(until: onIt.now + 90).guide
        guard case .goBack(let to, let ride, _, let by) = guide.screen.instruction else {
            Issue.record("not on the way back")
            continue
        }
        #expect(to.coordinate == stop && ride.departure.instant == at("17:45:00") && by?.instant == at("17:43:00"))
        #expect(play.run().ids == led)
    }

    // Too far to walk back: another way is looked for. Who comes back all the same takes the next one.
    let far = Traveller(play.plan, from: play.start).stay(150).walk(0).stay(190).walk(along: 1, -2600, speed: 13)
    play.traveller = far.stay(900).walk(to: stop, speed: 6).ride(1, late: 4200).walk(2).stay(60)
    play.taps = [(far.now + 1, .tap(.gotOff))]
    let lost = play.run(until: far.now + 60)
    #expect(lost.guide.loss == .missed && lost.searches.count == 1)
    #expect(play.run().ids == led)
}

@Test func badPositions() throws {
    // Two positions 400 m away every 40 s, one of the cells, and three minutes without any on the bridge.
    var play = try busPlay()
    play.noise = 8
    play.distort = { position, now in
        var position = position
        let second = Int(now.timeIntervalSince1970)
        if second % 40 < 2 {
            position.coordinate.latitude += 0.0036
        } else if second % 60 == 0 {
            position.coordinate.latitude -= 0.02
            position.accuracy = 1500
        } else if (at("17:05:01")..<at("17:08:00")).contains(now) {
            return nil
        }
        return position
    }
    #expect(play.run().ids == whole)

    // The bus crawls for a minute before the last stop: nobody has got off.
    play = try busPlay { $0.stay(80).walk(0).ride(1, jam: (hop: 6, metres: 60)).walk(2).stay(60) }
    let jam = play.run()
    #expect(jam.ids == whole)
    #expect(jam.phases.first { $0.leg == 2 }!.at > jam.first("off_here")!.at + 40)

    // Without a signal the clock goes on, and is not sure of the stop.
    play = try busPlay()
    play.distort = { position, now in now > at("17:02:00") ? nil : position }
    let blind = play.run(until: at("17:14:00"))
    #expect(blind.ids == ["leave_now", "at_stop", "arriving", "boarded", "next_off", "last_stop"])
    #expect(
        blind.first("next_off")!.text == "La tua fermata, VENEZIA, dovrebbe essere tra 2 fermate: controlla il nome")
    #expect(blind.guide.noteTexts == ["Senza segnale: seguo l'orario."])

    // The position is refused: the taps and the clock are enough.
    play.distort = { _, _ in nil }
    play.taps = [
        (at("16:56:00"), .tap(.atStop)), (at("16:58:20"), .tap(.boarded)), (at("17:11:30"), .tap(.gotOff)),
    ]
    let refused = play.run()
    #expect(refused.ids == ["leave_now", "at_stop", "arriving", "boarded", "next_off"])
    #expect(refused.guide.phase == .walk && refused.guide.leg == 2)
}

/// What bad positions have made the guide say is taken back by the good ones.
@Test func badNewsThatIsWrong() throws {
    // Off at the right stop, and for twenty seconds the phone is 200 m further along the road.
    var play = try busPlay { $0.stay(80).walk(0).ride(1).walk(2, speed: 0.8).stay(60) }
    let off = play.run().first("off_here")!.at + 20
    play.distort = { position, now in
        var position = position
        if (off..<off + 20).contains(now) { position.coordinate.latitude -= 0.0018 }
        return position
    }
    let played = play.run()
    #expect(played.ids == whole.dropLast() + ["passed", "arrived"])
    #expect(played.guide.loss == nil)

    // After some seconds without a signal the first positions have the bus where it is only two minutes later.
    play = try busPlay()
    let traveller = play.traveller
    play.distort = { position, now in
        var position = position
        if (at("17:03:00")..<at("17:03:10")).contains(now) { return nil }
        if (at("17:03:10")..<at("17:03:15")).contains(now) {
            (position.coordinate, position.accuracy) = (traveller.position(at: now + 120), 95)
        }
        return position
    }
    #expect(play.run().ids == whole)
}

/// The clock of the phone was twenty minutes ahead, and is set right during the ride.
@Test func aClockThatIsSetBack() throws {
    var play = try timetablePlay()
    play.clockAhead = (at("16:46:00"), 1200)
    play.start = at("16:36:00")
    let played = play.run()
    #expect(played.ids.suffix(3) == ["next_off", "off_here", "arrived"])
    #expect(try #require(played.first("next_off")).at > at("16:53:00"))
}

extension Journey {
    /// The same journey, so many seconds later.
    func moved(byLater seconds: TimeInterval) -> Journey {
        var journey = self
        for index in legs.indices {
            journey.legs[index].departure.best.instant += seconds
            journey.legs[index].arrival.best.instant += seconds
        }
        return journey
    }
}
