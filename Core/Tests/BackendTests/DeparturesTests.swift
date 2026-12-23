import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

@Test func boardOfAWholeStation() async throws {
    // The recording, with a run that is canceled and a feed that does not answer.
    var recording: Transitmesh_V1_ListDeparturesResponse = try await message(recorded: "board")
    let place = recording.stops.map { StopID(feed: $0.stop.feedID, stop: $0.stop.stopID) }
    let canceled = recording.stops[0].departures[1]
    recording.stops[0].departures[1].realtimeState = .canceled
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
    let server = FakeServer(.message(recording))
    let board = try await server.client.departures(
        from: place, start: Date(timeIntervalSince1970: 1_798_000_000), window: .seconds(3600), perLine: 3)

    let question: Transitmesh_V1_ListDeparturesRequest = try server.question(0)
    #expect(question.stops.count == place.count)
    #expect(question.from == "2026-12-23T04:26:40Z")
    #expect(question.windowS == 3600)
    #expect(question.maxPerLine == 3)

    #expect(board.departures.count == recording.stops.map(\.departures.count).reduce(0, +))
    #expect(Set(board.departures.map(\.id)).count == board.departures.count)
    #expect(board.departures.map(\.time.best) == board.departures.map(\.time.best).sorted())
    #expect(Set(board.departures.map(\.run.feed)) == ["actv-nav", "actv-aut"])
    #expect(board.departures.allSatisfy { place.contains($0.stop) && $0.line.shortName != nil && $0.line.color != nil })
    #expect(board.departures.filter { $0.state == .canceled }.map(\.run.trip) == [canceled.tripID])
    let live = try #require(board.departures.first { $0.state == .live })
    #expect(live.time.scheduled != nil && live.time.best.offset == 3600)
    #expect(board.silentFeeds == ["actv-aut"])
    #expect(board.expiredFeeds == ["sta"])
}

@Test func moreStopsThanOneRequestTakes() async throws {
    let server = FakeServer(.recorded("board"), .recorded("board-alerts"))
    let stops = (0..<201).map { StopID(feed: "sta", stop: "\($0)") }
    let board = try await server.client.departures(from: stops, start: nil, window: .seconds(3600), perLine: nil)

    let questions: [Transitmesh_V1_ListDeparturesRequest] = [try server.question(0), try server.question(1)]
    #expect(questions.map(\.stops.count).sorted() == [1, 200])
    #expect(questions.allSatisfy { $0.from.isEmpty && !$0.hasMaxPerLine })
    #expect(Set(board.departures.map(\.run.feed)).isSuperset(of: ["actv-nav", "sta"]))
    #expect(board.departures.map(\.time.best) == board.departures.map(\.time.best).sorted())
    let alert = try #require(board.alerts.first)
    #expect(alert.id.feed == "sta" && !alert.header.isEmpty && alert.startsAt != nil)
}

@Test func tripOfADepartureOfTheBoard() async throws {
    let recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip")
    let server = FakeServer(.recorded("board"), .recorded("trip"))
    let board = try await server.client.departures(
        from: [StopID(feed: "actv-nav", stop: "5031")], start: nil, window: .seconds(3600), perLine: nil)
    let departure = try #require(board.departures.first { $0.run.trip == recording.trip.tripID })
    let trip = try await server.client.trip(departure.run)

    let question: Transitmesh_V1_GetTripRequest = try server.question(1)
    #expect(question.tripID == departure.run.trip)
    #expect(question.date == departure.run.serviceDate)
    #expect(trip.line == departure.line)
    #expect(trip.state == .live)
    let call = try #require(trip.calls.first { $0.stop.id == departure.stop })
    // The time of the timetable comes as seconds of the day here, and as a time in the board.
    #expect(call.departure.scheduled == departure.time.scheduled)
    let first = try #require(trip.path.first)
    #expect(first.distance(to: trip.calls[0].stop.coordinate) < 200)
}

@Test func timetableOfTheNightWhenTheClocksChange() async throws {
    var recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip")
    let times = [("2027-03-28T01:30:00+01:00", 9000), ("2027-03-28T10:00:00+02:00", 36000)]
    recording.stopTimes = zip(recording.stopTimes, times).map { call, time in
        var call = call
        (call.arrival, call.departure) = (time.0, time.0)
        (call.arrivalS, call.departureS) = (Int32(time.1), Int32(time.1))
        return call
    }
    let trip = try await FakeServer(.message(recording)).client.trip(
        RunID(feed: "actv-nav", trip: recording.trip.tripID, serviceDate: "2027-03-28"))
    #expect(trip.calls.map(\.departure.delayMinutes) == [0, 0])
}

@Test func vehiclesInSight() async throws {
    let server = FakeServer(.recorded("vehicles"))
    let venice = Area(south: 45.41, west: 12.31, north: 45.445, east: 12.37)
    let vehicles = try await server.client.vehicles(in: venice)
    #expect(vehicles.count > 1)
    #expect(vehicles.allSatisfy { venice.contains($0.coordinate) })
    #expect(vehicles.contains { $0.run != nil && $0.line != nil && $0.bearing != nil && $0.label != nil })
}
