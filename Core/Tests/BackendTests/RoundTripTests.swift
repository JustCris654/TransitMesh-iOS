import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

/// The last walk out and the first one back are outside the visit. The first proposed return misses it by a second.
@Test func aVisitAcrossMidnight() async throws {
    let recording: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys")
    var outbound = recording.itineraries[0]
    let end = outbound.legs.count - 1
    outbound.legs[end].arrival = "2026-12-23T20:55:01+01:00"
    let midnight = try Date("2026-12-24T00:00:00+01:00", strategy: .iso8601)
    func leaving(_ index: Int, after seconds: TimeInterval) throws -> Transitmesh_V1_Itinerary {
        var journey = recording.itineraries[index]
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
    let returns = try [leaving(0, after: 0), leaving(1, after: 1), leaving(2, after: 901)]
    var answer = Transitmesh_V1_PlanRoundTripResponse()
    answer.outboundFound = true
    let empty = answer
    answer.groups = [
        .with {
            $0.outbound = outbound; $0.returns = returns
        }
    ]
    answer.warnings = [
        .with {
            $0.code = .graphUnavailable; $0.feedID = "sta"
        }
    ]
    var bad = answer
    bad.groups[0].returns = [returns[0]]
    let server = FakeServer(
        .message(answer), .message(bad), .message(empty), .error(status: 12, code: nil, message: "unimplemented"),
        .recorded("journeys"))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369),
        time: .arrival(midnight - 7200), options: JourneyOptions(avoided: [.tram], maxChanges: 2, maxWalk: 1500, pace: .slow))
    request.originPlace = StopID(feed: "actv-aut", stop: "646")
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.park])
    let plan = try await server.client.roundTrips(request, minimumMinutes: 185)
    let question: Transitmesh_V1_PlanRoundTripRequest = try server.question(0)
    #expect(question.minimumStayS == 11100 && question.outbound == request.wire)
    #expect(plan.silentFeeds == ["sta"] && plan.outboundFound)
    var visit = try #require(plan.groups.first?.visit)
    #expect(visit.earliest.instant == midnight + 1)
    #expect(visit.choices.map(\.departure.instant) == [midnight + 1, midnight + 901])
    let back = visit.request(at: midnight - 60)
    #expect(back.origin == request.destination && back.destination == request.origin)
    #expect(back.originPlace == nil && back.destinationPlace == request.originPlace)
    #expect(back.time == .departure(midnight + 1) && back.options.own == nil)
    #expect(back.options.avoided == [.tram] && back.options.pace == .slow && back.options.maxChanges == 2)
    let later = visit.choices[1]
    visit.choose(later)
    visit = try JSONDecoder().decode(Visit.self, from: JSONEncoder().encode(visit))
    #expect(visit.choices.first == later)
    visit.arrival.instant += 900.1
    #expect(visit.choices.isEmpty && visit.request(at: midnight).time == .departure(midnight + 902))
    await #expect(throws: BackendError.self) { try await server.client.roundTrips(request, minimumMinutes: 185) }
    let noReturn = try await server.client.roundTrips(request, minimumMinutes: 185)
    #expect(noReturn.groups.isEmpty && noReturn.outboundFound)
    await #expect(throws: BackendError.unsupported) { try await server.client.roundTrips(request, minimumMinutes: 185) }
    #expect(try await !server.client.journeys(request).journeys.isEmpty)
    #expect(server.methods == ["PlanRoundTrip", "PlanRoundTrip", "PlanRoundTrip", "PlanRoundTrip", "Plan"])
}

@Test func aRoundTripThroughTheSameParkingPlace() async throws {
    let out: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-own-vehicle")
    let back: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-to-own-vehicle")
    let outbound = try #require(out.itineraries.first { $0.vehicleUse == .park })
    var result = Transitmesh_V1_PlanRoundTripResponse()
    result.outboundFound = true
    result.groups = [
        .with {
            $0.outbound = outbound; $0.returns = back.itineraries
        }
    ]
    let server = FakeServer(.message(result), .message(back))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.492, longitude: 12.16), destination: Coordinate(latitude: 45.478, longitude: 12.255))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard])
    let plan = try await server.client.roundTrips(request, minimumMinutes: 150)
    var visit = try #require(plan.groups.first?.visit)
    let returning = visit.request(at: visit.arrival.instant)
    let own = try #require(returning.options.own)
    #expect(own.uses == [.park] && own.parked?.parkingID == "way/819408016")
    visit.replaceReturns(with: try await server.client.journeys(returning))
    let asked: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(asked.ownVehicle.parkingID == "way/819408016")
    #expect(!visit.choices.isEmpty && visit.choices.allSatisfy { $0.use == .park })
    #expect(visit.choices[0].legs.last?.from.coordinate == own.parked?.coordinate)
}
