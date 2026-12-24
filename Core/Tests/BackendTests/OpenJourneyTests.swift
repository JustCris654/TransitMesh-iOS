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
        (ride.departureKnownAt, ride.arrivalKnownAt) = (ride.knownAt, ride.knownAt)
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
        let news = try await FakeServer(.message(answer)).client.news(of: self, from: request, alternatives: true, at: now)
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

    /// The vehicle has passed the two ends, and the answer has only their timetable.
    fileprivate mutating func delayBetweenEnds(by seconds: TimeInterval) throws {
        let ends = (stops[0], stops[stops.count - 1])
        try delay(by: seconds)
        (stops[0], stops[stops.count - 1]) = ends
    }

    fileprivate mutating func vehicle(at stop: String?, _ time: Date) {
        vehicle.measuredAt = time.formatted(.iso8601)
        if let stop { vehicle.stopID = stop }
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

    // The backend counts in the same way what we count from the times.
    #expect(updated.arrival == (try ServiceTime(rfc3339: recording.arrival)))
    #expect(updated.changes.map(\.spare) == [TimeInterval(recording.rides[1].change.spareS)])
    #expect(updated.legs[1].ride?.knownAt == now && updated.id == journey.id)
    #expect(try JSONDecoder().decode(Journey.self, from: JSONEncoder().encode(updated)) == updated)

    // A ride is over when two answers say so, with two minutes in between, and not when nobody has looked for longer. After
    // the last one nothing is left to ask.
    let (arrival, end) = (journey.legs[1].arrival.best.instant, journey.legs[3].arrival.best.instant)
    var seen = try await journey.updated(at: arrival + 10)
    seen = try await seen.updated(at: arrival + 100)
    #expect(seen.ridesLeft(at: arrival + 900) == [1, 3])
    seen = try await seen.updated(at: arrival + 130)
    _ = try await server.client.news(of: seen, from: request, alternatives: false, at: arrival + 140)
    question = try server.question(1)
    #expect(question.rides.map(\.tripID) == [second.run.trip])
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == journey.legs[2].arrival.best.instant)
    #expect(seen.legs[1].ride?.state == .timetable && seen.maybeMissedRide == nil)
    for time in [end + 10, end + 130] { seen = try await seen.updated(at: time) { try $0.rides[1].delay(by: 0) } }
    #expect(try await server.client.news(of: seen, from: request, alternatives: false, at: end + 140) == nil)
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
    #expect(live.legs[3].ride?.alternativesAfter == live.legs[1].arrival.best.instant)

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

    // Now it is on time to the second at both ends, and the backend calls the ride scheduled for that. It is live all the same.
    let onTime = try await live.updated(at: start + 30) { $0.rides[0].stops[1].realtimeState = .updated }
    #expect(onTime.legs[1].ride?.isLive(at: start + 30) == true && onTime.legs[1].departure == planned.legs[1].departure)

    // Its feed does not answer, or has dropped the run: the last times count for two minutes.
    var kept = try await live.updated(at: start + 30) { $0.rides[0].state = .unavailable }
    kept = try await kept.updated(at: start + 90)
    #expect(kept.legs.map(\.arrival) == live.legs.map(\.arrival) && kept.legs[1].from == live.legs[1].from)
    #expect(kept.changes.map(\.spare) == [spare - 60] && kept.changes[0].verdict == .tight)
    #expect(kept.legs[3].ride?.alternativesAfter == planned.legs[1].arrival.best.instant)
    #expect(kept.legs[1].ride?.isLive(at: start + 110) == true && kept.legs[1].ride?.isLive(at: start + 130) == false)
    let silent = try await kept.updated(at: start + 130) { $0.rides[0].state = .unavailable }
    #expect(silent.legs[1].ride?.state == .unanswered(wasLive: true) && silent.legs[1].ride?.knownAt == start)
    let timetable = try await kept.updated(at: start + 130)
    #expect(timetable.legs[1].ride?.state == .timetable && timetable.legs[1].departure == planned.legs[1].departure)
    #expect(timetable.departure == planned.departure && timetable.changes.map(\.verdict) == planned.changes.map(\.verdict))

    // When the last live times are of a vehicle that was still to come, after its time, the timetable is not true.
    let due = planned.legs[1].departure.best.instant
    let late = try await planned.updated(at: due + 30) { try $0.rides[0].delay(by: 600) }
    var lost = late
    for time in [due + 180, due + 210] {
        lost = try await lost.updated(at: time)
        #expect(lost.legs[1].ride?.state == .unanswered(wasLive: true) && lost.legs[1].departure == late.legs[1].departure)
    }

    // On the way: who has left waits at the stop.
    let left = try await planned.updated(at: due) { try $0.rides[0].delay(by: 60) }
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
        #expect(try await broken.updated(at: now + 200).arrival == planned.arrival)
    }
    // Instead of the ride that is lost, one that leaves after the traveller is there, and has not left yet.
    let late = try await planned.updated(at: now) { try $0.rides[0].delay(by: tooLate) }
    let next = try #require(late.next(insteadOfRideAt: 3, at: now))
    #expect(next.departure.best > late.legs[2].arrival.best)
    #expect(try #require(late.next(insteadOfRideAt: 3, at: next.departure.best.instant)).departure.best > next.departure.best)
    let others = try #require(planned.legs[3].ride?.alternatives)
    #expect(planned.alternatives(forRideAt: 3, at: now) == others)
    // One from a nearer platform can leave before the traveller would be at this one.
    let soon = planned.legs[2].arrival.best.instant - 60
    let nearer = try await planned.updated(at: now) { $0.rides[1].alternatives[0].departure = soon.formatted(.iso8601) }
    #expect(nearer.alternatives(forRideAt: 3, at: now).first?.departure.best.instant == soon)
    // Without an answer about them they are those of the plan. The first one leaves too early now, and nobody has said that
    // the others keep the connections.
    let waiting = try await planned.updated(at: now) {
        try $0.rides[0].delay(by: others[0].departure.best.instant.timeIntervalSince(planned.legs[2].arrival.best.instant) + 60)
        $0.rides[1].state = .canceled
        $0.rides[1].alternatives = []
    }
    let reachable = waiting.alternatives(forRideAt: 3, at: now)
    #expect(reachable.map(\.run) == others.dropFirst().map(\.run) && reachable.allSatisfy { !$0.keepsConnections })
    #expect(reachable.contains { $0 == waiting.next(insteadOfRideAt: 3, at: now) })

    // Nobody can leave in the past to catch a vehicle that is early.
    let early = try await planned.updated(at: planned.departure.instant - 10) { try $0.rides[0].delay(by: -90) }
    #expect(early.departure.instant == planned.departure.instant - 10 && early.obstacle?.ride == 1)
    // A first ride that moves by some seconds after the traveller has left for it is not lost.
    let left = planned.departure.instant + 10
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -20) }.obstacle == nil)
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -90) }.obstacle?.ride == 1)
}

/// For a stop that the vehicle has passed the backend keeps the last prediction: it tells whether the traveller is on it.
@Test func aVehicleThatHasLeft() async throws {
    let planned = try await openJourney()
    let (spare, departure) = (planned.changes[0].spare, planned.legs[3].departure.best.instant)
    // The seconds to spare, what they mean until the vehicle leaves, and afterwards.
    let cases: [(TimeInterval, before: Journey.Change.Verdict, after: Journey.Change.Verdict)] = [
        (90, .safe, .safe), (30, .tight, .unsure), (-30, .lost, .unsure), (-90, .lost, .lost),
    ]
    for (left, before, after) in cases {
        let early = left - spare
        let coming = try await planned.updated(at: departure + early - 40) { try $0.rides[1].delay(by: early) }
        #expect(coming.changes[0].verdict == before && coming.maybeMissedRide == nil)
        // On the way it gets late. The same for who looks only now, whatever was predicted long ago.
        let onTime = try await planned.updated(at: departure - 900) { try $0.rides[1].delay(by: 0) }
        for journey in [coming, onTime, planned] {
            let gone = try await journey.updated(at: departure + early + 20) {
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
    // A feed has dropped one of the two runs since the app last looked, or the predictions of the stops that it has passed.
    // The last ones that the app knows can be minutes away.
    for index in [0, 1] {
        let old = try await planned.updated(at: departure - 1500) {
            try $0.rides[0].delay(by: index == 0 ? spare - 60 : 0)
            try $0.rides[1].delay(by: index == 0 ? 0 : 60 - spare)
        }
        for (isDropped, state) in [(true, Ride.State.unanswered(wasLive: true)), (false, .live)] {
            let gone = try await old.updated(at: departure + 60) {
                try $0.rides[1 - index].delay(by: 0)
                if !isDropped { try $0.rides[index].delayBetweenEnds(by: 0) }
            }
            #expect(gone.changes[0].spare == 60 && gone.changes[0].verdict == .unsure)
            #expect(gone.legs[1 + 2 * index].ride?.state == state)
        }
    }
    // An early one that is gone before the timetable is not still to come.
    var early = try await planned.updated(at: first - 700) { try $0.rides[0].delay(by: -600) }
    early = try await early.updated(at: first - 400)
    #expect(early.legs[1].departure.best.instant == first - 600)
}

/// The answers can know less of a stop than the app has seen, once the time predicted for it has gone by.
@Test func answersThatLosePredictions() async throws {
    let planned = try await openJourney()
    let (spare, departure) = (planned.changes[0].spare, planned.legs[3].departure.best.instant)
    // The change is lost by 90 seconds, then by 70. Afterwards the first vehicle has an earlier arrival, then both have only
    // the timetable, and at the end the second one has a time of minutes later.
    var lost = try await planned.updated(at: departure + 10) {
        try $0.rides[0].delay(by: 0, spare + 90)
        try $0.rides[1].delay(by: 0)
    }
    #expect(lost.changes[0].spare == -90)
    let answers: [(TimeInterval, (inout Answer) throws -> Void)] = [
        (
            40,
            {
                try $0.rides[0].delay(by: 60); try $0.rides[1].delay(by: 20)
            }
        ),
        (70, { for index in [0, 1] { try $0.rides[index].delayBetweenEnds(by: 60) } }),
        (150, { try $0.rides[1].delay(by: 20) }),
        (600, { try $0.rides[1].delay(by: 480, 500) }),
    ]
    for (seconds, answer) in answers {
        lost = try await lost.updated(at: departure + seconds, answer)
        #expect(lost.changes[0].spare == -70 && lost.obstacle?.reason == .missed)
    }

    // It is gone, although it was predicted for later.
    var gone = try await planned.updated(at: departure - 780) { try $0.rides[1].delay(by: 240) }
    gone = try await gone.updated(at: departure + 60) { try $0.rides[1].delayBetweenEnds(by: 60) }
    #expect(gone.changes[0].spare == spare + 60 && gone.maybeMissedRide == 3)
    // Nobody knows when the first one arrived: long before it was on time, or there was only the timetable until now.
    let onTime = try await planned.updated(at: departure - 1200) { try $0.rides[0].delay(by: 0) }
    for seen in [onTime, try await planned.updated(at: departure - 600)] {
        for isLive in [true, false] {
            let late = try await seen.updated(at: departure + 60) {
                if isLive { try $0.rides[0].delayBetweenEnds(by: 400) } else { $0.rides[0].vehicle(at: "Behind", departure) }
                try $0.rides[1].delay(by: 0)
            }
            #expect(late.changes[0].spare == spare && late.maybeMissedRide == 3)
        }
    }
}

/// Where the vehicle is says more than a time that has gone by.
@Test func aVehicleThatWaitsOnItsWay() async throws {
    let planned = try await openJourney()
    let (first, arrival) = (planned.legs[1].departure.best.instant, planned.legs[1].arrival.best.instant)
    // The traveller gets to the stop 90 seconds after the time that is predicted, and the vehicle is not there yet.
    var journey = planned
    for time in [first + 20, first + 200] {
        journey = try await journey.updated(at: time) {
            try $0.rides[0].delay(by: -90, 0)
            $0.rides[0].vehicle(at: "Before", time - 30)
        }
        #expect(journey.legs[1].departure.best.instant == time - 30)
        #expect(journey.obstacle == nil && journey.maybeMissedRide == nil)
    }
    let canceled = try await journey.updated(at: arrival + 60) { $0.rides[0].state = .canceled }
    #expect(canceled.obstacle?.reason == .canceled)
    let departure = journey.legs[1].departure
    // It has left since then, and stands at the next stop until after its arrival.
    for time in [first + 230, arrival + 30, arrival + 200] {
        journey = try await journey.updated(at: time) {
            try $0.rides[0].delay(by: -90, 0)
            $0.rides[0].vehicle(at: $0.rides[0].stops[time < arrival ? 0 : 1].stopID, time - 30)
        }
        #expect(journey.legs[1].departure == departure && journey.ridesLeft(at: time) == [1, 3])
        #expect(journey.legs[1].arrival.best.instant == max(arrival, time - 30))
    }
    // The last stop is behind it, although it is still predicted.
    let behind = try await planned.updated(at: arrival + 230) {
        try $0.rides[0].delay(by: -90, 250)
        $0.rides[0].vehicle(at: "Behind", arrival + 220)
    }
    #expect(behind.legs[1].departure.best.instant == first - 90 && behind.legs[1].arrival.best.instant == arrival + 250)

    // A position of minutes ago says nothing, nor one without a stop.
    for (stop, time) in [("Before", first), (nil, first + 190)] {
        let missed = try await planned.updated(at: first + 200) {
            try $0.rides[0].delay(by: -90, 0)
            $0.rides[0].vehicle(at: stop, time)
        }
        #expect(missed.obstacle?.reason == .missed)
    }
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
    // First its feed does not answer, then it has dropped the run. Then the phone stays in the pocket for some minutes.
    var late = try await seen.updated(at: arrival + 30) { $0.rides[0].state = .unavailable }
    late = try await late.updated(at: arrival + 180)
    late = try await late.updated(at: arrival + 400) { try $0.rides[0].delay(by: 30, delay) }
    #expect(late.legs[1].arrival.best.instant == arrival + delay)
    #expect(late.arrival == nil && late.obstacle?.ride == 3 && late.obstacle?.reason == .missed)
    // When it has arrived the answer has only the timetable for its two ends. The predictions were better, although old.
    let arrived = try await late.updated(at: departure + 700) {
        try $0.rides[0].delayBetweenEnds(by: delay)
        try $0.rides[1].delay(by: 660)
    }
    #expect(arrived.legs[1].departure == late.legs[1].departure && arrived.legs[1].arrival == late.legs[1].arrival)
    #expect(arrived.changes[0].spare == 60 && arrived.changes[0].verdict == .unsure)
    // It is late too. Opened while its feed has dropped the run: it has not left when the timetable says.
    let predicted = try await late.updated(at: departure + delay - 300) { try $0.rides[1].delay(by: delay + 300) }
    #expect(predicted.changes[0].verdict == .safe)
    #expect(try await predicted.updated(at: departure + delay + 60).changes[0].verdict == .safe)

    // A run that disappears after its arrival, or is canceled only then, did take place.
    let near = try await seen.updated(at: arrival - 60) { try $0.rides[0].delay(by: 0) }
    for state in [Transitmesh_V1_RideUpdate.State.unknown, .canceled] {
        let ended = try await near.updated(at: arrival + 90) { $0.rides[0].state = state }
        #expect(ended.obstacle == nil && ended.arrival == planned.arrival)
        #expect(try await ended.updated(at: departure + 60).arrival == planned.arrival)
    }
    // One that was canceled before it left did not, however late the traveller hears of it.
    var canceled = try await seen.updated(at: arrival + 30) { $0.rides[0].state = .unavailable }
    for time in [arrival + 90, arrival + 230] {
        canceled = try await canceled.updated(at: time) { $0.rides[0].state = .canceled }
    }
    #expect(canceled.obstacle?.ride == 1 && canceled.obstacle?.reason == .canceled)
    #expect(canceled.ridesLeft(at: arrival + 900) == [1, 3])
}
