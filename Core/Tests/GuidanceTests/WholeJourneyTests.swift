import Domain
import Foundation
import Testing

@testable import Guidance

/// On 23 December 2026, in Italy.
func at(_ time: String, day: Int = 23) -> Date { try! Date("2026-12-\(day)T\(time)+01:00", strategy: .iso8601) }

/// What a journey says. The last hop of the 4L is short: its alert comes a stop earlier, and again at the last one.
let longHop = ["leave_now", "at_stop", "arriving", "boarded", "next_off", "off_here", "arrived"]
let whole = ["leave_now", "at_stop", "arriving", "boarded", "next_off", "last_stop", "off_here", "arrived"]
/// With a vehicle that is some minutes late, as only the phone knows.
let lateHop = longHop.replacing(["boarded"], with: ["boarded", "new_arrival"])

/// Who leaves for the 4L when it is time, and gets off where the plan says.
func busPlay(
    _ plan: Plan? = nil, from start: String = "16:49:00",
    _ way: (Traveller) -> Traveller = { $0.stay(80).walk(0).ride(1).walk(2).stay(60) }
) throws -> Play {
    Play(try plan ?? Plan(named: "mestre-venezia-4l"), from: at(start), way)
}

func timetablePlay(late: Double = 0) throws -> Play {
    Play(try Plan(named: "rovereto-marco-1"), from: at("16:28:00")) {
        $0.stay(150).walk(0).ride(1, late: late).walk(2).stay(60)
    }
}

@Test func aBusFromDoorToDoor() throws {
    var play = try busPlay()
    let played = play.run()
    #expect(played.ids == whole)
    #expect(
        played.messages.map(\.message.sentence) == [
            "Parti ora per il bus 4L delle 16:58",
            "Gira a destra, poi subito leggermente a sinistra, poi leggermente a destra",
            "Tra 30 m gira a sinistra e attraversa Via Antonio Olivi",
            "Tra 30 m gira a destra in Corso del Popolo",
            "Sei alla fermata Corso del Popolo Mestrina. Aspetta il bus 4L per VENEZIA",
            "Il bus 4L sta arrivando",
            "Sei a bordo del bus 4L. Scendi a VENEZIA, tra 7 fermate",
            "Scendi tra 2 fermate: VENEZIA",
            "Scendi alla prossima: VENEZIA",
            "Scendi qui: VENEZIA. Poi dopo 40 m gira a sinistra e attraversa la strada al semaforo",
            "Attraversa la strada al semaforo, poi subito a sinistra",
            "Sei arrivato",
        ])
    #expect(played.alerts == ["leave_now", "arriving", "next_off", "last_stop"])
    #expect(played.phases.map(\.phase).filter { $0 != .board } == [.ready, .walk, .wait, .ride, .off, .walk, .done])
    // Two minutes to spare at the stop.
    #expect(played.first("leave_now")!.at == at("16:50:15"))
    #expect((at("16:58:01")...at("16:59:00")).contains(played.first("boarded")!.at))
    // Not at Righi, before the six minutes of the bridge, but before the short hop to the last stop.
    #expect(played.first("next_off")!.at > at("17:08:30"))
    #expect(played.first("off_here")!.at >= played.first("next_off")!.at + 30)

    // The system stops the app at any moment: nothing is lost, and nothing is said again.
    play.restarts = 37
    let restarted = play.run()
    #expect(restarted.messages.map(\.at) == played.messages.map(\.at))
    #expect(restarted.messages.map(\.message) == played.messages.map(\.message))
    #expect(restarted.guide == played.guide)
}

/// The same bus between two stops that the traveller chose: the walks are of 0 metres.
private func betweenStops() throws -> Plan {
    var plan = try Plan(named: "mestre-venezia-4l")
    let ride = plan.journey.legs[1]
    for (index, stop, time) in [(0, ride.from, ride.departure), (2, ride.to, ride.arrival)] {
        plan.journey.legs[index].from.coordinate = stop.coordinate
        plan.journey.legs[index].to.coordinate = stop.coordinate
        (plan.journey.legs[index].departure, plan.journey.legs[index].arrival) = (time, time)
        (plan.journey.legs[index].distance, plan.journey.legs[index].path) = (0, [stop.coordinate, stop.coordinate])
        plan.journey.legs[index].kind = .walk([])
    }
    return plan
}

@Test func fromAStopToAStop() throws {
    let plan = try betweenStops()
    let told = Array(whole.dropFirst())
    #expect(try busPlay(plan, from: "16:54:00") { $0.stay(240).ride(1).stay(60) }.run().ids == told)

    // Nobody stays at the stop, and the phone can come out of the pocket when they are away from it.
    let away = Coordinate(latitude: 45.44, longitude: 12.319)
    var play = try busPlay(plan, from: "16:54:00") { $0.stay(240).ride(1).walk(to: away).stay(240) }
    #expect(play.run().ids == told)
    play.pauses = [at("17:10:00")..<at("17:16:00")]
    #expect(play.run().ids.suffix(2) == ["next_off", "arrived"])

    // By the clock they are off, but the bus is late.
    play = try busPlay(plan, from: "16:54:00") { $0.stay(240).ride(1, late: 300).stay(60) }
    play.pauses = [at("17:00:00")..<at("17:13:30")]
    play.distort = { position, now in
        var position = position
        if (at("17:13:30")..<at("17:14:15")).contains(now) { position.accuracy = 1200 }
        return position
    }
    #expect(play.run().ids == ["at_stop", "arriving", "new_arrival", "next_off", "last_stop", "off_here", "arrived"])
}

/// The plan knows no walk to the stop, but the guide sees where the traveller is.
@Test func whenToLeaveForAChosenStop() throws {
    let bus = try Plan(named: "mestre-venezia-4l")
    var play = try busPlay(betweenStops())
    play.traveller = Traveller(bus, from: play.start).stay(100).walk(0).ride(1).stay(60)
    play.find = { _ in [bus.journey] }
    #expect(play.run().ids == ["leave_now", "rerouted"] + whole.dropFirst())
    let line = play.run(until: at("16:49:30")).guide.words.line
    #expect(line.hasSuffix("Il bus 4L passa alle 16:58, la fermata è a 6 min a piedi."))

    // From another town nobody comes on foot.
    play.distort = { position, _ in
        Position(coordinate: Coordinate(latitude: 45.41, longitude: 11.88), accuracy: 5, measuredAt: position.measuredAt)
    }
    #expect(play.run(until: at("16:55:50")).ids.isEmpty)
}

@Test func oneInstructionAtEachMoment() throws {
    var lines: [Date: String] = [:]
    var (screens, needs): ([Screen], [Needs]) = ([], [])
    var urgent: Set<Guide.Phase> = []
    _ = try busPlay().run {
        if $0.screen.isAlert { urgent.insert($0.phase) }
        lines[$0.now] = $0.words.line
        if $0.phase == .ride, screens.last != $0.screen { screens.append($0.screen) }
        if needs.last != $0.needs { needs.append($0.needs) }
    }
    // Each change wakes the lock screen or asks the backend: not with every second and every position.
    #expect(screens.count < 15 && needs.count < 10)
    #expect(urgent == [.ready, .off])
    #expect(
        lines[at("16:49:05")]
            == "Arrivo alle 17:12 | Parti tra | 1 min | Il bus 4L passa alle 16:58, la fermata è a 6 min a piedi.")
    #expect(
        lines[at("16:53:00")]
            == "Via Mestrina | Gira a destra in Corso del Popolo | tra 170 m | Fermata Corso del Popolo Mestrina a 240 m | Bus 4L tra 5 min, arrivi con 1 min di anticipo"
    )
    #expect(
        lines[at("16:56:00")]
            == "Fermata Corso del Popolo Mestrina | Aspetta | tra 2 min | Passa alle 16:58 | Scendi a VENEZIA, alla 7ª fermata | Dopo: 17:08, 17:18, 17:28"
    )
    #expect(
        lines[at("17:02:00")]
            == "A bordo del bus 4L | Scendi a VENEZIA | tra 5 fermate | Arrivo alla fermata alle 17:11")
    #expect(
        lines[at("17:12:00")]
            == "A bordo del bus 4L | Scendi alla prossima | VENEZIA | Poi cammina 106 m. | Dalla fermata dopo 40 m gira a sinistra e attraversa la strada al semaforo."
    )
}

/// Who sees the page before leaving reads whether it is still worth it, and at the stop the same minutes as on its page.
@Test func theTimeThatIsLeft() throws {
    let play = try busPlay { $0.stay(900) }
    let start = play.plan.journey.legs[0].departure.best.instant
    #expect(Guide.opens(play.plan.journey) == start - 3600)
    // The same legs, but they are not those of who pushes a bicycle.
    var withBicycle = play.plan.journey
    withBicycle.use = .onBoard
    #expect(Guide.opens(withBicycle) == nil)
    func spare(at time: String) throws -> Instruction.Spare? {
        guard case .leave(let leaving) = play.run(until: at(time)).guide.screen.instruction else { return nil }
        return leaving.spare
    }
    // The walk takes 344 s, and the bus leaves at 16:58.
    #expect(try spare(at: "16:49:30") == .early(minutes: 2))
    #expect(try spare(at: "16:51:20") == .justInTime)
    #expect(try spare(at: "16:52:20") == .tooLate)

    let waiting = try busPlay(from: "16:50:00") { $0.walk(0).stay(400) }
    func minutes(at time: String) throws -> Int? {
        guard case .wait(let wait) = waiting.run(until: at(time)).guide.screen.instruction else { throw BackendError.notFound }
        #expect(wait.exit == Exit(stop: play.plan.journey.legs[1].to, stopsLeft: 7) && wait.ride.leg == 1)
        return wait.minutes
    }
    #expect(try minutes(at: "16:56:20") == 1 && minutes(at: "16:57:30") == 0 && minutes(at: "16:58:30") == nil)
    // A two-minute delay across a daylight saving time transition uses the new UTC offset.
    #expect(ServiceTime(web: "2026-03-29T01:59:00+01:00").moved(by: 120) == ServiceTime(web: "2026-03-29T03:01:00+02:00"))
}

/// The 4L as far as the next stop, 330 m away: the alert to get off comes before it is sure that the traveller is on board.
@Test func aRideOfOneStop() throws {
    var plan = try Plan(named: "mestre-venezia-4l")
    let board = try #require(plan.journey.legs[1].ride).board
    let (from, to) = (plan.trips[0].calls[board], plan.trips[0].calls[board + 1])
    (plan.journey.legs[1].to, plan.journey.legs[1].arrival) = (LegEnd(to.stop), to.arrival)
    plan.journey.legs[1].change { ($0.alight, $0.passes) = (board + 1, []) }
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 120).stay(90) }
    var alerts: [(phase: Guide.Phase, alert: Message?)] = []
    func look(_ guide: Guide) {
        if alerts.last.map({ $0.phase != guide.phase || $0.alert != guide.alert }) ?? true {
            alerts.append((guide.phase, guide.alert))
        }
    }
    let played = play.run(look)
    let nextOff = try #require(played.messages.first { $0.message.id == "next_off" }).message
    #expect(played.alerts == ["leave_now", "arriving", "next_off"])
    // It stays on the lock screen until they are off.
    let last = alerts.drop { $0.alert != nextOff }
    #expect(last.map(\.phase) == [.board, .off, .walk])
    #expect(last.map(\.alert) == [nextOff, nextOff, nil])
    #expect(
        alerts.contains { $0.phase == .ready && $0.alert?.id == "leave_now" }
            && !alerts.contains { $0.phase == .walk && $0.alert != nil })

    // The positions go along the road for half a minute and come back, before the bus is there: nobody was on board, and the
    // alert is given again on the bus.
    let start = from.departure.best.instant - 10
    let path = plan.track(1).path
    let along = plan.track(1).boardAlong
    play.distort = { position, now in
        var position = position
        let seconds = now.timeIntervalSince(start)
        if (0..<45).contains(seconds) {
            position.coordinate = path.point(
                at: along + (seconds < 26 ? min(145, seconds * 7) : max(0, 145 - (seconds - 26) * 8)))!
        }
        return position
    }
    alerts = []
    let again = play.run(look)
    #expect(again.alerts == ["leave_now", "arriving", "next_off", "next_off"])
    #expect(alerts.contains { $0.phase == .wait && $0.alert == nil })
}

/// The boat is little faster than a walker.
@Test func aChangeFromBusToBoat() throws {
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    let play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(2).ride(3).walk(4).stay(60) }
    let played = play.run()
    #expect(played.ids == whole.dropLast() + ["at_stop", "arriving", "boarded", "next_off", "off_here", "arrived"])
    #expect(
        played.messages.last { $0.message.id == "at_stop" }?.message.sentence
            == "Sei alla fermata Ferrovia \"B\". Aspetta il battello 2 per Rialto \"D\"")

    // Off a stop too early, as they say, and at the pier for the next boat all the same.
    let stop = plan.trips[0].calls[plan.track(1).alight - 1]
    var early = try busPlay(plan) { $0.stay(80).walk(0).ride(1).leaving(at: stop.departure.best.instant + 20) }
    early.traveller = early.traveller.walk(to: plan.journey.legs[3].from.coordinate).ride(3, late: 720).walk(4).stay(60)
    early.taps = [(stop.departure.best.instant + 40, .tap(.gotOff))]
    #expect(early.run().ids.suffix(6) == ["at_stop", "arriving", "boarded", "next_off", "off_here", "arrived"])

    // Who walks along the canal is not on it.
    var walk = plan
    walk.journey.legs.removeFirst(2)
    var beside = try busPlay(walk, from: "17:08:00") { $0.walk(0).walk(along: 1, 600, speed: 1.4) }
    (beside.every, beside.noise) = (3, 8)
    #expect(!beside.run().ids.contains("boarded"))
}

@Test func aBusWithoutRealTimeData() throws {
    let planned = try timetablePlay().run()
    #expect(planned.ids == longHop)
    #expect(planned.first("arriving")!.at == at("16:34:00"))
    #expect(planned.first("next_off")!.text == "Scendi alla prossima: Marco Centro")

    let late = try timetablePlay(late: 240).run()
    #expect(late.ids == lateHop && late.alerts == planned.alerts)
    #expect(late.first("new_arrival")!.text == "Ora arrivi alle 17:00")
    #expect(late.first("boarded")!.at <= at("16:40:00"))

    // Given up after five minutes, it is the planned one again when it comes after seven.
    let play = try timetablePlay(late: 420)
    let veryLate = play.run()
    #expect(veryLate.ids == ["leave_now", "at_stop", "arriving", "gone"] + lateHop[3...])
    #expect(veryLate.first("gone")! == (at("16:40:00"), "Il bus 1 delle 16:35 doveva già passare. Il prossimo passa alle 17:45"))
    #expect(veryLate.first("boarded")!.text == "Sei a bordo del bus 1. Scendi a Marco Centro, tra 17 fermate")
    // Until then the screen says that it can still come, and a moment later who is not on it can say so.
    guard case .wait(let waiting) = play.run(until: at("16:41:00")).guide.screen.instruction else {
        Issue.record("not waiting any more")
        return
    }
    #expect(waiting.givenUp?.ride.departure.instant == at("16:35:00") && waiting.givenUp?.wasSeen == false)
    #expect(play.run(until: veryLate.first("boarded")!.at).guide.screen.answers == [.gotOff, .stillAtStop])
    // The position on the line says when it arrives.
    let arrival = play.run(until: at("16:50:00")).guide.arrival(of: 1)
    #expect((at("17:01:00")...at("17:04:00")).contains(arrival))
}

/// Even without a prediction from the operator, a delay measured on board changes the earliest way home.
@Test func theVisitBeginsAtTheDoor() throws {
    var play = try timetablePlay(late: 240)
    play.restarts = 37
    let plan = play.plan
    func leaving(_ time: Date) -> Journey {
        var journey = plan.journey
        let shift = time.timeIntervalSince(journey.departure.instant)
        for i in journey.legs.indices {
            journey.legs[i].departure.best.instant += shift
            journey.legs[i].arrival.best.instant += shift
        }
        return journey
    }
    let first = leaving(at("19:27:00"))
    let later = leaving(at("19:45:00"))
    var visit = try #require(
        Visit(outbound: plan.journey, from: plan.request, minimumMinutes: 150, returns: [first, later]))
    #expect(visit.choices.first == first)
    let riding = play.run(until: at("16:50:00")).guide
    visit.arrival.instant = try #require(riding.visitArrival)
    #expect(visit.choices == [later])
    let played = play.run()
    let atDoor = try #require(played.first("arrived")?.at)
    #expect(played.guide.now > atDoor)
    #expect(played.guide.visitArrival == atDoor)
    visit.arrival.instant = atDoor
    #expect(visit.request(at: played.guide.now).time == .departure(atDoor + 9000))
    #expect(visit.choices == [later])
}

@Test func aTrain() throws {
    let plan = try Plan(named: "trento-rovereto-train")
    func play(_ plan: Plan, _ way: (Traveller) -> Traveller) -> Play { Play(plan, from: at("09:20:00", day: 24), way) }

    // Some feeds draw the railway with a few points, kilometres away from it.
    var sketched = plan
    let sketch = [(46.0724, 11.11895), (46.00744, 11.12532), (45.93701, 11.09508), (45.89097, 11.03353)]
        .map { Coordinate(latitude: $0.0, longitude: $0.1) }
    let calls = plan.trips[0].calls
    sketched.journey.legs[1].path = sketch
    sketched.trips[0].path = [calls[0].stop.coordinate] + sketch + [calls[4].stop.coordinate]
    let onSketch = play(sketched) { $0.stay(150).walk(0).ride(1).walk(2).stay(60) }.run()
    #expect(onSketch.ids == longHop)
    #expect(onSketch.first("boarded")!.at < at("09:38:00", day: 24))
    #expect(onSketch.first("off_here")!.at > onSketch.first("next_off")!.at + 60)

    // The whole platform is the station, also for who waits far from its point.
    #expect(play(plan) { $0.stay(150).walk(0).walk(along: 1, 150).ride(1).walk(2).stay(60) }.run().ids == longHop)
    let missed = play(plan) { $0.stay(150).walk(0).walk(along: 1, 150).stay(900) }.run()
    #expect(missed.first("gone")!.at == at("09:42:00", day: 24))
}

/// Two feeds have a part each of the same train: the plan has two rides, and the traveller one.
@Test func aTrainThatGoesOnAsAnotherTrip() throws {
    let (plan, parts) = try trainOfTwoTrips()
    let play = Play(plan, from: at("09:20:00", day: 24)) { $0.stay(150).walk(0).ride(1).ride(2).walk(3).stay(60) }
    let told = ["leave_now", "at_stop", "arriving", "boarded", "stay_on", "next_off", "off_here", "arrived"]
    let played = play.run()
    #expect(played.ids == told)
    #expect(played.first("boarded")!.text == "Sei a bordo del treno REG 16667. Scendi a Rovereto, tra 2 fermate")
    #expect(played.first("stay_on")!.text == "Resta a bordo: il treno prosegue per Rovereto")
    #expect(play.run(until: played.first("boarded")!.at).guide.words.title == "Scendi a Rovereto")

    // Late, as only the phone knows. On the first part already each time of the last stop says it, and none twice.
    let late = Play(plan, from: play.start) {
        $0.stay(150).walk(0).ride(1, late: 300).ride(2, late: 300).walk(3).stay(60)
    }
    let delayed = late.run()
    #expect(delayed.ids == told.replacing(["boarded"], with: ["boarded", "new_arrival"]))
    let first = late.run(until: delayed.first("boarded")!.at + 60).guide
    guard case .ride(let riding) = first.screen.instruction, let last = first.stopsAhead?.stops.last else {
        Issue.record("not on board")
        return
    }
    #expect(first.leg == 1 && last.name == "Rovereto" && [riding.arrival.clock, last.time.clock] == ["09:56", "09:56"])

    // A search from on board finds the other trip: nobody gets off between the two either.
    var search = play
    search.plan.journey.legs.remove(at: 2)
    search.find = { _ in
        var first = parts[1]
        first.departure = RunTime(best: ServiceTime(instant: at("09:41:00", day: 24), offset: 3600))
        return [Journey(legs: [first, plan.journey.legs[3]])]
    }
    search.taps = [(at("09:41:00", day: 24), .tap(.search))]
    let found = search.run(until: at("09:41:03", day: 24)).guide
    let journey = try #require(found.proposals?.first)
    #expect(found.exit(for: journey)?.name == "Rovereto")
    search.taps.append((at("09:41:05", day: 24), .choose(journey)))
    let chosen = search.run()
    #expect(chosen.ids == told)
    // Until there the ride under way goes on.
    #expect(chosen.guide.journey.legs.map(\.to.name) == [parts[0].to.name, "Rovereto", "Destination"])
}

/// One trip as far as the stop between the two of the plan, and another one from there.
private func trainOfTwoTrips() throws -> (plan: Plan, parts: [Leg]) {
    var plan = try Plan(named: "trento-rovereto-train")
    let (whole, ride, track) = (plan.trips[0], plan.journey.legs[1], plan.track(1))
    plan.trips = []
    var parts: [Leg] = []
    for (id, first, last, board, alight) in [("north", 0, 2, 1, 2), ("south", 2, 4, 2, 3)] {
        var trip = whole
        trip.run.trip = id
        trip.calls = Array(whole.calls[first...last])
        let range = track.stops[first].along...track.stops[last].along
        trip.path =
            [track.path.point(at: range.lowerBound)!]
            + zip(track.path.points, track.path.alongs).filter { range.contains($0.1) }.map(\.0)
            + [track.path.point(at: range.upperBound)!]
        plan.trips.append(trip)

        var leg = ride
        (leg.departure, leg.arrival) = (whole.calls[board].departure, whole.calls[alight].arrival)
        (leg.from, leg.to) = (LegEnd(whole.calls[board].stop), LegEnd(whole.calls[alight].stop))
        leg.path = trip.path
        leg.change {
            $0.run = trip.run
            ($0.board, $0.alight, $0.passes, $0.alternatives) = (board - first, alight - first, [], [])
        }
        parts.append(leg)
    }
    plan.journey.legs.replaceSubrange(1...1, with: parts)
    return (plan, parts)
}

extension LegEnd {
    init(_ stop: Stop) { self.init(kind: .stop(stop.id), name: stop.name, coordinate: stop.coordinate) }
}

@Test func anotherLineOnTheSameRoad() throws {
    // To Piazzale Roma and back on the same road: the way there is not the way back.
    var plan = try Plan(named: "mestre-venezia-4l")
    let trip = plan.trips[0]
    let end = trip.calls.last!.arrival.best.instant
    let back = trip.calls.dropLast().reversed().map { call in
        var call = call
        call.stop.id.stop += " back"
        (call.arrival.best.instant, call.departure.best.instant) = (
            end + end.timeIntervalSince(call.departure.best.instant), end + end.timeIntervalSince(call.arrival.best.instant)
        )
        return call
    }
    plan.trips[0].calls += back
    plan.trips[0].path += trip.path.reversed()
    var play = try busPlay(plan)
    play.every = 5
    #expect(play.run().ids == whole)
}
