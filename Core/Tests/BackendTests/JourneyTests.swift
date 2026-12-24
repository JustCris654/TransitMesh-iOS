import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

@Test @MainActor func journeysWithChanges() async throws {
    var recording: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys")
    recording.warnings = [
        .with {
            $0.code = .graphUnavailable
            $0.feedID = "actv-aut"
        },
        .with {
            $0.code = .graphOutOfRange
            $0.feedID = "sta"
        },
    ]
    // Whether a ride is in real time depends on the hour of the recording: here one is, and 3 minutes late.
    let ride = try #require(recording.itineraries[0].legs.firstIndex { $0.hasRoute })
    let departure = try ServiceTime(rfc3339: recording.itineraries[0].legs[ride].departure)
    recording.itineraries[0].legs[ride].realtimeState = .updated
    recording.itineraries[0].legs[ride].scheduledDeparture = (departure.instant - 180).formatted(.iso8601)
    let boat = try #require(recording.itineraries[0].legs.lastIndex { $0.hasRoute })
    recording.itineraries[0].legs[boat].tightChange = true
    let server = FakeServer(.message(recording))
    let arrival = Date(timeIntervalSince1970: 1_798_000_000)
    let request = JourneyRequest(
        origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369),
        time: .arrival(arrival), options: JourneyOptions(avoided: [.tram, .bicycle], maxChanges: 2, maxWalk: 1500, pace: .fast))
    let plan = try await server.client.journeys(request)

    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.departure == "2026-12-23T04:26:40Z")
    #expect(question.arriveBy)
    #expect(question.avoidModes == [.tram])
    #expect(question.sharingModes.isEmpty)
    #expect(question.maxTransfers == 2)
    #expect(question.maxAccessM == 1500)
    #expect(question.walkSpeedMps == 1.7)
    #expect(question.legAlternatives && question.walkSteps)
    #expect(server.requests[0].timeoutInterval == 20)
    #expect(server.client.session.configuration.timeoutIntervalForResource == 30)

    #expect(plan.journeys.count >= 3)
    let now = arrival - 7200
    for (journey, wire) in zip(plan.journeys, recording.itineraries) {
        #expect(journey.arrival == (try ServiceTime(rfc3339: wire.arrival)))
        #expect(abs((journey.minutes ?? 0) * 60 - Int(wire.durationS)) < 60 && journey.changes.count == Int(wire.transfers))
        for change in journey.changes {
            #expect(change.spare >= 60 && change.walking == journey.legs[change.ride - 1].duration)
            let next = journey.next(insteadOfRideAt: change.ride, at: now)
            #expect(next.map { $0.departure.best > journey.legs[change.ride].departure.best } ?? true)
        }
        #expect(journey.legs.first?.from.kind == .requested)
        #expect(journey.legs.last?.to.kind == .requested)
        for (leg, next) in zip(journey.legs, journey.legs.dropFirst()) {
            #expect(leg.to == next.from)
            #expect(leg.arrival.best <= next.departure.best)
        }
    }
    let change = try #require(plan.journeys[0].changes.first)
    #expect(change.ride == boat && change.verdict == .tight)
    #expect(plan.journeys[0].next(insteadOfRideAt: boat, at: now) == plan.journeys[0].legs[boat].ride?.alternatives.first)
    #expect(plan.journeys[1].changes.map(\.verdict) == [.safe])
    let legs = plan.journeys.flatMap(\.legs)
    #expect(Set(legs.map(\.mode)).isSuperset(of: [.walk, .ferry]))
    #expect(legs.allSatisfy { $0.path.count > 1 && $0.path[0].distance(to: $0.from.coordinate) < 200 })
    #expect(legs.allSatisfy { $0.path[$0.path.count - 1].distance(to: $0.to.coordinate) < 200 })

    let rides = legs.compactMap { leg in if case .ride(let ride) = leg.kind { (leg, ride) } else { nil } }
    #expect(rides.allSatisfy { $0.0.departure.scheduled != nil })
    #expect(rides.contains { $0.1.state == .live && $0.0.departure.delayMinutes == 3 })
    #expect(rides.contains { !$0.1.passes.isEmpty })
    let alternative = try #require(rides.flatMap(\.1.alternatives).first)
    #expect(alternative.departure.best < alternative.arrival.best)
    #expect(
        rides.flatMap(\.1.alternatives).map(\.keepsConnections)
            == recording.itineraries.flatMap(\.legs).flatMap(\.alternatives).map(\.keepsConnections))
    for leg in legs {
        guard case .walk(let steps) = leg.kind else { continue }
        #expect(steps.first?.action == .depart && steps.last?.action == .arrive)
        #expect(steps.map(\.distance).reduce(0, +) == leg.distance)
        #expect(steps.allSatisfy { leg.path.indices.contains($0.start) })
    }
    #expect(legs.contains { if case .walk(let steps) = $0.kind { steps.contains { $0.name != nil } } else { false } })
    #expect(plan.silentFeeds == ["actv-aut"] && plan.expiredFeeds == ["sta"])
    // Complete on its own: it can be saved and read again.
    #expect(try JSONDecoder().decode(JourneyPlan.self, from: JSONEncoder().encode(plan)) == plan)
}

@Test func journeysFromOnBoard() async throws {
    let server = FakeServer(.recorded("journeys"))
    let venice = Coordinate(latitude: 45.44, longitude: 12.32)
    var request = JourneyRequest(origin: venice, destination: venice)
    request.onBoard = .init(run: RunID(feed: "actv-aut", trip: "4L-1", serviceDate: "2026-12-23"), nextStop: 5)
    _ = try await server.client.journeys(request)
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.onBoard.feedID == "actv-aut" && question.onBoard.tripID == "4L-1")
    #expect(question.onBoard.serviceDate == "2026-12-23" && question.onBoard.nextIndex == 5)
}

@Test func journeyByBicycleAndTrain() async throws {
    let server = FakeServer(.recorded("journey-shared"))
    let origin = Coordinate(latitude: 43.7096, longitude: 13.2099)
    let ancona = Coordinate(latitude: 43.607, longitude: 13.497)
    let plan = try await server.client.journeys(
        JourneyRequest(origin: origin, destination: ancona, options: JourneyOptions(shared: [.bicycle])))
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.sharingModes == [.bicycle])
    #expect(question.departure.isEmpty && !question.arriveBy && !question.hasMaxTransfers)

    let journey = try #require(plan.journeys.first { $0.legs.contains { $0.mode == .bicycle } })
    let index = try #require(journey.legs.firstIndex { $0.mode == .bicycle })
    guard case .shared(let rental) = journey.legs[index].kind else { throw BackendError.notFound }
    #expect(rental.systemID == "nextbike-senigallia")
    #expect(rental.vehicleID == nil && !rental.isMotorized)
    #expect(rental.link?.scheme == "https")
    // The walks before and after end at the same stations, though only the ride names their system.
    guard case .station(let taken) = journey.legs[index - 1].to.kind else { throw BackendError.notFound }
    #expect(taken.system == rental.systemID)
    #expect(journey.legs[index].from == journey.legs[index - 1].to)
    #expect(journey.legs[index].to == journey.legs[index + 1].from)
    #expect(journey.legs[index].departure.scheduled == nil)
    let trains = journey.legs.compactMap { leg in if case .ride(let ride) = leg.kind { ride } else { nil } }
    #expect(trains.contains { $0.line.mode == .rail && $0.trainNumber != nil })
}

@Test @MainActor func sharedVehiclesAndStations() async throws {
    let everywhere = Area(south: 43, west: 9, north: 46, east: 14)
    let server = FakeServer(.recorded("shared-vehicles"), .recorded("sharing-stations"), .recorded("sharing-stations"))
    let vehicles = try await server.client.sharedVehicles(in: everywhere, modes: [.bicycle, .bus])
    let question: Transitmesh_V1_ListSharingVehiclesRequest = try server.question(0)
    #expect(question.modes == [.bicycle])
    #expect(vehicles.count > 1)
    #expect(vehicles.allSatisfy { $0.rental.mode == .bicycle && $0.rental.vehicleID != nil && $0.rental.link != nil })

    let stations = try await server.client.sharingStations(in: everywhere, modes: [.bicycle])
    #expect(stations.contains { $0.available[.bicycle, default: 0] > 0 && $0.isRenting && $0.freeDocks != nil })

    #expect(try await server.client.sharingStation(stations[1].id, at: stations[1].coordinate) == stations[1])

    // No kind of vehicle is none, not all as an empty filter says to the backend.
    #expect(try await server.client.sharedVehicles(in: everywhere, modes: []).isEmpty)
    #expect(server.methods.count == 3)
}
