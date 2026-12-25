import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

/// The search of the recording, with other options. Its first journey is on foot, a ride, on foot, a ride, on foot, by the
/// timetable.
private let request = JourneyRequest(
    origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369),
    options: JourneyOptions(avoided: [.tram], pace: .slow))

private typealias Answer = Transitmesh_V1_RefreshItineraryResponse

private func openJourney() async throws -> Journey {
    var journey = try await FakeServer(.recorded("journeys")).client.journeys(request).journeys[0]
    try #require(journey.legs.map { $0.ride?.state } == [nil, .timetable, nil, .timetable, nil])
    // The search was an hour before, on whatever day the test runs.
    for index in journey.legs.indices {
        guard case .ride(var ride) = journey.legs[index].kind else { continue }
        ride.knownAt = journey.departure.instant - 3600
        journey.legs[index].kind = .ride(ride)
    }
    return journey
}

extension Journey {
    /// After the recorded answer about its two rides, with a change.
    fileprivate func updated(at now: Date, _ change: (inout Answer) throws -> Void = { _ in }) async throws -> Journey {
        var answer: Answer = try await message(recorded: "refresh")
        try change(&answer)
        if ridesLeft(at: now).count == 1 { answer.rides.removeFirst() }
        // One question for all the rides. The answer has the other departures in any case.
        let news = try await FakeServer(.message(answer)).client.news(of: self, from: request, alternatives: false, at: now)
        return updated(with: try #require(news))
    }
}

extension Transitmesh_V1_RideUpdate {
    /// Real-time data says by how many seconds the vehicle is late: at the first stop, at the next one and so on. The last
    /// number is for all those that follow. A stop that the vehicle has passed keeps the last one that it had.
    fileprivate mutating func delay(by delays: TimeInterval...) throws {
        func late(_ time: String, by seconds: TimeInterval) throws -> String {
            let time = try ServiceTime(rfc3339: time)
            return (time.instant + seconds).formatted(
                Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: time.timeZone))
        }
        state = .live
        (scheduledDeparture, scheduledArrival) = (departure, arrival)
        for index in stops.indices {
            let delay = delays[min(index, delays.count - 1)]
            stops[index].realtimeState = .updated
            stops[index].arrival = try late(stops[index].arrival, by: delay)
            if stops[index].hasDeparture { stops[index].departure = try late(stops[index].departure, by: delay) }
        }
    }

    /// The same, but the data leave out one stop: the answer has the timetable for it.
    fileprivate mutating func delay(by seconds: TimeInterval, butNotAt index: Int) throws {
        let stop = stops[index]
        try delay(by: seconds)
        stops[index] = stop
    }
}

@Test func newsOfAnOpenJourney() async throws {
    let recording: Answer = try await message(recorded: "refresh")
    let journey = try await openJourney()
    let (first, second) = (try #require(journey.legs[1].ride), try #require(journey.legs[3].ride))
    let server = FakeServer(.recorded("refresh"), .message(Answer.with { $0.rides = [recording.rides[1]] }))
    let now = journey.departure.instant - 600
    let updated = journey.updated(
        with: try #require(try await server.client.news(of: journey, from: request, alternatives: true, at: now)))

    var question: Transitmesh_V1_RefreshItineraryRequest = try server.question(0)
    #expect(question.rides.map(\.tripID) == [first.run.trip, second.run.trip])
    #expect(question.rides.map(\.fromIndex) == [UInt32(first.board), UInt32(second.board)])
    #expect(question.rides.map(\.walkAfterS) == [UInt32(journey.legs[2].duration), UInt32(journey.legs[4].duration)])
    // Who leaves now is at the stop ten minutes before the ride.
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == journey.legs[1].departure.best.instant - 600)
    #expect(question.alternatives && question.avoidModes == [.tram] && question.walkSpeedMps == 0.9)
    #expect(question.to == request.destination.wire && !question.hasToPlace)

    // The backend counts in the same way what we count from the times.
    #expect(updated.arrival == (try ServiceTime(rfc3339: recording.arrival)))
    #expect(updated.changes.map(\.spare) == [TimeInterval(recording.rides[1].change.spareS)])
    #expect(updated.legs[1].ride?.knownAt == now && updated.id == journey.id)
    #expect(try JSONDecoder().decode(Journey.self, from: JSONEncoder().encode(updated)) == updated)

    // A ride is over when an answer of an hour after its arrival says so, or of two minutes with real time, and not when
    // nobody has looked for longer. After the last one nothing is left to ask.
    let (arrival, end) = (journey.legs[1].arrival.best.instant, journey.legs[3].arrival.best.instant)
    let planned = try await journey.updated(at: arrival + 3500)
    #expect(planned.ridesLeft(at: arrival + 3700) == [1, 3] && planned.maybeMissedRide == nil)
    #expect(try await planned.updated(at: arrival + 3600).ridesLeft(at: arrival + 3700) == [3])
    var seen = try await journey.updated(at: arrival + 120) { try $0.rides[0].delay(by: 0) }
    _ = try await server.client.news(of: seen, from: request, alternatives: false, at: arrival + 130)
    question = try server.question(1)
    #expect(question.rides.map(\.tripID) == [second.run.trip])
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == journey.legs[2].arrival.best.instant)
    seen = try await seen.updated(at: end + 110) { try $0.rides[1].delay(by: 0) }
    #expect(seen.ridesLeft(at: end + 120) == [3])
    seen = try await seen.updated(at: end + 120) { try $0.rides[1].delay(by: 0) }
    #expect(try await server.client.news(of: seen, from: request, alternatives: false, at: end + 140) == nil)
}

/// A guidance knows better than the clock which rides are left, and whether the traveller is on board.
@Test func newsForAGuidance() async throws {
    let recording: Answer = try await message(recorded: "refresh")
    let journey = try await openJourney()
    let server = FakeServer(.recorded("refresh"), .message(Answer.with { $0.rides = [recording.rides[1]] }))
    let now = journey.legs[1].arrival.best.instant + 8 * 3600
    let aboard = try await server.client.news(
        of: journey, rides: [1, 3], readyAt: nil, from: request, alternatives: false, at: now)
    var question: Transitmesh_V1_RefreshItineraryRequest = try server.question(0)
    #expect(question.rides.count == 2 && question.readyAt.isEmpty && !question.alternatives)
    #expect(aboard.askedAt == now && journey.updated(with: aboard).legs[1].ride?.knownAt == now)

    _ = try await server.client.news(
        of: journey, rides: [3], readyAt: now - 60, from: request, alternatives: true, at: now)
    question = try server.question(1)
    #expect(question.rides.map(\.tripID) == [journey.legs[3].ride?.run.trip] && question.alternatives)
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == now - 60)
}

/// By the timetable the first ride ended long ago, but it can be late: it is asked for with the other one. The backend knows
/// what leaves now for who waits after it.
@Test func newsOfARideThatShouldHaveEnded() async throws {
    var answer: Answer = try await message(recorded: "refresh")
    answer.rides[1].change.verdict = .tight
    let server = FakeServer(.message(answer))
    let planned = try await openJourney()
    let now = planned.legs[1].arrival.best.instant + 600
    let news = try #require(try await server.client.news(of: planned, from: request, alternatives: true, at: now))
    let question: Transitmesh_V1_RefreshItineraryRequest = try server.question(0)
    #expect(question.rides.map(\.tripID) == planned.rides.map { planned.legs[$0].ride?.run.trip })
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == planned.legs[0].arrival.best.instant)
    #expect(server.methods.count == 1 && planned.updated(with: news).changes[0].verdict == .tight)
}

/// A boat that goes round an island: left at one stop, and taken again at a later one. An answer for each of the two rides.
@Test func oneRunForTwoRides() async throws {
    var planned = try await openJourney()
    let run = try #require(planned.legs[1].ride).run
    var again = try #require(planned.legs[3].ride)
    (again.run, again.board, again.alight) = (run, again.board + 100, again.alight + 100)
    planned.legs[3].kind = .ride(again)
    let live = try await planned.updated(at: planned.departure.instant - 300) {
        try $0.rides[0].delay(by: 60)
        try $0.rides[1].delay(by: 120)
        $0.rides[1].change = .with { ($0.spareS, $0.verdict) = (Int32(planned.changes[0].spare + 60), .tight) }
    }
    #expect(live.legs[1].departure.delayMinutes == 1 && live.legs[3].departure.delayMinutes == 2 && live.obstacle == nil)
    #expect(live.legs[1].departure.best.instant == planned.legs[1].departure.best.instant + 60)
    #expect(live.legs[3].ride?.isTightChange == true && live.legs[1].ride?.isTightChange == false)
}

@Test func liveTimesOfAnOpenJourney() async throws {
    let planned = try await openJourney()
    let spare = planned.changes[0].spare
    let start = planned.departure.instant - 300
    let live = try await planned.updated(at: start) {
        try $0.rides[0].delay(by: 60)
        $0.rides[0].stops[0].name = "Platform 4"
        $0.rides[0].stops[0].code = "4"
        for index in $0.rides[0].stops.indices.dropFirst().dropLast() { $0.rides[0].stops[index].realtimeState = .canceled }
        $0.rides[0].alerts = [.with { $0.alertID = "strike" }]
        $0.rides[1].change = .with {
            $0.spareS = Int32(spare - 60)
            $0.verdict = .tight
        }
    }
    #expect(live.legs[1].ride?.isLive(at: start) == true && live.legs[1].departure.delayMinutes == 1)
    let (pass, planPass) = (try #require(live.legs[1].ride?.passes.first), try #require(planned.legs[1].ride?.passes.first))
    #expect(pass.isSkipped && pass.arrival.instant == planPass.arrival.instant + 60)
    // The walks go with the ride, and to its new platform. The second vehicle waits for nobody.
    #expect(live.departure.instant == planned.departure.instant + 60 && live.arrival == planned.arrival)
    #expect(live.legs[0].to.newPlatform?.code == "4" && live.legs[1].from.newPlatform?.code == "4")
    #expect(live.legs[2].departure.best == live.legs[1].arrival.best)
    #expect(live.changes.map(\.spare) == [spare - 60] && live.changes[0].verdict == .tight)
    #expect(live.alerts.map(\.id.alert) == ["strike"])

    // Less than a minute is always tight. Other departures replace those of the plan, none at all does not.
    let hurry = try await planned.updated(at: start) {
        try $0.rides[0].delay(by: spare - 30)
        $0.rides[1].alternatives.removeFirst()
    }
    #expect(hurry.changes.map(\.spare) == [30] && hurry.changes[0].verdict == .tight)
    let others = try #require(planned.legs[3].ride?.alternatives)
    #expect(hurry.legs[3].ride?.alternatives.map(\.run) == others.dropFirst().map(\.run))
    let same = try await hurry.updated(at: start + 30) { $0.rides[1].alternatives = [] }
    #expect(same.legs[3].ride?.alternatives == hurry.legs[3].ride?.alternatives)

    // Its feed does not answer, or has lost the run: the last times are better than the timetable.
    var kept = try await live.updated(at: start + 30) { $0.rides[0].state = .unavailable }
    kept = try await kept.updated(at: start + 90)
    #expect(kept.legs.map(\.arrival) == live.legs.map(\.arrival) && kept.legs[1].from == live.legs[1].from)
    #expect(kept.changes.map(\.spare) == [spare - 60] && kept.changes[0].verdict == .tight)
    #expect(kept.legs[1].ride?.isLive(at: start + 110) == true && kept.legs[1].ride?.isLive(at: start + 130) == false)
    for state in [Transitmesh_V1_RideUpdate.State.unavailable, .scheduled] {
        let old = try await kept.updated(at: start + 130) { $0.rides[0].state = state }
        #expect(old.legs[1].ride?.state == .unanswered(wasLive: true) && old.legs[1].ride?.knownAt == start)
        #expect(old.legs.map(\.arrival) == live.legs.map(\.arrival) && old.changes[0].verdict == .tight)
        let back = try await old.updated(at: start + 160) { try $0.rides[0].delay(by: 0) }
        #expect(back.legs[1].ride?.isLive(at: start + 160) == true && back.legs[1].departure.delayMinutes == 0)
    }

    // Also when the feed loses the run long before it has to leave, and for who looks again only later.
    let predicted = try await planned.updated(at: start - 1800) { try $0.rides[0].delay(by: 300) }
    for time in [start - 1000, planned.legs[1].departure.best.instant + 60] {
        let lost = try await predicted.updated(at: time)
        #expect(lost.legs[1].departure == predicted.legs[1].departure && lost.legs[1].ride?.state == .unanswered(wasLive: true))
    }
    // An early prediction can be wrong: the ride is not over before its planned arrival.
    let early = try await planned.updated(at: start - 1800) { try $0.rides[0].delay(by: -3000) }
    #expect(early.ridesLeft(at: start) == [1, 3])

    // On the way: who has left waits at the stop.
    let left = try await planned.updated(at: planned.departure.instant) { try $0.rides[0].delay(by: 60) }
    #expect(left.departure == planned.departure && left.legs[0].arrival == planned.legs[0].arrival)
    let onBoard = try await left.updated(at: left.legs[1].departure.best.instant + 30) { try $0.rides[0].delay(by: 60, 90) }
    #expect(onBoard.legs[1].departure == left.legs[1].departure)
    #expect(onBoard.legs[1].arrival.best.instant == planned.legs[1].arrival.best.instant + 90)
    // It will not stop where the traveller gets off.
    let passing = try await onBoard.updated(at: left.legs[1].departure.best.instant + 60) {
        $0.rides[0].stops[$0.rides[0].stops.count - 1].realtimeState = .canceled
    }
    #expect(passing.obstacle?.reason == .endSkipped)
}

@Test func aJourneyThatCannotBeMadeAnyMore() async throws {
    let planned = try await openJourney()
    let now = planned.departure.instant - 300
    let tooLate = planned.changes[0].spare + 60
    let cases: [(ride: Int, Journey.Obstacle.Reason, (inout Answer) throws -> Void)] = [
        (3, .missed, { try $0.rides[0].delay(by: tooLate) }),
        (1, .canceled, { $0.rides[0].state = .canceled }),
        (3, .unknown, { $0.rides[1] = .with { $0.state = .unknown } }),
        (3, .startSkipped, { $0.rides[1].stops[0].realtimeState = .canceled }),
        (1, .endSkipped, { $0.rides[0].stops[$0.rides[0].stops.count - 1].realtimeState = .canceled }),
    ]
    for (ride, reason, change) in cases {
        let broken = try await planned.updated(at: now, change)
        #expect(broken.obstacle?.ride == ride && broken.obstacle?.reason == reason)
        #expect(broken.arrival == nil && broken.minutes == nil)
        #expect(broken.changes[0].verdict == (reason == .missed ? .lost : nil))
        // A feed that does not answer does not bring a journey back to life, an answer does.
        let silent = try await broken.updated(at: now + 30) {
            for index in $0.rides.indices { $0.rides[index].state = .unavailable }
        }
        #expect(silent.obstacle == broken.obstacle && silent.arrival == nil)
        #expect(try await broken.updated(at: now + 200) { try $0.rides[0].delay(by: 0) }.arrival == planned.arrival)
    }
    // Instead of the ride that is lost, one that leaves after the traveller is there, and has not left yet.
    let late = try await planned.updated(at: now) { try $0.rides[0].delay(by: tooLate) }
    let next = try #require(late.next(insteadOfRideAt: 3, at: now))
    #expect(next.departure.best > late.legs[2].arrival.best)
    #expect(try #require(late.next(insteadOfRideAt: 3, at: next.departure.best.instant)).departure.best > next.departure.best)
    let others = try #require(planned.legs[3].ride?.alternatives)
    #expect(planned.alternatives(forRideAt: 3, at: now) == others)
    // Without an answer about them they are those of the plan. The first one leaves too early now.
    let waiting = try await planned.updated(at: now) {
        try $0.rides[0].delay(by: others[0].departure.best.instant.timeIntervalSince(planned.legs[2].arrival.best.instant) + 60)
        $0.rides[1].state = .canceled
        $0.rides[1].alternatives = []
    }
    let reachable = waiting.alternatives(forRideAt: 3, at: now)
    #expect(reachable.map(\.run) == others.dropFirst().map(\.run) && reachable.allSatisfy(\.keepsConnections))
    #expect(reachable.contains { $0 == waiting.next(insteadOfRideAt: 3, at: now) })

    // A cancellation or an added run that the answer does not have any more: its feed has taken it back. That counts after two
    // minutes, but not once the run should have left.
    let canceled = try await planned.updated(at: now - 900) { $0.rides[0].state = .canceled }
    let added = try await planned.updated(at: now - 900) { try $0.rides[0].delay(by: 0) }
    for (time, isTakenBack) in [(now - 870, false), (now - 790, false), (now - 770, true), (now + 600, false)] {
        #expect(try await canceled.updated(at: time).obstacle?.reason == (isTakenBack ? nil : .canceled))
        let gone = try await added.updated(at: time) { $0.rides[0] = .with { $0.state = .unknown } }
        #expect(gone.obstacle?.reason == (isTakenBack ? .unknown : nil))
    }

    // Nobody can leave in the past to catch a vehicle that is early.
    let early = try await planned.updated(at: planned.departure.instant - 10) { try $0.rides[0].delay(by: -90) }
    #expect(early.departure.instant == planned.departure.instant - 10 && early.obstacle?.ride == 1)
    // A first ride that moves by some seconds after the traveller has left for it is not lost.
    let left = planned.departure.instant + 10
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -20) }.obstacle == nil)
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -90) }.obstacle?.ride == 1)
}

/// The backend counts the walk to another departure from as far as the traveller has come: what it takes in all is known here.
@Test func otherDeparturesInTime() async throws {
    let planned = try await openJourney()
    let (first, arrival) = (planned.legs[1].departure.best.instant, planned.legs[1].arrival.best.instant)
    let (home, way) = (planned.legs[0].duration, planned.legs[2].duration)
    try #require(way > 60)
    // Its feed loses the first ride before the last question, which knows only when it should have arrived.
    let late = try await planned.updated(at: arrival - 60) { try $0.rides[0].delay(by: 300) }
    let cases: [(Journey, ride: Int, asked: Date, walk: TimeInterval, earliest: Date)] = [
        // From where the first ride ends, to a stop that is nearer or farther than the present one.
        (planned, 3, arrival - 300, way - 30, arrival + way - 30), (planned, 3, arrival - 300, way + 30, arrival + way + 30),
        // On the way, and at the stop: to the present one and to another.
        (planned, 3, arrival + 40, way - 40, arrival + way), (planned, 3, arrival + 40, way + 50, arrival + way + 90),
        (planned, 3, arrival + way + 500, 0, arrival + way + 501), (planned, 3, arrival + way + 500, 90, arrival + way + 590),
        (late, 3, arrival + 40, way - 40, arrival + 300 + way), (late, 3, arrival + 40, way + 50, arrival + 300 + way + 90),
        // From the stop of the first ride: before the traveller leaves for it, on the way, and there.
        (planned, 1, first - home - 300, 90, first - 300 + 90), (planned, 1, first - 20, 90, first + 90),
        (planned, 1, first + 60, 90, first + 150),
    ]
    for (journey, ride, asked, walk, earliest) in cases {
        for (departure, isInTime) in [(earliest - 1, false), (earliest, true)] {
            let asking = try await journey.updated(at: asked) {
                var other = $0.rides[1].alternatives[0]
                (other.walkBeforeS, other.departure) = (UInt32(walk), departure.formatted(.iso8601))
                $0.rides[ride / 2].alternatives = [other]
            }
            #expect(asking.alternatives(forRideAt: ride, at: asked).isEmpty != isInTime)
        }
    }
}

/// The backend looks two hours ahead. What it does not have there does not run any more, and of the rest the plan can know.
@Test func otherDeparturesThatAreGone() async throws {
    let planned = try await openJourney()
    let now = planned.departure.instant - 600
    let end = planned.legs[3].arrival.best.instant + 7200
    var journey = planned
    guard case .ride(var boat) = journey.legs[3].kind else { throw BackendError.notFound }
    var tomorrow = try #require(boat.alternatives.last)
    tomorrow.run.trip = "tomorrow"
    tomorrow.departure.best.instant = end + 60
    boat.alternatives.append(tomorrow)
    journey.legs[3].kind = .ride(boat)

    func others(forRideAt ride: Int = 3, _ change: (inout Answer) throws -> Void) async throws -> [RunID] {
        var answer: Answer = try await message(recorded: "refresh")
        answer.rides[1].alternatives = []
        try change(&answer)
        let news = try await FakeServer(.message(answer)).client.news(of: journey, from: request, alternatives: true, at: now)
        return journey.updated(with: try #require(news)).alternatives(forRideAt: ride, at: now).map(\.run)
    }
    #expect(try await others { _ in } == [tomorrow.run])
    // Also when the boat is canceled itself.
    #expect(try await others { $0.rides[1].state = .canceled } == [tomorrow.run])
    // Nothing is looked for after a ride that nobody can take, or that its feed does not know: they still run.
    for (index, state) in [(0, Transitmesh_V1_RideUpdate.State.canceled), (0, .unknown), (0, .unavailable), (1, .unavailable)] {
        #expect(try await others { $0.rides[index].state = state } == boat.alternatives.map(\.run))
    }
    #expect(try await others { $0.rides[0].stops[0].realtimeState = .canceled } == boat.alternatives.map(\.run))
    // Then the two hours of the bus that cannot be taken count from its own end: the backend has looked for nothing else.
    guard case .ride(var bus) = journey.legs[1].kind else { throw BackendError.notFound }
    var later = tomorrow
    later.departure.best.instant = planned.legs[1].arrival.best.instant + 7201
    bus.alternatives = [later]
    journey.legs[1].kind = .ride(bus)
    for (state, runs) in [(Transitmesh_V1_RideUpdate.State.canceled, [later.run]), (.scheduled, [])] {
        let known = try await others(forRideAt: 1) { ($0.rides[0].state, $0.rides[0].alternatives) = (state, []) }
        #expect(known == runs)
    }
    // Nor for the bus, when they are on it: the two hours count from the end of the boat, and take nothing of the bus away.
    var answer: Answer = try await message(recorded: "refresh")
    for index in answer.rides.indices { answer.rides[index].alternatives = [] }
    let aboard = journey.updated(
        with: try await FakeServer(.message(answer)).client.news(
            of: journey, rides: [1, 3], readyAt: nil, from: request, alternatives: true, at: now))
    #expect(aboard.legs[1].ride?.alternatives == [later] && aboard.legs[3].ride?.alternatives == [tomorrow])
    // Nor when what is there cannot be read.
    #expect(try await others { $0.rides[1].alternatives = [.init()] } == boat.alternatives.map(\.run))
}

/// For a stop that the vehicle has passed the backend keeps the last prediction: it tells whether the traveller is on it.
@Test func aVehicleThatHasLeft() async throws {
    let planned = try await openJourney()
    let (spare, departure) = (planned.changes[0].spare, planned.legs[3].departure.best.instant)
    // The seconds to spare, what they mean until the vehicle has left, and afterwards.
    let cases: [(TimeInterval, before: Journey.Change.Verdict, after: Journey.Change.Verdict)] = [
        (90, .safe, .safe), (30, .tight, .unsure), (-30, .tight, .unsure), (-90, .lost, .lost),
    ]
    for (left, before, after) in cases {
        let early = left - spare
        // The time of a vehicle that has still to come is the one of its last position.
        let coming = try await planned.updated(at: departure + early + 20) { try $0.rides[1].delay(by: early) }
        #expect(coming.changes[0].verdict == before && coming.maybeMissedRide == nil)
        // On the way it gets late. The same for who looks only now, whatever was predicted long ago.
        let onTime = try await planned.updated(at: departure - 900) { try $0.rides[1].delay(by: 0) }
        for journey in [coming, onTime, planned] {
            let gone = try await journey.updated(at: departure + early + 40) {
                try $0.rides[1].delay(by: early, 300)
                // What it costs to miss the vehicle does not matter any more.
                ($0.rides[1].change.spareS, $0.rides[1].change.verdict) = (Int32(left), .tight)
            }
            #expect(gone.changes[0].spare == left && gone.changes[0].verdict == after)
            #expect(gone.maybeMissedRide == (after == .unsure ? 3 : nil))
            #expect(gone.obstacle?.reason == (after == .lost ? .missed : nil))
            #expect(gone.arrival?.instant == (after == .lost ? nil : planned.arrival.map { $0.instant + 300 }))
        }
    }
    // The first ride is no change, but it can be missed too, also when it was by the timetable until now. What comes after a
    // ride that is lost does not matter.
    let first = planned.legs[1].departure.best.instant
    for (delay, maybeMissed, obstacle) in [(0.0, nil, nil), (-30, 1, nil), (-90, nil, 1)] as [(TimeInterval, Int?, Int?)] {
        let opened = try await planned.updated(at: first + 30).updated(at: first + 60) { try $0.rides[0].delay(by: delay) }
        #expect(opened.maybeMissedRide == maybeMissed && opened.obstacle?.ride == obstacle)
        let later = try await opened.updated(at: departure + 60) {
            try $0.rides[0].delay(by: delay, 0)
            try $0.rides[1].delay(by: 30 - spare)
        }
        #expect(later.changes[0].verdict == .unsure && later.maybeMissedRide == (obstacle == nil ? 3 : nil))
    }
    // A feed has lost one of the two runs since the app last looked. The last prediction can be minutes away.
    for index in [0, 1] {
        let old = try await planned.updated(at: departure - 1500) {
            try $0.rides[0].delay(by: index == 0 ? spare - 60 : 0)
            try $0.rides[1].delay(by: index == 0 ? 0 : 60 - spare)
        }
        let gone = try await old.updated(at: departure + 60) { try $0.rides[1 - index].delay(by: 0) }
        #expect(gone.changes[0].spare == 60 && gone.changes[0].verdict == .unsure)
        #expect(gone.legs[1 + 2 * index].ride?.state == .unanswered(wasLive: true))
    }
    // An early one that is gone before the timetable is not still to come.
    var early = try await planned.updated(at: first - 700) { try $0.rides[0].delay(by: -600) }
    early = try await early.updated(at: first - 400)
    #expect(early.legs[1].departure.best.instant == first - 600)
}

/// For a stop that the data of a live run leave out, the answer has the timetable, which knows nothing of a delay.
@Test func aStopWithoutPrediction() async throws {
    let planned = try await openJourney()
    let (spare, departure) = (planned.changes[0].spare, planned.legs[3].departure.best.instant)
    // By the timetable the second vehicle leaves four minutes before the traveller is there. It has real time only when it is
    // on its way, eight minutes late: they can be on it.
    var late = try await planned.updated(at: departure + 60) { try $0.rides[0].delay(by: spare + 240) }
    #expect(late.obstacle?.reason == .missed)
    late = try await late.updated(at: departure + 660) {
        try $0.rides[0].delay(by: spare + 240)
        try $0.rides[1].delay(by: 480, butNotAt: 0)
    }
    #expect(late.changes[0].spare == -240 && late.maybeMissedRide == 3 && late.obstacle == nil)
    #expect(late.arrival?.instant == planned.arrival.map { $0.instant + 480 })
    #expect(late.legs[3].ride?.departureKnownAt == .distantPast)
    // The same when nobody has ever said when the first one arrived.
    let arrived = try await planned.updated(at: departure + 60) {
        try $0.rides[0].delay(by: 400, butNotAt: $0.rides[0].stops.count - 1)
        try $0.rides[1].delay(by: 0)
    }
    #expect(arrived.changes[0].spare == spare && arrived.maybeMissedRide == 3)

    // Until the timetable has gone by it is the best time that there is, also after a prediction: the vehicle has not left, and
    // is on time at the next stops.
    for delay in [360.0, -600] {
        var coming = try await planned.updated(at: departure - 1000) { try $0.rides[1].delay(by: delay) }
        for time in [departure - 970, departure - 10] {
            coming = try await coming.updated(at: time) { try $0.rides[1].delay(by: 0, butNotAt: 0) }
            #expect(coming.legs[3].departure.best == planned.legs[3].departure.best)
            #expect(coming.changes[0].spare == spare && coming.changes[0].verdict == .safe)
        }
    }
}

/// A run can end where it starts, or come back along the same road: long before the traveller gets on, the vehicle can be on
/// the line of the ride, and name its last stop.
@Test func theVehicleOfARide() async throws {
    var journey = try await openJourney()
    let leg = journey.legs[1]
    let (departure, path) = (leg.departure.best.instant, leg.path)
    var motion: VehicleMotion?
    let seen = [(-780.0, path[path.count - 1], false), (-750, path[path.count / 2], false), (60, path[path.count / 2], true)]
    for (time, point, isOnBoard) in seen {
        journey = try await journey.updated(at: departure + time) {
            try $0.rides[0].delay(by: 0)
            let last = $0.rides[0].stops[$0.rides[0].stops.count - 1].stopID
            $0.rides[0].vehicle = .with {
                ($0.stopID, $0.lat, $0.lon) = (last, point.latitude, point.longitude)
                $0.measuredAt = (departure + time - 30).formatted(.iso8601)
            }
        }
        motion = await journey.legs[1].motion(after: motion, at: departure + time)
        #expect(journey.legs[1].ride?.isGone == isOnBoard)
        let next = motion?.nextStop(at: departure + time + 60)
        #expect(isOnBoard ? next.map { $0 > 0 && $0 < leg.stops.count } == true : next == nil)
        #expect(try #require(motion).place(at: departure + time + 60).coordinate.distance(to: point) < 30)
    }
    // The map keeps it while an answer has none.
    let vehicle = try #require(journey.legs[1].ride?.vehicle)
    #expect(vehicle.measuredAt == departure + 30)
    #expect(try await journey.updated(at: departure + 90) { $0.rides[0].state = .canceled }.legs[1].ride?.vehicle == vehicle)
}

/// Planned at home, then opened again on the way: what was known of the rides is older than what has happened.
@Test func aJourneyOpenedAgainOnTheWay() async throws {
    let planned = try await openJourney()
    let seen = try await planned.updated(at: planned.departure.instant - 600)
    let (arrival, departure) = (planned.legs[1].arrival.best.instant, planned.legs[3].departure.best.instant)
    // With this the traveller is at the second stop ten minutes after the timetable of the second ride.
    let delay = planned.changes[0].spare + 600

    // An early vehicle that loses its advance: it is not there when it should have been, and is asked for again.
    var early = try await seen.updated(at: arrival - 500) { try $0.rides[0].delay(by: 0, -300) }
    for time in [arrival - 290, arrival - 150] {
        early = try await early.updated(at: time) { try $0.rides[0].delay(by: 0, -60) }
        #expect(early.legs[1].arrival.best.instant == arrival - 60 && early.ridesLeft(at: time) == [1, 3])
    }

    // By the timetable the first ride is over, but the traveller is still on board, and the second one will be lost.
    // First its feed does not answer, then it has lost the run. Then the phone stays in the pocket for some minutes.
    var late = try await seen.updated(at: arrival + 30) { $0.rides[0].state = .unavailable }
    late = try await late.updated(at: arrival + 180)
    late = try await late.updated(at: arrival + 400) { try $0.rides[0].delay(by: 30, delay) }
    #expect(late.legs[1].arrival.best.instant == arrival + delay)
    #expect(late.arrival == nil && late.obstacle?.ride == 3 && late.obstacle?.reason == .missed)
    // When it has arrived its feed loses the run, and the answer has only the timetable. The prediction was better.
    let arrived = try await late.updated(at: departure + 700) { try $0.rides[1].delay(by: 660) }
    #expect(arrived.legs[1].departure == late.legs[1].departure && arrived.legs[1].arrival == late.legs[1].arrival)
    #expect(arrived.changes[0].spare == 60 && arrived.changes[0].verdict == .unsure)
    // It is late too. Opened while its feed has dropped the run: it has not left when the timetable says.
    let predicted = try await late.updated(at: departure + delay - 300) { try $0.rides[1].delay(by: delay + 300) }
    #expect(predicted.changes[0].verdict == .safe)
    #expect(try await predicted.updated(at: departure + delay + 60).changes[0].verdict == .safe)

    // Opened on board while the feed has lost a run that is 25 minutes late: the timetable says that it arrived long ago.
    let gap = try await planned.updated(at: arrival + 920)
    #expect(gap.obstacle == nil)
    let back = try await gap.updated(at: arrival + 950) { try $0.rides[0].delay(by: 1500) }
    #expect(back.legs[1].arrival.best.instant == arrival + 1500 && back.obstacle?.reason == .missed)

    // A run that disappears after it has left did take place.
    let ended = try await seen.updated(at: arrival - 60) { try $0.rides[0].delay(by: 0) }
        .updated(at: arrival + 90) { $0.rides[0] = .with { $0.state = .unknown } }
    #expect(ended.obstacle == nil && ended.arrival == planned.arrival)
    // So does one that is late, and had to leave already.
    let coming = try await planned.updated(at: departure - 60) { try $0.rides[1].delay(by: 600) }
        .updated(at: departure + 100) { $0.rides[1] = .with { $0.state = .unknown } }
    #expect(coming.obstacle == nil && coming.arrival?.instant == planned.arrival.map { $0.instant + 600 })
    // One that was canceled before it left did not, however late the traveller hears of it.
    var canceled = try await seen.updated(at: arrival + 30) { $0.rides[0].state = .unavailable }
    for time in [arrival + 90, arrival + 230] {
        canceled = try await canceled.updated(at: time) { $0.rides[0].state = .canceled }
    }
    #expect(canceled.obstacle?.ride == 1 && canceled.obstacle?.reason == .canceled)
    #expect(canceled.ridesLeft(at: arrival + 900) == [1, 3])
}

/// In the two nights when the clocks change, at 01:00 UTC.
@Test func aJourneyOverTheChangeOfTheHour() async throws {
    let planned = try await openJourney()
    for (day, before, after) in [("2026-03-29", 3600, 7200), ("2026-10-25", 7200, 3600)] {
        let change = try ServiceTime(rfc3339: "\(day)T01:00:00Z").instant
        var journey = Journey(legs: Array(planned.legs[..<2]))
        let departure = ServiceTime(instant: change + 300, offset: after)
        journey.legs[1].departure = RunTime(best: departure)
        journey.legs[1].arrival = RunTime(best: ServiceTime(instant: change + 900, offset: after))
        journey.legs[0].departure.best = ServiceTime(instant: change - 300, offset: before)
        journey.legs[0].arrival.best = departure
        // The walk is made again from the ride, which leaves after the change.
        let news = JourneyNews(rides: [:], askedAt: change - 900, hasAlternatives: false)
        #expect(journey.updated(with: news).legs[0] == journey.legs[0])
        // Who only walks leaves now.
        let moved = try #require(Journey(legs: [journey.legs[0]]).moved(to: change + 300))
        #expect(moved.departure == departure && moved.arrival?.offset == after)
        // What does not move keeps the clock of its stop.
        journey.legs[0].arrival.best.offset = 0
        #expect(journey.updated(with: news).legs[0] == journey.legs[0])
    }
}
