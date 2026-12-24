import Domain
import Foundation
import Testing

@testable import Backend

/// The search of the recording `journeys-places`: from Mestre Centro to San Marco, two places with many stops. Its first
/// journey is a bus and a boat, without a walk before and after them.
private let request = {
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.493145, longitude: 12.245958),
        destination: Coordinate(latitude: 45.433342, longitude: 12.342007))
    request.originPlace = StopID(feed: "actv-aut", stop: "646")
    request.destinationPlace = StopID(feed: "actv-nav", stop: "5013")
    return request
}()

/// The run of another departure, with the times that it was offered with.
private func trip(of other: Ride.Alternative, at now: Date) -> Trip {
    Trip(
        run: other.run, line: other.line, headsign: nil,
        calls: (0...other.alight).map { index in
            let (end, time) = index > other.board ? (other.to, other.arrival) : (other.from, other.departure)
            return Trip.Call(
                stop: Stop(id: StopID(feed: "f", stop: "s"), name: end.name, coordinate: end.coordinate), arrival: time,
                departure: time, state: .timetable)
        }, path: [], state: .timetable, alerts: [], receivedAt: now)
}

private func noWalk(from start: LegEnd, to end: LegEnd) throws -> Leg { throw BackendError.notFound }

@Test func aJourneyBetweenTwoPlaces() async throws {
    let server = FakeServer(.recorded("journeys-places"))
    let plan = try await server.client.journeys(request)
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.fromPlace.stopID == "646" && question.toPlace.stopID == "5013" && question.hasFrom && question.hasTo)
    // Without them the request is the one of a page that was saved before there were places.
    let points = JourneyRequest(origin: request.origin, destination: request.destination)
    let saved = try JSONEncoder().encode(points)
    #expect(
        try !String(decoding: saved, as: UTF8.self).contains("Place")
            && JSONDecoder().decode(JourneyRequest.self, from: saved) == points)
    #expect(!points.wire.hasFromPlace && !points.wire.hasToPlace)

    // The bus leaves and the boat arrives at stops that are the ends: nothing to walk there. From another stop there is.
    let journey = plan.journeys[0]
    #expect(journey.startsAtStop && journey.endsAtStop && journey.rides == [1, 3])
    #expect(journey.departure == journey.legs[1].departure.best && journey.arrival == journey.legs[3].arrival.best)
    #expect(journey.walking == journey.legs[2].duration)
    #expect(plan.journeys.contains { !$0.startsAtStop && $0.endsAtStop })

    // So does a refresh know that nobody has to walk from another pier of San Marco.
    let refresh = journey.question(of: journey.rides, from: request, alternatives: true, at: journey.departure.instant - 60)
    #expect(refresh.toPlace == question.toPlace && refresh.to == question.to && refresh.rides.last?.walkAfterS == 0)
}

/// Whoever starts at a stop leaves with the vehicle, and not at the time of the plan.
@Test func theFirstVehicleOfAPlace() async throws {
    let planned = try await FakeServer(.recorded("journeys-places")).client.journeys(request).journeys[0]
    let departure = planned.departure.instant
    func updated(_ journey: Journey, leaving late: TimeInterval, at now: Date) -> Journey {
        let leg = journey.legs[1]
        func time(_ time: RunTime, _ late: TimeInterval) -> ServiceTime {
            ServiceTime(instant: (time.scheduled ?? time.best).instant + late, offset: time.best.offset)
        }
        let stops = (0...(leg.ride?.passes.count ?? 0) + 1).map { index in
            let moment = time(index == 0 ? leg.departure : leg.arrival, late)
            return RideNews.Stop(arrival: moment, departure: moment, state: .live, newPlatform: nil)
        }
        let news = RideNews(
            state: .live, scheduledDeparture: leg.departure.scheduled, scheduledArrival: leg.arrival.scheduled, stops: stops,
            vehicle: nil, alerts: [], change: nil, alternatives: [])
        return journey.updated(
            with: JourneyNews(rides: leg.ride.map { [$0.id: .ride(news)] } ?? [:], askedAt: now, hasAlternatives: true))
    }
    // Late, also when its time has passed: nobody has left before it.
    var journey = updated(planned, leaving: 120, at: departure - 60)
    #expect(journey.departure.instant == departure + 120)
    journey = updated(journey, leaving: 240, at: departure + 130)
    #expect(journey.departure.instant == departure + 240 && journey.startsAtStop && journey.obstacle == nil)
    // It has left some seconds before the last time that was known, or long before: who came for that one may not be on it.
    #expect(updated(journey, leaving: 215, at: departure + 250).maybeMissedRide == 1)
    #expect(updated(journey, leaving: 150, at: departure + 250).obstacle?.reason == .missed)
    #expect(updated(journey, leaving: 250, at: departure + 260).maybeMissedRide == nil)
}

@Test func anotherDepartureOfAPlace() async throws {
    var journey = try await FakeServer(.recorded("journeys-places")).client.journeys(request).journeys[0]
    let now = journey.departure.instant - 300
    // A boat to another pier of San Marco: that one is the end too, and nobody has to walk from there.
    let boat = try #require(journey.legs[3].ride?.alternatives.first { $0.to.kind != journey.legs[3].to.kind })
    var walks: [LegEnd] = []
    let taken = try #require(
        try await journey.taking(boat, forRideAt: 3, trip: trip(of: boat, at: now), of: request, at: now) { start, end in
            walks += [start, end]
            var walk = journey.legs[2]
            (walk.from, walk.to) = (start, end)
            return walk
        })
    // Only the way to its own pier is asked for.
    #expect(walks == [journey.legs[1].to, boat.from])
    #expect(taken.endsAtStop && taken.legs[4].from == boat.to && taken.legs[4].to.coordinate == boat.to.coordinate)
    #expect(taken.arrival == boat.arrival.best && journey.arrival(with: boat, insteadOfRideAt: 3) == taken.arrival)
    #expect(taken.legs[4].to.kind == .requested)

    // Another bus of the first place leaves from another stop: it starts there. Who should be at the old stop by now walks.
    var ride = try #require(journey.legs[1].ride)
    ride.alternatives[0].from.kind = .stop(StopID(feed: "actv-aut", stop: "646"))
    ride.alternatives[0].from.coordinate = request.origin
    journey.legs[1].kind = .ride(ride)
    var bus = ride.alternatives[0]
    // With it the boat of the plan is lost. The next one leaves from the other pier, for who has the time to walk there, and
    // the one after it from the pier of the plan.
    #expect(journey.arrival(with: bus, insteadOfRideAt: 1) == boat.arrival.best)
    let boats = try #require(journey.legs[3].ride?.alternatives.map(\.arrival.best))
    let inTime = boat.departure.best.instant - (try #require(boat.walkBefore)) - 60
    for (arrival, boat) in [(inTime, boats[0]), (inTime + 1, boats[1])] {
        bus.arrival.best.instant = arrival
        #expect(journey.arrival(with: bus, insteadOfRideAt: 1) == boat)
    }
    let started = try #require(
        try await journey.taking(bus, forRideAt: 1, trip: trip(of: bus, at: now), of: request, at: now, walk: noWalk))
    #expect(started.startsAtStop && started.departure == bus.departure.best && started.legs[0].to == bus.from)
    #expect(started.legs[0].from.coordinate == request.origin && started.legs[0].from.kind == .requested)
    let late = journey.departure.instant + 60
    let moved = try #require(
        try await journey.taking(bus, forRideAt: 1, trip: trip(of: bus, at: late), of: request, at: late) { start, end in
            var walk = journey.legs[2]
            (walk.from, walk.to) = (start, end)
            return walk
        })
    #expect(!moved.startsAtStop && moved.legs[0] == journey.legs[0] && moved.legs[1].from == journey.legs[1].from)
    #expect(moved.legs[1].departure.best.instant == late && moved.departure == journey.departure)

    // A search for the rest starts where the journey does. Who is at a stop by now, or will be, has to walk to the others of
    // its place, so that one is only a point.
    #expect(journey.search(fromRideAt: 1, toCatch: nil, of: request, at: now) == request)
    for (index, time) in [(1, late), (3, now)] {
        let search = journey.search(fromRideAt: index, toCatch: nil, of: request, at: time)
        #expect(search.origin == journey.legs[index].from.coordinate && search.originPlace == nil)
        #expect(search.destinationPlace == request.destinationPlace)
    }
}

/// What a search finds from the stop where the traveller is: the first bus leaves there, the others from stops to walk to.
@Test func anotherDepartureFromTheStopWhereTheyAre() async throws {
    var journey = try await FakeServer(.recorded("journeys-places")).client.journeys(request).journeys[0]
    let (now, stop) = (journey.departure.instant - 300, journey.legs[1].from)
    let origin = JourneyRequest(origin: stop.coordinate, destination: request.destination)
    var ride = try #require(journey.legs[1].ride)
    ride.alternatives[0].from.kind = .stop(StopID(feed: "actv-aut", stop: "646"))
    ride.alternatives[0].from.coordinate = request.origin
    journey.legs[1].kind = .ride(ride)

    let bus = ride.alternatives[0]
    let taken = try #require(
        try await journey.taking(bus, forRideAt: 1, trip: trip(of: bus, at: now), of: origin, at: now) { start, end in
            var walk = journey.legs[2]
            (walk.from, walk.to) = (start, end)
            return walk
        })
    #expect(!taken.startsAtStop && taken.legs.count == journey.legs.count)
    #expect(taken.legs[0].from == journey.legs[0].from && taken.legs[0].to == bus.from)
    #expect(taken.legs[0].duration == journey.legs[2].duration)
    // Back at the first stop there is no way to ask for.
    let old = try #require(taken.legs[1].ride?.alternatives.first { $0.run == ride.run })
    let back = try await taken.taking(old, forRideAt: 1, trip: trip(of: old, at: now), of: origin, at: now, walk: noWalk)
    #expect(back?.startsAtStop == true && back?.departure == journey.departure)
}
