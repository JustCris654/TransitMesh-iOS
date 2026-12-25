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
    let taken = try #require(try await journey.taking(other, forRideAt: 3, trip: trip, of: request, at: now, walk: noWalk))

    // What it costs is known before the traveller takes it, also when it is the first ride that is missed.
    #expect(journey.arrival(with: other, insteadOfRideAt: 3)?.instant == other.arrival.best.instant + other.walkAfter)
    var late = try #require(journey.legs[1].ride?.alternatives.first ?? old.alternatives.first)
    late.arrival.best.instant = journey.legs[3].departure.best.instant - late.walkAfter - 60
    #expect(journey.arrival(with: late, insteadOfRideAt: 1) == journey.arrival)
    late.arrival.best.instant += 1
    let next = try #require(journey.next(insteadOfRideAt: 3, at: now))
    #expect(journey.arrival(with: late, insteadOfRideAt: 1)?.instant == next.arrival.best.instant + next.walkAfter)
    // An hour later somebody else can be there long before: only a search can tell.
    var rare = journey
    var rareRide = old
    rareRide.alternatives = [next]
    rareRide.alternatives[0].arrival.best.instant += 3600
    rare.legs[3].kind = .ride(rareRide)
    #expect(rare.arrival(with: late, insteadOfRideAt: 1) == nil)
    // So is a direct one of the next morning: it does arrive, but the search comes first.
    #expect(!journey.isMuchLater(with: next, insteadOfRideAt: 3) && rare.isMuchLater(with: late, insteadOfRideAt: 1))
    #expect(journey.isMuchLater(with: rareRide.alternatives[0], insteadOfRideAt: 3))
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
    #expect(taken.legs[..<3].map(\.arrival) == journey.legs[..<3].map(\.arrival) && taken.legs[2] == journey.legs[2])
    #expect(taken.arrival?.instant == trip.calls[other.alight].arrival.best.instant + other.walkAfter)

    // The refresh asks for the new run, and the traveller can go back to the old one.
    _ = try await server.client.news(of: taken, from: request, alternatives: true, at: now)
    let question: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(question.rides[1].tripID == other.run.trip && question.rides[1].fromIndex == UInt32(other.board))
    let back = try #require(ride.alternatives.first { $0.run == old.run })
    #expect(back.keepsConnections && back.departure == journey.legs[3].departure && back.board == old.board)
    #expect(!ride.alternatives.contains { $0.run == other.run })
    // A new timetable since the plan: the run has one stop more, and at its old position is another one.
    var renewed = recording
    renewed.stopTimes.insert(recording.stopTimes[0], at: 0)
    let otherVersion = try await FakeServer(.message(renewed)).client.trip(other.run)
    #expect(try await journey.taking(other, forRideAt: 3, trip: otherVersion, of: request, at: now, walk: noWalk) == nil)
    // With the stops of another run there is no journey.
    #expect(try await taken.taking(back, forRideAt: 3, trip: trip, of: request, at: now, walk: noWalk) == nil)
}

/// For a departure at the stops of the plan: there is no other way to look for.
func noWalk(from start: LegEnd, to end: LegEnd) throws -> Leg { throw BackendError.notFound }

/// The run of `other`, with the times and the stops that it had when it was offered.
func trip(of other: Ride.Alternative, state: RunState = .timetable, at now: Date) -> Trip {
    let calls = (0...other.alight).map { index in
        let (end, time) = index > other.board ? (other.to, other.arrival) : (other.from, other.departure)
        return Trip.Call(stop: Stop(at: end), arrival: time, departure: time, state: .timetable)
    }
    return Trip(
        run: other.run, line: other.line, headsign: nil, calls: calls, path: [], state: state, alerts: [], receivedAt: now)
}

extension Stop {
    fileprivate init(at end: LegEnd) {
        guard case .stop(let id) = end.kind else { fatalError("\(end.name) is no stop") }
        self.init(id: id, name: end.name, coordinate: end.coordinate)
    }
}

/// The boat of a journey gives way to a later one: then a later bus is in time too.
@Test func aBusBeforeALaterBoat() async throws {
    let server = FakeServer(.recorded("journeys-places"))
    let journey = try await server.client.journeys(request).journeys[0]
    let now = journey.departure.instant - 3600
    #expect(journey.alternatives(forRideAt: 1, at: now).map(\.keepsConnections) == [false])
    func taking(_ boat: Ride.Alternative, _ journey: Journey) async throws -> Journey {
        let taken = await journey.taking(boat, forRideAt: 3, trip: trip(of: boat, at: now), of: request, at: now) {
            // To another pier it takes a minute longer.
            var walk = journey.legs[2]
            (walk.from, walk.to) = ($0, $1)
            walk.arrival.best.instant += 60
            return walk
        }
        return try #require(taken)
    }
    // From the same pier and from another one.
    let boats = journey.alternatives(forRideAt: 3, at: now)
    for name in ["P.le Roma \"B\"", "P.le Roma \"E\""] {
        let boat = try #require(boats.last { $0.from.name == name })
        let later = try await taking(boat, journey)
        let bus = try #require(later.alternatives(forRideAt: 1, at: now).first)
        #expect(bus.keepsConnections && later.arrival(with: bus, insteadOfRideAt: 1) == later.arrival)
        // It is as good as it was told.
        let taken = try await later.taking(bus, forRideAt: 1, trip: trip(of: bus, at: now), of: request, at: now, walk: noWalk)
        #expect(taken?.changes.first?.verdict == .safe && taken?.arrival == later.arrival)
        // With the boat of before it is too late again.
        let old = try #require(later.legs[3].ride?.alternatives.first { $0.run == journey.legs[3].ride?.run })
        let back = try await taking(old, later)
        #expect(back.alternatives(forRideAt: 1, at: now).map(\.keepsConnections) == [false])
        // Then the boat gets late: by enough, with the minute for the change, or by a second less.
        let ready = bus.arrival.best.instant + back.legs[2].duration
        for (spare, isInTime) in [(60.0, true), (59, false)] {
            var moved = back
            moved.legs[3].departure.best.instant = ready + spare
            let bus = try #require(moved.alternatives(forRideAt: 1, at: now).first)
            #expect(bus.keepsConnections == isInTime && moved.canTake(bus, forRideAt: 1) == isInTime)
            #expect((moved.arrival(with: bus, insteadOfRideAt: 1) == moved.arrival) == isInTime)
        }
    }
    // One that ends at another stop: nobody knows the way from there to the other pier.
    var elsewhere = journey
    guard case .ride(var ride) = elsewhere.legs[1].kind else { throw BackendError.notFound }
    ride.alternatives[0].to.kind = .stop(StopID(feed: "actv-aut", stop: "other"))
    elsewhere.legs[1].kind = .ride(ride)
    for (name, count) in [("P.le Roma \"B\"", 1), ("P.le Roma \"E\"", 0)] {
        let boat = try #require(boats.last { $0.from.name == name })
        #expect(try await taking(boat, elsewhere).alternatives(forRideAt: 1, at: now).count == count)
    }
}

/// Live by the last answer about the journey, and by its trip only at a stop on the way.
@Test func aLiveDeparture() async throws {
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
    run.stopTimes[Int(other.fromIndex) + 1].realtimeState = .updated
    let server = FakeServer(.recorded("journeys"), .message(answer), .message(run))
    let planned = try await server.client.journeys(request).journeys[0]
    let now = planned.departure.instant - 300
    let news = try #require(try await server.client.news(of: planned, from: request, alternatives: true, at: now))
    let journey = planned.updated(with: news)
    let offered = journey.alternatives(forRideAt: 3, at: now)
    #expect(offered.map(\.run.trip) == answer.rides[1].alternatives.dropLast().map(\.tripID))
    let live = try #require(offered.first { $0.run.trip == other.tripID })
    #expect(live.state == .live && live.departure.delayMinutes == 3 && live.arrival.delayMinutes == 3)

    let trip = try await server.client.trip(live.run)
    let taken = try #require(try await journey.taking(live, forRideAt: 3, trip: trip, of: request, at: now, walk: noWalk))
    #expect(taken.legs[3].ride?.state == .live && taken.legs[3].departure == trip.calls[live.board].departure)
}

/// The first journey of the recording, with departures from and to other stops of its places.
@Test func anotherDepartureFromAnotherStop() async throws {
    let journey = try await FakeServer(.recorded("journeys")).client.journeys(request).journeys[0]
    let now = journey.departure.instant - 1200
    func stop(near end: LegEnd) -> LegEnd {
        var other = end
        other.kind = .stop(StopID(feed: "f", stop: "\(end.name) 2"))
        return other
    }
    // The way to another stop comes from the server, as everything else.
    var onFoot: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys")
    onFoot.itineraries = [onFoot.itineraries[0]]
    onFoot.itineraries[0].legs = [onFoot.itineraries[0].legs[2]]
    let server = FakeServer(.message(onFoot), .recorded("journeys"))
    let (old, new) = (journey.legs[1].from, stop(near: journey.legs[1].from))
    let way = try await server.client.walk(from: old, to: new, pace: .slow)
    #expect(way.from == old && way.to == new && way.path == journey.legs[2].path && way.kind == journey.legs[2].kind)
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(Set(question.avoidModes) == [.bus, .tram, .rail, .ferry] && question.walkSpeedMps == 0.9 && question.walkSteps)
    await #expect(throws: BackendError.notFound) { try await server.client.walk(from: old, to: new, pace: .slow) }

    /// The ways to other stops and from them take longer than those of the plan.
    let longer = journey.legs[2].duration + 30
    /// With the times that `other` had when it was offered.
    func take(
        _ other: Ride.Alternative, forRideAt index: Int, of journey: Journey, state: RunState = .timetable, at now: Date
    ) async -> Journey? {
        await journey.taking(
            other, forRideAt: index, trip: trip(of: other, state: state, at: now), of: request, at: now
        ) { start, end in
            var walk = way
            (walk.from, walk.to) = (start, end)
            walk.arrival.best.instant = walk.departure.best.instant + longer
            return walk
        }
    }
    /// A run that leaves some minutes after the ride at `index`, from another stop and to another one, and the journey with it.
    func taking(
        _ index: Int, of journey: Journey, minutes: Double, keeps: Bool, state: RunState = .timetable, at now: Date
    ) async throws -> (Ride.Alternative, Journey) {
        let leg = journey.legs[index]
        let line = try #require(leg.ride).line
        func late(_ time: RunTime) -> RunTime {
            RunTime(best: ServiceTime(instant: time.best.instant + minutes * 60, offset: time.best.offset))
        }
        let other = Ride.Alternative(
            run: RunID(feed: "f", trip: "other", serviceDate: "2026-12-23"), line: line, headsign: nil, trainNumber: nil,
            from: stop(near: leg.from), to: stop(near: leg.to), departure: late(leg.departure), arrival: late(leg.arrival),
            state: .timetable, knownAt: now, board: 0, alight: 1, walkBefore: longer, walkAfter: longer, keepsConnections: keeps)
        var journey = journey
        if case .ride(var ride) = leg.kind {
            ride.alternatives.append(other)
            journey.legs[index].kind = .ride(ride)
        }
        return (other, try #require(await take(other, forRideAt: index, of: journey, state: state, at: now)))
    }

    let (earlier, taken) = try await taking(1, of: journey, minutes: -4, keeps: true, at: now)
    // Both walks are those to the new stops, and the one to the first ride starts in time for it.
    #expect(taken.legs[0].from == journey.legs[0].from && taken.legs[0].to == earlier.from)
    #expect(taken.legs[2].from == earlier.to && taken.legs[2].to == journey.legs[2].to)
    for walk in [taken.legs[0], taken.legs[2]] { #expect(walk.duration == longer && walk.path == way.path) }
    #expect(taken.legs[0].arrival.best == earlier.departure.best && taken.arrival == journey.arrival)
    // Between two rides it makes the change shorter.
    let (_, second) = try await taking(3, of: journey, minutes: 0, keeps: true, at: now)
    #expect(second.changes[0].spare == journey.changes[0].spare - 30 && second.legs[4].to == journey.legs[4].to)
    // The backend said that it fits for the arrival before. Now the first ride is ten minutes late.
    var late = journey
    late.legs[1].arrival.best.instant += 600
    late.legs[2].departure.best.instant += 600
    late.legs[2].arrival.best.instant += 600
    let minutes = (540 - journey.changes[0].spare) / 60
    let (_, lost) = try await taking(3, of: late, minutes: minutes, keeps: true, at: now)
    #expect(lost.changes[0].verdict == .lost)
    // A lost ride is nothing to go back to, and going back to the one that made it lost does not bring it back.
    #expect(lost.legs[3].ride?.alternatives.contains { $0.run == journey.legs[3].ride?.run } == false)
    let (_, sooner) = try await taking(1, of: late, minutes: -10, keeps: true, at: now)
    let slow = try #require(sooner.legs[1].ride?.alternatives.first { $0.run == journey.legs[1].ride?.run })
    #expect(sooner.obstacle == nil && !slow.keepsConnections)
    // A run that does not take place does not make a journey.
    let (_, canceled) = try await taking(3, of: journey, minutes: 0, keeps: true, state: .canceled, at: now)
    #expect(canceled.arrival == nil && canceled.obstacle?.reason == .canceled)
    // Who has no time any more to come from home for another first ride waits for it at the stop.
    let atStop = journey.legs[0].arrival.best.instant + 320
    let (_, waiting) = try await taking(1, of: journey, minutes: 6, keeps: true, at: atStop)
    #expect(waiting.departure == journey.departure)

    // Who is at the stop of the ride already goes on from there, now: to the first ride and at a change.
    for index in [1, 3] {
        let there = journey.legs[index - 1].arrival.best.instant + 120
        let (other, moved) = try await taking(index, of: journey, minutes: 10, keeps: true, at: there)
        #expect(moved.legs[..<index].map(\.arrival) == journey.legs[..<index].map(\.arrival))
        #expect(moved.legs[index - 1] == journey.legs[index - 1] && moved.legs[index + 1].from == other.from)
        #expect(moved.legs[index].from == journey.legs[index].from && moved.legs[index].to == other.from)
        #expect(moved.legs[index].departure.best.instant == there && moved.legs[index].duration == longer)
        // A boat that leaves before they can be there is lost.
        let minutes = (there + longer - 90).timeIntervalSince(journey.legs[index].departure.best.instant) / 60
        #expect(try await taking(index, of: journey, minutes: minutes, keeps: true, at: there).1.obstacle?.reason == .missed)
        // The next answers do not move the walk back, and the backend counts with the same time for the change.
        let later = moved.updated(with: JourneyNews(rides: [:], askedAt: there + 60, hasAlternatives: false))
        #expect(later.legs == moved.legs)
        if index == 3 {
            let ready = there + longer
            #expect(moved.changes[0].spare == other.departure.best.instant.timeIntervalSince(ready))
            let question = moved.question(of: moved.rides, readyAt: there, from: request, alternatives: true)
            #expect(TimeInterval(question.rides[0].walkAfterS) == ready.timeIntervalSince(moved.legs[1].arrival.best.instant))
        }
        // Who changes their mind at once has not moved, but from the other stop it is a walk.
        let (third, again) = try await taking(index + 1, of: moved, minutes: 10, keeps: true, at: there + 5)
        #expect(again.legs.count == moved.legs.count && again.legs[index].to == third.from)
        #expect(again.legs[index].from == journey.legs[index].from && again.departure == journey.departure)
        let old = try #require(moved.legs[index + 1].ride?.alternatives.first { $0.run == journey.legs[index].ride?.run })
        let back = await take(old, forRideAt: index + 1, of: moved, at: there + 5)
        #expect(back?.legs.count == journey.legs.count && back?.legs[index].from == journey.legs[index].from)
        let far = try #require(await take(old, forRideAt: index + 1, of: moved, at: there + longer))
        #expect(far.legs[index + 1].from == other.from && far.legs[index + 1].to == old.from)
        #expect(far.departure == journey.departure)
    }

    // The ride of before is offered as long as the traveller can come from home for it, and keeps the connections as long as
    // the next one leaves after it.
    let run = try #require(journey.legs[1].ride).run
    var (_, home) = try await taking(1, of: journey, minutes: 20, keeps: true, at: now)
    let tooLate = journey.departure.instant + 10
    #expect(home.alternatives(forRideAt: 1, at: now).first { $0.run == run }?.keepsConnections == true)
    #expect(!home.alternatives(forRideAt: 1, at: tooLate).contains { $0.run == run })
    home.legs[3].departure.best.instant -= journey.changes[0].spare + 1
    #expect(home.alternatives(forRideAt: 1, at: now).first { $0.run == run }?.keepsConnections == false)

    // One that breaks the connection says so, and the search for it leaves in time to catch it.
    let (later, broken) = try await taking(1, of: journey, minutes: 60, keeps: false, at: now)
    #expect(broken.arrival == nil && broken.obstacle?.ride == 3 && broken.obstacle?.reason == .missed)
    var again = journey.search(fromRideAt: 1, toCatch: later, of: request, at: now)
    #expect(again.origin == request.origin && again.destination == request.destination)
    #expect(again.time == .departure(later.departure.best.instant - longer - 300))
    // Who has left already is at the stop: from home it would not find what leaves there in a few minutes.
    again = journey.search(fromRideAt: 1, toCatch: later, of: request, at: journey.departure.instant + 60)
    #expect(
        again.origin == journey.legs[1].from.coordinate && again.time == .departure(later.departure.best.instant - longer - 300))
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
    func path(from board: Int, to alight: Int) async throws -> [Coordinate]? {
        var trip = trip
        if case .stop(let start) = leg.from.kind { trip.calls[board].stop.id = start }
        if case .stop(let end) = leg.to.kind { trip.calls[alight].stop.id = end }
        let other = Ride.Alternative(
            run: trip.run, line: line, headsign: nil, trainNumber: nil, from: leg.from, to: leg.to, departure: leg.departure,
            arrival: leg.arrival, state: .timetable, knownAt: now, board: board, alight: alight, walkAfter: 0,
            keepsConnections: true)
        return try await journey.taking(other, forRideAt: 3, trip: trip, of: request, at: now, walk: noWalk)?.legs[3].path
    }
    #expect(try await path(from: 0, to: 1) == Array(shape.prefix(11)))
    #expect(try await path(from: 1, to: 3)?.count == 22)
    #expect(try await path(from: 3, to: 4) == Array(shape.suffix(11)))
}
