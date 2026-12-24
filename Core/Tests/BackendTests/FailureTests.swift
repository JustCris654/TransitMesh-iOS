import Domain
import Foundation
import Testing

@testable import Backend

@Test(arguments: [
    (FakeServer.Answer.failure(.notConnectedToInternet), BackendError.offline),
    (.failure(.timedOut), .unreachable),
    (.http(status: 502, type: "text/html", body: Data("<h1>Bad Gateway</h1>".utf8)), .unreachable),
    // The login page of a Wi-Fi.
    (.http(status: 200, type: "text/html", body: Data("<h1>Welcome</h1>".utf8)), .unreachable),
    (.http(status: 200, type: "application/grpc-web+proto", body: recorded("board").dropLast(40)), .unreachable),
    (.http(status: 200, type: "application/grpc-web+proto", body: recorded("board").prefix(3)), .unreachable),
    (.http(status: 200, type: "application/grpc-web+proto", body: Data()), .unreachable),
    (.error(status: 14, code: "not_ready", message: "core is still loading"), .starting),
    (.error(status: 14, code: "graph_unavailable", message: ""), .timetablesUnavailable),
    (
        .error(status: 9, code: "outside_coverage", message: "destination%20is%20more%20than%20500%20m"),
        .outsideCoverage(.destination)
    ),
    (.error(status: 9, code: "date_out_of_range", message: ""), .dateOutOfRange(nil)),
    (
        .error(
            status: 9, code: "date_out_of_range",
            message: "departure%20date%202027-06-15%20is%20outside%20the%20timetable%20validity%202026-11-20..2027-01-22,"
                + "%202026-10-28..2027-04-30"),
        .dateOutOfRange("2026-10-28"..."2027-04-30")
    ),
    (.error(status: 5, code: "not_found", message: ""), .notFound),
    (.error(status: 12, code: nil, message: ""), .unsupported),
    (.error(status: 13, code: "internal", message: ""), .unreachable),
    // Of a proxy that has too much to do, and of the backend for a question that is too large.
    (.error(status: 8, code: nil, message: ""), .unreachable),
    (.error(status: 8, code: "payload_too_large", message: ""), .broken("payload_too_large: ")),
    (
        .error(status: 3, code: "invalid_request", message: "window_s%20%C3%A8%20100%"),
        .broken("invalid_request: window_s%20%C3%A8%20100%")
    ),
    (.error(status: 3, code: "invalid_request", message: "%C3%A8 negative"), .broken("invalid_request: è negative")),
])
func failures(answer: FakeServer.Answer, error: BackendError) async {
    await #expect(throws: error) {
        try await FakeServer(answer).client.departures(
            from: [StopID(feed: "sta", stop: "1")], start: nil, window: .seconds(60), perLine: nil)
    }
}

@Test func aLostConnectionIsTriedOnceMore() async throws {
    let server = FakeServer(.failure(.networkConnectionLost), .recorded("search"))
    #expect(try await server.client.places(named: "merano", near: nil, limit: 5).places.count == 5)

    let lost = FakeServer(.failure(.networkConnectionLost), .failure(.networkConnectionLost), .recorded("search"))
    await #expect(throws: BackendError.unreachable) { try await lost.client.places(named: "merano", near: nil, limit: 5) }
    #expect(lost.methods.count == 2)
}

@Test(.timeLimit(.minutes(1))) func aSearchThatNobodyWaitsFor() async throws {
    let server = FakeServer(.silence)
    let search = Task { try await server.client.places(named: "merano", near: nil, limit: 5) }
    try await server.waitForRequests(1)
    search.cancel()
    try await server.waitForCancelled(1)
    await #expect(throws: CancellationError.self) { try await search.value }
}

@Test func aBadItemDoesNotTakeTheOthersAway() async throws {
    var recording: Transitmesh_V1_ListDeparturesResponse = try await message(recorded: "board")
    let stop = StopID(feed: recording.stops[0].stop.feedID, stop: recording.stops[0].stop.stopID)
    recording.stops = [recording.stops[0]]
    recording.stops[0].departures[0].departure = "2026-12-23 10:00"
    let count = recording.stops[0].departures.count
    let board = try await FakeServer(.message(recording)).client.departures(
        from: [stop], start: nil, window: .seconds(3600), perLine: nil)
    #expect(board.departures.count == count - 1)

    // When none is good, an empty board would say that nothing leaves.
    recording.routes = []
    let server = FakeServer(.message(recording))
    await #expect(throws: BackendError.broken("no good (StopID, Transitmesh_V1_StopDeparture)")) {
        try await server.client.departures(from: [stop], start: nil, window: .seconds(3600), perLine: nil)
    }

    // Without its line on the map a trip still has its times.
    var damaged: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip")
    damaged.geometry.points.removeLast()
    let trip = try await FakeServer(.message(damaged)).client.trip(RunID(feed: "actv-nav", trip: "1", serviceDate: "2026-12-23"))
    #expect(trip.path.isEmpty && trip.calls.count == damaged.stopTimes.count)
}

/// A gzip header can carry more than what our backend writes today: here an extra field, a name and a comment.
@Test func gzipHeaderWithAllItsFields() async throws {
    let recording = recorded("search")
    let length = recording[1..<5].reduce(0) { $0 << 8 | Int($1) }
    var message = recording[5..<5 + length]
    message[message.startIndex + 3] = 4 | 8 | 16
    message.insert(contentsOf: [2, 0, 0xAA, 0] + Data("name\0comment\0".utf8), at: message.startIndex + 10)
    let body = frame(message, flags: 1) + recording[(5 + length)...]
    let server = FakeServer(.http(status: 200, type: "application/grpc-web+proto", body: body))
    #expect(try await server.client.places(named: "merano", near: nil, limit: 5).places.count == 5)
}
