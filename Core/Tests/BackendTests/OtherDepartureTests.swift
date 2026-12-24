import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

private let request = JourneyRequest(
    origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369))

@Test func anotherDepartureOfARide() async throws {
    let recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip-other")
    let server = FakeServer(.recorded("journeys"), .recorded("trip-other"), .recorded("refresh"))
    let journey = try await server.client.journeys(request).journeys[0]
    let now = journey.departure.instant - 300
    let old = try #require(journey.legs[3].ride)
    var other = try #require(old.alternatives.first { $0.run.trip == recording.trip.tripID })
    // It was chosen before a refresh gave it another time.
    other.departure.best.instant -= 60
    let trip = try await server.client.trip(other.run)
    let taken = try #require(journey.taking(other, forRideAt: 3, trip: trip, at: now))

    // What it costs is known before the traveller takes it, also when it is the first ride that is missed.
    #expect(journey.arrival(with: other, insteadOfRideAt: 3)?.instant == other.arrival.best.instant + other.walkAfter)
    var late = try #require(journey.legs[1].ride?.alternatives.first ?? old.alternatives.first)
    late.arrival.best.instant = journey.legs[3].departure.best.instant - late.walkAfter
    #expect(journey.arrival(with: late, insteadOfRideAt: 1) == journey.arrival)
    late.arrival.best.instant += 1
    let next = try #require(journey.next(insteadOfRideAt: 3, at: now))
    #expect(journey.arrival(with: late, insteadOfRideAt: 1)?.instant == next.arrival.best.instant + next.walkAfter)
    late.arrival.best.instant += 86400
    #expect(journey.arrival(with: late, insteadOfRideAt: 1) == nil)

    let ride = try #require(taken.legs[3].ride)
    #expect(ride.run == other.run && ride.line == other.line && taken.legs.count == journey.legs.count)
    #expect(ride.passes.map(\.stop) == trip.calls[(other.board + 1)..<other.alight].map(\.stop))
    // Of a run that can start elsewhere and go further, only the part of this ride.
    let path = taken.legs[3].path
    #expect(path.count > 2 && path.count <= trip.path.count)
    #expect(path[0].distance(to: other.from.coordinate) < 200)
    #expect(path[path.count - 1].distance(to: other.to.coordinate) < 200)
    #expect(taken.legs[3].distance > Int(other.from.coordinate.distance(to: other.to.coordinate)) - 400)
    // What comes before stays, what comes after moves.
    #expect(taken.legs[..<3] == journey.legs[..<3])
    #expect(taken.arrival?.instant == trip.calls[other.alight].arrival.best.instant + other.walkAfter)

    // The refresh asks for the new run, and the traveller can go back to the old one.
    _ = try await server.client.news(of: taken, from: request, alternatives: true, at: now)
    let question: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(question.rides[1].tripID == other.run.trip && question.rides[1].fromIndex == UInt32(other.board))
    let back = try #require(ride.alternatives.first { $0.run == old.run })
    #expect(back.keepsConnections && back.departure == journey.legs[3].departure && back.board == old.board)
    #expect(!ride.alternatives.contains { $0.run == other.run })
    // With the stops of another run there is no journey.
    #expect(taken.taking(back, forRideAt: 3, trip: trip, at: now) == nil)
}

/// Live by the last answer about the journey, whatever the feed says of its run when the traveller takes it.
@Test func aLiveDepartureStaysLive() async throws {
    var run: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip-other")
    var answer: Transitmesh_V1_RefreshItineraryResponse = try await message(recorded: "refresh")
    let index = try #require(answer.rides[1].alternatives.firstIndex { $0.tripID == run.trip.tripID })
    func late(_ time: String) throws -> String { (try ServiceTime(rfc3339: time).instant + 180).formatted(.iso8601) }
    var other = answer.rides[1].alternatives[index]
    (other.realtimeState, other.scheduledDeparture, other.scheduledArrival) = (.updated, other.departure, other.arrival)
    (other.departure, other.arrival) = (try late(other.departure), try late(other.arrival))
    var canceled = other
    (canceled.tripID, canceled.realtimeState) = ("canceled", .canceled)
    answer.rides[1].alternatives[index] = other
    answer.rides[1].alternatives.append(canceled)

    for index in run.stopTimes.indices { run.stopTimes[index].realtimeState = .unspecified }
    let dropped = FakeServer.Answer.message(run)
    run.stopTimes[Int(other.fromIndex) + 1].realtimeState = .updated
    let server = FakeServer(.recorded("journeys"), .message(answer), dropped, .message(run))
    let planned = try await server.client.journeys(request).journeys[0]
    let now = planned.departure.instant - 300
    let news = try #require(try await server.client.news(of: planned, from: request, alternatives: true, at: now))
    let journey = planned.updated(with: news)
    let offered = journey.alternatives(forRideAt: 3, at: now)
    #expect(offered.map(\.run.trip) == answer.rides[1].alternatives.dropLast().map(\.tripID))
    let live = try #require(offered.first { $0.run.trip == other.tripID })
    #expect(live.state == .live && live.departure.delayMinutes == 3 && live.arrival.delayMinutes == 3)

    // The feed has dropped the run: its last times count for two minutes.
    let trip = try await server.client.trip(live.run)
    for (seconds, isLive) in [(100.0, true), (130, false)] {
        let taken = try #require(journey.taking(live, forRideAt: 3, trip: trip, at: now + seconds))
        #expect(taken.legs[3].ride?.state == (isLive ? .live : .timetable))
        #expect(taken.legs[3].departure == (isLive ? live.departure : trip.calls[live.board].departure))
        #expect(taken.legs[3].ride?.isLive(at: now + 130) == false)
    }
    // It has only a stop on the way: the ride is live, and the times are those of the trip.
    let seen = try await server.client.trip(live.run)
    let taken = try #require(journey.taking(live, forRideAt: 3, trip: seen, at: now))
    #expect(taken.legs[3].ride?.state == .live && taken.legs[3].departure == seen.calls[live.board].departure)
}

/// The first journey of the recording, with departures from and to platforms that are 100 metres away.
@Test func anotherDepartureFromAnotherPlatform() async throws {
    let journey = try await FakeServer(.recorded("journeys")).client.journeys(request).journeys[0]
    let now = journey.departure.instant - 1200
    func platform(near end: LegEnd) -> LegEnd {
        var other = end
        other.kind = .stop(StopID(feed: "f", stop: "\(end.name) 2"))
        other.coordinate.latitude += 100 / 111_195
        return other
    }
    /// The journey with a run that leaves some minutes after the ride at `index`.
    func taking(
        _ index: Int, of journey: Journey, minutes: Double, walkAfter: TimeInterval, keeps: Bool, state: RunState = .timetable,
        at now: Date
    ) throws -> (Ride.Alternative, Journey) {
        let leg = journey.legs[index]
        let line = try #require(leg.ride).line
        func late(_ time: RunTime) -> RunTime {
            RunTime(best: ServiceTime(instant: time.best.instant + minutes * 60, offset: time.best.offset))
        }
        let other = Ride.Alternative(
            run: RunID(feed: "f", trip: "other", serviceDate: "2026-12-23"), line: line, headsign: nil, trainNumber: nil,
            from: platform(near: leg.from), to: platform(near: leg.to), departure: late(leg.departure),
            arrival: late(leg.arrival), state: .timetable, knownAt: now, board: 0, alight: 1, walkAfter: walkAfter,
            keepsConnections: keeps)
        var journey = journey
        if case .ride(var ride) = leg.kind {
            ride.alternatives.append(other)
            journey.legs[index].kind = .ride(ride)
        }
        let calls = [(other.from, leg.departure), (other.to, leg.arrival)].map { end, time in
            Trip.Call(
                stop: Stop(id: StopID(feed: "f", stop: "s"), name: end.name, coordinate: end.coordinate), arrival: late(time),
                departure: late(time), state: .timetable)
        }
        let trip = Trip(
            run: other.run, line: line, headsign: nil, calls: calls, path: [], state: state, alerts: [],
            receivedAt: now)
        return (other, try #require(journey.taking(other, forRideAt: index, trip: trip, at: now)))
    }

    let longer = journey.legs[2].duration + 30
    let (earlier, taken) = try taking(1, of: journey, minutes: -4, walkAfter: longer, keeps: true, at: now)
    // The way to the first ride is longer and starts earlier, the one after it takes as long as the backend says.
    #expect(taken.legs[0].duration > journey.legs[0].duration + 60)
    #expect(taken.legs[0].arrival.best == earlier.departure.best && taken.legs[1].path.count == 2)
    #expect(taken.legs[2].duration == longer && taken.arrival == journey.arrival)
    for (leg, next) in zip(taken.legs, taken.legs.dropFirst()) {
        #expect(leg.to == next.from)
        guard case .walk(let steps) = leg.kind else { continue }
        #expect(steps.map(\.distance).reduce(0, +) == leg.distance)
        #expect(steps.last.map { leg.path.indices.contains($0.start) } == true)
    }
    #expect(taken.legs[0].path.last == earlier.from.coordinate && taken.legs[2].path.first == earlier.to.coordinate)
    // The data does not know the walk to another platform between two rides, but the backend says that it fits.
    let (_, tight) = try taking(3, of: journey, minutes: 0, walkAfter: 200, keeps: true, at: now)
    #expect(tight.changes[0].spare >= 60 && tight.legs[2].duration > journey.legs[2].duration)
    // It said so for the arrival before. Now the first ride is ten minutes late, and nobody walks faster for that.
    var late = journey
    late.legs[1].arrival.best.instant += 600
    late.legs[2].departure.best.instant += 600
    late.legs[2].arrival.best.instant += 600
    let minutes = (600 - journey.changes[0].spare) / 60
    let (_, lost) = try taking(3, of: late, minutes: minutes, walkAfter: 200, keeps: true, at: now)
    #expect(lost.changes[0].verdict == .lost && lost.legs[2].duration > journey.legs[2].duration + 60)
    // A lost ride is nothing to go back to, and going back to the one that made it lost does not bring it back.
    #expect(lost.legs[3].ride?.alternatives.contains { $0.run == journey.legs[3].ride?.run } == false)
    let (_, sooner) = try taking(1, of: late, minutes: -10, walkAfter: longer, keeps: true, at: now)
    let slow = try #require(sooner.legs[1].ride?.alternatives.first { $0.run == journey.legs[1].ride?.run })
    #expect(sooner.obstacle == nil && !slow.keepsConnections)
    // A run that does not take place does not make a journey.
    let (_, canceled) = try taking(3, of: journey, minutes: 0, walkAfter: 200, keeps: true, state: .canceled, at: now)
    #expect(canceled.arrival == nil && canceled.obstacle?.reason == .canceled)
    // Who has no time any more to come from home for another first ride waits for it at the stop.
    let atStop = journey.legs[0].arrival.best.instant + 320
    let (_, waiting) = try taking(1, of: journey, minutes: 6, walkAfter: longer, keeps: true, at: atStop)
    #expect(waiting.departure == journey.departure)

    // The ride of before is offered as long as the traveller can come from home for it, and keeps the connections as long as
    // the next one leaves after it.
    let run = try #require(journey.legs[1].ride).run
    var (_, home) = try taking(1, of: journey, minutes: 6, walkAfter: longer, keeps: true, at: now)
    let tooLate = journey.legs[1].departure.best.instant - 10
    #expect(home.alternatives(forRideAt: 1, at: now).first { $0.run == run }?.keepsConnections == true)
    #expect(!home.alternatives(forRideAt: 1, at: tooLate).contains { $0.run == run })
    home.legs[3].departure.best.instant -= journey.changes[0].spare + 1
    #expect(home.alternatives(forRideAt: 1, at: now).first { $0.run == run }?.keepsConnections == false)

    // One that breaks the connection says so, and the search for it leaves in time to catch it.
    let (later, broken) = try taking(1, of: journey, minutes: 60, walkAfter: longer, keeps: false, at: now)
    #expect(broken.arrival == nil && broken.obstacle?.ride == 3 && broken.obstacle?.reason == .missed)
    var again = journey.search(fromRideAt: 1, toCatch: later, of: request, at: now)
    #expect(again.origin == request.origin && again.destination == request.destination)
    #expect(again.time == .departure(later.departure.best.instant - 300 - journey.legs[0].duration))
    // Who has left already is at the stop: from home it would not find what leaves there in a few minutes.
    again = journey.search(fromRideAt: 1, toCatch: later, of: request, at: journey.departure.instant + 60)
    #expect(again.origin == journey.legs[1].from.coordinate && again.time == .departure(later.departure.best.instant - 300))
    // Nor can anybody leave before now.
    let atHome = journey.departure.instant - 1
    #expect(journey.search(fromRideAt: 1, toCatch: earlier, of: request, at: atHome).time == .departure(atHome))
    // In the middle of the journey it starts at the stop, when the traveller is there.
    again = broken.search(fromRideAt: 3, toCatch: nil, of: request, at: now)
    #expect(again.origin == broken.legs[3].from.coordinate && again.time == .departure(broken.legs[2].arrival.best.instant))
    // The ride was canceled while the traveller waited for it.
    let waited = broken.legs[2].arrival.best.instant + 120
    #expect(broken.search(fromRideAt: 3, toCatch: nil, of: request, at: waited).time == .departure(waited))
}

/// Out along a road and back along the same one: near each stop there are two points of the line.
@Test func aRideOnALineThatComesBack() async throws {
    let journey = try await FakeServer(.recorded("journeys")).client.journeys(request).journeys[0]
    let (leg, now) = (journey.legs[3], journey.departure.instant)
    let line = try #require(leg.ride).line
    func point(_ east: Double, _ north: Double) -> Coordinate {
        Coordinate(latitude: 45 + north / 111_195, longitude: 12 + east / 78_600)
    }
    let road = stride(from: 0.0, through: 1000, by: 50).map { $0 }
    let shape = road.map { point($0, 0) } + road.reversed().map { point($0, 2) }
    // The stops of the way out are on the side of the way back.
    let stops = [point(0, 10), point(500, 10), point(1000, 10), point(500, -10), point(0, -10)]
    let trip = Trip(
        run: RunID(feed: "f", trip: "t", serviceDate: "2026-12-23"), line: line, headsign: nil,
        calls: stops.map {
            Trip.Call(
                stop: Stop(id: StopID(feed: "f", stop: "s"), name: "", coordinate: $0), arrival: leg.arrival,
                departure: leg.departure, state: .timetable)
        }, path: shape, state: .timetable, alerts: [], receivedAt: now)
    func path(from board: Int, to alight: Int) -> [Coordinate]? {
        let other = Ride.Alternative(
            run: trip.run, line: line, headsign: nil, trainNumber: nil, from: leg.from, to: leg.to, departure: leg.departure,
            arrival: leg.arrival, state: .timetable, knownAt: now, board: board, alight: alight, walkAfter: 0,
            keepsConnections: true)
        return journey.taking(other, forRideAt: 3, trip: trip, at: now)?.legs[3].path
    }
    #expect(path(from: 0, to: 1) == Array(shape.prefix(11)))
    #expect(path(from: 1, to: 3)?.count == 22)
    #expect(path(from: 3, to: 4) == Array(shape.suffix(11)))
}
