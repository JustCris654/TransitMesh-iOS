import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

/// The last walk out and the first one back are outside the visit. The first proposed return misses it by a second.
@Test func aVisitAcrossMidnight() async throws {
    let recording: Transitmesh_V1_PlanRoundTripResponse = try await message(recorded: "round-trip")
    let group = try #require(recording.groups.first)
    let outbound = group.outbound
    #expect(
        group.returns.map(\.departure) == [
            "2027-01-03T20:00:00+01:00", "2027-01-03T20:10:00+01:00", "2027-01-03T20:30:00+01:00",
        ])
    let midnight = try Date("2027-01-04T00:00:00+01:00", strategy: .iso8601)
    func leaving(_ index: Int, after seconds: TimeInterval) throws -> Transitmesh_V1_Itinerary {
        var journey = group.returns[index]
        let delta = try midnight.addingTimeInterval(seconds).timeIntervalSince(ServiceTime(rfc3339: journey.departure).instant)
        for leg in journey.legs.indices {
            let time = journey.legs[leg]
            journey.legs[leg].departure = try (ServiceTime(rfc3339: time.departure).instant + delta).formatted(.iso8601)
            journey.legs[leg].arrival = try (ServiceTime(rfc3339: time.arrival).instant + delta).formatted(.iso8601)
        }
        journey.departure = journey.legs[0].departure
        journey.arrival = journey.legs[journey.legs.count - 1].arrival
        return journey
    }
    let returns = try [leaving(0, after: -1), leaving(1, after: 0), leaving(2, after: 900)]
    var answer = Transitmesh_V1_PlanRoundTripResponse()
    answer.outboundFound = true
    let empty = answer
    answer.groups = [
        .with {
            $0.outbound = outbound
            $0.returns = returns
        }
    ]
    answer.warnings = [
        .with {
            $0.code = .graphUnavailable
            $0.feedID = "sta"
        }
    ]
    var bad = answer
    bad.groups[0].returns = [returns[0]]
    let server = FakeServer(
        .message(answer), .message(bad), .message(empty), .error(status: 12, code: nil, message: "unimplemented"),
        .recorded("journeys"))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.49, longitude: 12.24), destination: Coordinate(latitude: 45.49, longitude: 12.5528),
        time: .arrival(midnight - 7200), options: JourneyOptions(avoided: [.tram], maxChanges: 2, maxWalk: 1500, pace: .slow))
    request.originPlace = StopID(feed: "gym", stop: "A")
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.park])
    let plan = try await server.client.roundTrips(request, minimumMinutes: 390)
    let question: Transitmesh_V1_PlanRoundTripRequest = try server.question(0)
    #expect(question.minimumStayS == 23400 && question.outbound == request.wire)
    #expect(plan.silentFeeds == ["sta"] && plan.outboundFound)
    var visit = try #require(plan.groups.first?.visit)
    #expect(visit.earliest.instant == midnight)
    #expect(visit.choices.map(\.departure.instant) == [midnight, midnight + 900])
    let back = visit.request(at: midnight - 60)
    #expect(back.origin == request.destination && back.destination == request.origin)
    #expect(back.originPlace == nil && back.destinationPlace == request.originPlace)
    #expect(back.time == .departure(midnight) && back.options.own == nil)
    #expect(back.options.avoided == [.tram] && back.options.pace == .slow && back.options.maxChanges == 2)
    let later = visit.choices[1]
    visit.choose(later)
    visit = try JSONDecoder().decode(Visit.self, from: JSONEncoder().encode(visit))
    #expect(visit.choices.first == later)
    visit.arrival.instant += 900.1
    #expect(visit.choices.isEmpty && visit.request(at: midnight).time == .departure(midnight + 901))
    await #expect(throws: BackendError.self) { try await server.client.roundTrips(request, minimumMinutes: 390) }
    let noReturn = try await server.client.roundTrips(request, minimumMinutes: 390)
    #expect(noReturn.groups.isEmpty && noReturn.outboundFound)
    await #expect(throws: BackendError.unsupported) { try await server.client.roundTrips(request, minimumMinutes: 390) }
    #expect(try await !server.client.journeys(request).journeys.isEmpty)
    #expect(server.methods == ["PlanRoundTrip", "PlanRoundTrip", "PlanRoundTrip", "PlanRoundTrip", "Plan"])
}

@Test func aRoundTripThroughTheSameParkingPlace() async throws {
    let out: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-own-vehicle")
    let back: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-to-own-vehicle")
    let outbound = try #require(out.itineraries.first { $0.vehicleUse == .park })
    var elsewhere = try #require(back.itineraries.first { $0.vehicleUse == .park })
    let pickup = try #require(elsewhere.legs.firstIndex { $0.hasOwnVehicle })
    elsewhere.legs[pickup].from.parking.parkingID = "another parking place"
    var result = Transitmesh_V1_PlanRoundTripResponse()
    result.outboundFound = true
    result.groups = [
        .with {
            $0.outbound = outbound
            $0.returns = [elsewhere] + back.itineraries
        }
    ]
    let server = FakeServer(.message(result), .message(back))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.492, longitude: 12.16), destination: Coordinate(latitude: 45.478, longitude: 12.255))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard])
    let plan = try await server.client.roundTrips(request, minimumMinutes: 150)
    var visit = try #require(plan.groups.first?.visit)
    #expect(visit.choices.count == back.itineraries.count { $0.vehicleUse == .park })
    let returning = visit.request(at: visit.arrival.instant)
    let own = try #require(returning.options.own)
    #expect(own.uses == [.park] && own.parked?.parkingID == "way/819408016")
    visit.replaceReturns(with: try await server.client.journeys(returning), for: returning)
    let asked: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(asked.ownVehicle.parkingID == "way/819408016")
    #expect(!visit.choices.isEmpty && visit.choices.allSatisfy { $0.use == .park })
    #expect(visit.choices[0].legs.last?.from.coordinate == own.parked?.coordinate)
}

/// A temporary delay leaves a long walk and two buses. The best bus wins even though the walk starts first.
@Test func aReturnAfterADelayAndRecovery() async throws {
    let request = JourneyRequest(
        origin: Coordinate(latitude: 45.49, longitude: 12.24), destination: Coordinate(latitude: 45.49, longitude: 12.5528))
    let server = FakeServer(.recorded("round-trip"))
    let plan = try await server.client.roundTrips(request, minimumMinutes: 150)
    var visit = try #require(plan.groups.first?.visit)
    let original = visit.choices[0]
    let later = visit.choices[1]
    let arrival = visit.arrival
    visit.arrival.instant += 300
    var leg = original.legs[0]
    leg.to = try #require(original.legs.last?.to)
    leg.departure.best = visit.earliest
    leg.arrival.best.instant = visit.earliest.instant + 3300
    let walk = Journey(legs: [leg])
    let answer = JourneyPlan(
        journeys: [walk] + visit.choices, silentFeeds: [], expiredFeeds: [], receivedAt: arrival.instant)
    #expect(answer.journeys.first == walk)
    let search = visit.request(at: arrival.instant)
    var inFlight = visit
    // The delay grows to 15 minutes while the search for a five-minute delay is running.
    inFlight.arrival.instant += 600
    inFlight.replaceReturns(with: answer, for: search)
    #expect(!inFlight.choices.contains(later))
    inFlight.arrival.instant -= 600
    #expect(inFlight.choices.first == later)
    inFlight.arrival = arrival
    #expect(inFlight.choices.prefix(2) == [original, later])
    visit.replaceReturns(with: answer, for: search)
    #expect(visit.choices.first == later)
    #expect(!visit.choices.contains(original))
    visit.arrival = arrival
    #expect(visit.choices.first == original)

    // The confirmation for the walk is still open while the estimate changes.
    visit.arrival.instant += 420
    let chosen = visit.choose(walk)
    #expect(chosen)
    #expect(visit.choices.first?.departure == visit.earliest)
    let now = visit.earliest.instant + 3600
    let moved = try #require(visit.leavingNow(at: now))
    #expect(moved.choices.first?.departure.instant == now)
    #expect(moved.arrival == visit.arrival)
}

/// A visit that starts at 01:30 on the spring transition ends at 05:00 after two and a half elapsed hours.
/// A walk back has no timetable, so a later arrival can move it without another search.
@Test func aVisitWhenTheClocksChange() throws {
    let a = LegEnd(kind: .requested, name: "Casa", coordinate: Coordinate(latitude: 45.49, longitude: 12.24))
    let b = LegEnd(kind: .requested, name: "Palestra", coordinate: Coordinate(latitude: 45.49, longitude: 12.25))
    func walk(from start: LegEnd, to end: LegEnd, at time: ServiceTime) -> Journey {
        var arrival = time
        arrival.instant += 600
        let leg = Leg(
            kind: .walk([]), from: start, to: end, departure: RunTime(best: time), arrival: RunTime(best: arrival),
            distance: 780, path: [start.coordinate, end.coordinate])
        return Journey(legs: [leg])
    }
    let out = walk(from: a, to: b, at: try ServiceTime(rfc3339: "2027-03-28T01:20:00+01:00"))
    let ready = try ServiceTime(rfc3339: "2027-03-28T05:00:00+02:00")
    let request = JourneyRequest(origin: a.coordinate, destination: b.coordinate)
    var visit = try #require(
        Visit(outbound: out, from: request, minimumMinutes: 150, returns: [walk(from: b, to: a, at: ready)]))
    #expect(visit.earliest == ready)
    let later = try #require(out.moved(to: out.departure.instant + 31, exact: true))
    visit.arrival = try #require(later.arrival)
    #expect(visit.choices.first?.departure.instant == ready.instant + 31)
    #expect(visit.choices.first?.arrival?.instant == ready.instant + 631)
}
