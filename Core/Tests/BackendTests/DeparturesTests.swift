import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

/// Asked on the main actor, as the app does: an answer that is converted there stops the test. So do other flows.
@Test @MainActor func boardOfAWholeStation() async throws {
    // The recording, with a run that is 3 minutes late, one that is canceled and a feed that does not answer.
    var recording: Transitmesh_V1_ListDeparturesResponse = try await message(recorded: "board")
    let departure = try ServiceTime(rfc3339: recording.stops[0].departures[0].departure)
    recording.stops[0].departures[0].realtimeState = .updated
    recording.stops[0].departures[0].scheduledDeparture = (departure.instant - 180).formatted(.iso8601)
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
    let late = try #require(board.departures.first { $0.run.trip == recording.stops[0].departures[0].tripID })
    #expect(late.state == .live && late.time.best == departure && late.time.best.offset == 3600)
    #expect(late.time.delayMinutes == 3)
    #expect(board.silentFeeds == ["actv-aut"])
    #expect(board.expiredFeeds == ["sta"])
}

@Test func anAddedRunIsTheSameInEveryAnswer() async throws {
    let recording: Transitmesh_V1_ListDeparturesResponse = try await message(recorded: "board")
    let stop = StopID(feed: recording.stops[0].stop.feedID, stop: recording.stops[0].stop.stopID)
    // A circular line: it leaves twice from the stop, each time a bit later than predicted before.
    func answer(_ times: String...) -> FakeServer.Answer {
        var answer = recording
        answer.stops = [recording.stops[0]]
        answer.stops[0].departures = times.map { time in
            var departure = recording.stops[0].departures[0]
            departure.realtimeState = .added
            departure.clearScheduledDeparture()
            departure.departure = "2026-12-23T\(time):00+01:00"
            return departure
        }
        return .message(answer)
    }
    let server = FakeServer(answer("10:21", "10:51"), answer("10:22", "10:53"), answer("10:54"))
    var ids: [[Departure.ID]] = []
    for _ in 0..<3 {
        let board = try await server.client.departures(from: [stop], start: nil, window: .seconds(3600), perLine: nil)
        ids.append(board.departures.map(\.id))
    }
    #expect(ids[0][0] != ids[0][1])
    #expect(ids[1] == ids[0])
    #expect(ids[2] == [ids[0][1]])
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

@Test @MainActor func tripOfADepartureOfTheBoard() async throws {
    var recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip")
    recording.stopTimes[1].realtimeState = .canceled
    recording.stopTimes[2].scheduledArrival = "2026-12-23T18:32:00+01:00"
    recording.stopTimes[2].scheduledDeparture = "2026-12-23T18:33:00+01:00"
    recording.stopTimes[2].arrival = "2026-12-23T18:34:00+01:00"
    recording.stopTimes[2].departure = "2026-12-23T18:36:00+01:00"
    let server = FakeServer(.recorded("board"), .message(recording))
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
    #expect(call.departure.scheduled == departure.time.scheduled)
    #expect(trip.calls.indices.filter { trip.calls[$0].state == .canceled } == [1])
    #expect(trip.calls[2].arrival.delayMinutes == 2 && trip.calls[2].departure.delayMinutes == 3)
    let (first, last) = (try #require(trip.path.first), try #require(trip.path.last))
    #expect(first.distance(to: trip.calls[0].stop.coordinate) < 200)
    #expect(last.distance(to: trip.calls[trip.calls.count - 1].stop.coordinate) < 200)
}

@Test @MainActor func vehiclesInSight() async throws {
    let server = FakeServer(.recorded("vehicles"))
    let venice = Area(south: 45.41, west: 12.31, north: 45.445, east: 12.37)
    let vehicles = try await server.client.vehicles(in: venice)
    #expect(vehicles.count > 1)
    #expect(vehicles.allSatisfy { venice.contains($0.coordinate) })
    #expect(vehicles.contains { $0.run != nil && $0.line != nil && $0.bearing != nil && $0.label != nil })
}
