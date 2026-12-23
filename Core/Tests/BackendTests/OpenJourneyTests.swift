import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

/// The search of the recording, with other options. Its first journey is on foot, a ride, on foot, a ride, on foot.
private let request = JourneyRequest(
    origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369),
    options: JourneyOptions(avoided: [.tram], pace: .slow))

private typealias Answer = Transitmesh_V1_RefreshItineraryResponse

private func openJourney() async throws -> Journey {
    let journey = try await FakeServer(.recorded("journeys")).client.journeys(request).journeys[0]
    try #require(journey.legs.map { $0.ride != nil } == [false, true, false, true, false])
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
    /// Real-time data says that the vehicle is late by so many seconds, at the stops from `first` on.
    fileprivate mutating func delay(by seconds: TimeInterval, from first: Int = 0) throws {
        func late(_ time: String) throws -> String {
            let time = try ServiceTime(rfc3339: time)
            return (time.instant + seconds).formatted(
                Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: time.timeZone))
        }
        state = .live
        (scheduledDeparture, scheduledArrival) = (departure, arrival)
        for index in stops.indices.dropFirst(first) {
            stops[index].realtimeState = .updated
            stops[index].arrival = try late(stops[index].arrival)
            if stops[index].hasDeparture { stops[index].departure = try late(stops[index].departure) }
        }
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

    // Two minutes after the first answer that finds it at its end a ride is over, and after the last one nothing is left
    // to ask.
    let (arrival, end) = (journey.legs[1].arrival.best.instant, journey.legs[3].arrival.best.instant)
    var seen = try await journey.updated(at: arrival + 10)
    seen = try await seen.updated(at: arrival + 100)
    #expect(seen.ridesLeft(at: arrival + 120) == [1, 3])
    _ = try await server.client.news(of: seen, from: request, alternatives: false, at: arrival + 130)
    question = try server.question(1)
    #expect(question.rides.map(\.tripID) == [second.run.trip])
    #expect(try ServiceTime(rfc3339: question.readyAt).instant == journey.legs[2].arrival.best.instant)
    seen = try await seen.updated(at: end + 10) { try $0.rides[1].delay(by: 0) }
    #expect(try await server.client.news(of: seen, from: request, alternatives: false, at: end + 130) == nil)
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
    #expect(live.legs[1].ride?.passes.allSatisfy(\.isSkipped) == true)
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

    // The run is taken out of the real-time data: its last times count for two minutes, whoever does not answer.
    var kept = try await live.updated(at: start + 30) { $0.rides[0].state = .unavailable }
    #expect(kept.legs[1].ride?.state == .unanswered(wasLive: true) && kept.legs[1].ride?.knownAt == start)
    kept = try await kept.updated(at: start + 90)
    #expect(kept.legs.map(\.arrival) == live.legs.map(\.arrival) && kept.legs[1].from == live.legs[1].from)
    #expect(kept.changes.map(\.spare) == [spare - 60] && kept.changes[0].verdict == .tight)
    #expect(kept.legs[3].ride?.alternativesAfter == planned.legs[1].arrival.best.instant)
    #expect(kept.legs[1].ride?.isLive(at: start + 110) == true && kept.legs[1].ride?.isLive(at: start + 130) == false)
    let timetable = try await kept.updated(at: start + 130)
    #expect(timetable.legs[1].ride?.state == .timetable && timetable.legs[1].departure == planned.legs[1].departure)
    #expect(timetable.departure == planned.departure && timetable.changes.map(\.verdict) == planned.changes.map(\.verdict))

    // When the last live times are of a vehicle that was still to come, after its time, the timetable is not true.
    let due = planned.legs[1].departure.best.instant
    let late = try await planned.updated(at: due + 30) { try $0.rides[0].delay(by: 600) }
    let lost = try await late.updated(at: due + 180)
    #expect(lost.legs[1].ride?.state == .unanswered(wasLive: true) && lost.legs[1].departure == late.legs[1].departure)

    // On the way: who has left waits at the stop, and the stops behind the vehicle keep their last live times.
    let left = try await planned.updated(at: due) { try $0.rides[0].delay(by: 60) }
    #expect(left.departure == planned.departure && left.legs[0].arrival == planned.legs[0].arrival)
    let onBoard = try await left.updated(at: left.legs[1].departure.best.instant + 30) {
        try $0.rides[0].delay(by: 90, from: 1)
    }
    #expect(onBoard.legs[1].departure == left.legs[1].departure && onBoard.legs[1].ride?.state == .live)
    #expect(onBoard.legs[1].arrival.best.instant == planned.legs[1].arrival.best.instant + 90)
    // Without a prediction, but not without news: it will not stop where the traveller gets off.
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
        #expect(broken.arrival == nil && broken.duration == nil)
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
    #expect(next.departure > late.legs[2].arrival.best)
    #expect(try #require(late.next(insteadOfRideAt: 3, at: next.departure.instant)).departure > next.departure)

    // A vehicle that is seen to leave a minute before the traveller is there stays lost.
    let departure = planned.legs[3].departure.best.instant
    var gone = planned
    for (seconds, first) in [(-30.0, 0), (30, 1), (90, 1)] {
        gone = try await gone.updated(at: departure + seconds) {
            try $0.rides[0].delay(by: planned.changes[0].spare + 60)
            try $0.rides[1].delay(by: 0, from: first)
        }
        #expect(gone.obstacle?.reason == .missed)
    }

    // Nobody can leave in the past to catch a vehicle that is early.
    let early = try await planned.updated(at: planned.departure.instant - 10) { try $0.rides[0].delay(by: -90) }
    #expect(early.departure.instant == planned.departure.instant - 10 && early.obstacle?.ride == 1)
    // A first ride that moves by some seconds after the traveller has left for it is not lost.
    let left = planned.departure.instant + 10
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -40) }.obstacle == nil)
    #expect(try await planned.updated(at: left) { try $0.rides[0].delay(by: -90) }.obstacle?.ride == 1)
}

/// Planned at home, then opened again on the way: what was known of the rides is older than what has happened.
@Test func aJourneyOpenedAgainOnTheWay() async throws {
    let planned = try await openJourney()
    let seen = try await planned.updated(at: planned.departure.instant - 600)
    let (arrival, departure) = (planned.legs[1].arrival.best.instant, planned.legs[3].departure.best.instant)
    // With this the traveller is at the second stop ten minutes after the timetable of the second ride.
    let delay = planned.changes[0].spare + 600

    // By the timetable the first ride is over, but the traveller is still on board, and the second one will be lost.
    // First its feed does not answer, then it has dropped the run.
    var late = try await seen.updated(at: arrival + 30) { $0.rides[0].state = .unavailable }
    late = try await late.updated(at: arrival + 180)
    late = try await late.updated(at: arrival + 270) { try $0.rides[0].delay(by: delay, from: 1) }
    #expect(late.legs[1].arrival.best.instant == arrival + delay)
    #expect(late.arrival == nil && late.obstacle?.ride == 3 && late.obstacle?.reason == .missed)
    // It is late too. Then the first ride has ended and is out of the data, and the first stop of the second one has no
    // prediction any more. Whether its delay was known before or not, nobody has lost it.
    let predicted = try await late.updated(at: departure - 60) {
        try $0.rides[0].delay(by: delay, from: 1)
        try $0.rides[1].delay(by: delay + 300)
    }
    let left = departure + delay
    for before in [late, predicted] {
        var onBoard = try await before.updated(at: left + 60) { try $0.rides[1].delay(by: delay, from: 1) }
        #expect(onBoard.legs[1].arrival == late.legs[1].arrival && onBoard.legs[3].departure.best.instant == left)
        #expect(onBoard.changes == planned.changes && onBoard.obstacle == nil)
        #expect(onBoard.arrival?.instant == planned.arrival.map { $0.instant + delay })
        // A delay that gets shorter on the way does not change when it left.
        onBoard = try await onBoard.updated(at: left + 600) { try $0.rides[1].delay(by: 60, from: 1) }
        #expect(onBoard.legs[3].departure.best.instant == left && onBoard.obstacle == nil)
    }
    // Opened while the feed has dropped the run: it has not left when the timetable says.
    #expect(try await predicted.updated(at: left + 60).obstacle == nil)
    // How late it is at the end is about how late it left: two minutes do not say that it is lost, ten do.
    let close = try await seen.updated(at: left + 60) {
        try $0.rides[0].delay(by: delay, from: 1)
        try $0.rides[1].delay(by: 480, from: 1)
    }
    #expect(close.obstacle == nil && close.changes[0].verdict == .tight)
    #expect(try await late.updated(at: left + 60) { try $0.rides[1].delay(by: 0, from: 1) }.obstacle?.reason == .missed)

    // A run that disappears after its arrival, or is canceled only then, did take place.
    let near = try await seen.updated(at: arrival - 60) { try $0.rides[0].delay(by: 0, from: 1) }
    for state in [Transitmesh_V1_RideUpdate.State.unknown, .canceled] {
        let ended = try await near.updated(at: arrival + 90) { $0.rides[0].state = state }
        #expect(ended.obstacle == nil && ended.arrival == planned.arrival)
        #expect(try await ended.updated(at: departure + 60).arrival == planned.arrival)
    }
    // One that was canceled before it left did not, however late the traveller hears of it.
    let canceled = try await seen.updated(at: arrival + 90) { $0.rides[0].state = .canceled }
    #expect(canceled.obstacle?.ride == 1 && canceled.obstacle?.reason == .canceled)
    #expect(canceled.ridesLeft(at: arrival + 900) == [1, 3])
}
