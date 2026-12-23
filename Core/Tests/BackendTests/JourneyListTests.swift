import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

@Test func earlierAndLaterJourneys() async throws {
    let recording: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys")
    /// An answer with some of the journeys of the recording, and always one on foot.
    func answer(_ journeys: Range<Int>, onFootAt departure: String) -> FakeServer.Answer {
        var answer = recording
        var onFoot = recording.itineraries[0]
        onFoot.legs = [onFoot.legs[0]]
        onFoot.legs[0].departure = departure
        answer.itineraries = recording.itineraries[journeys] + [onFoot]
        return .message(answer)
    }
    let times = recording.itineraries.map { ($0.departure, $0.arrival) }
    let server = FakeServer(
        answer(1..<3, onFootAt: times[1].0), answer(0..<2, onFootAt: times[0].0), answer(2..<5, onFootAt: times[3].0),
        answer(4..<5, onFootAt: times[4].0))
    let request = JourneyRequest(
        origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.417, longitude: 12.369),
        time: .arrival(try ServiceTime(rfc3339: times[2].1).instant), options: JourneyOptions(maxChanges: 2))
    var plan = try await server.client.journeys(request)
    for side in [JourneyPlan.Side.earlier, .later] {
        plan = plan.adding(try await server.client.journeys(try #require(plan.request(for: side, of: request))))
    }

    let earlier: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(earlier.arriveBy && earlier.maxTransfers == 2)
    #expect(try ServiceTime(rfc3339: earlier.departure).instant == ServiceTime(rfc3339: times[1].1).instant - 1)
    let later: Transitmesh_V1_PlanRequest = try server.question(2)
    #expect(!later.arriveBy && later.maxTransfers == 2)
    // The one on foot can leave at any time: it does not say where the list ends.
    #expect(try ServiceTime(rfc3339: later.departure).instant == ServiceTime(rfc3339: times[2].0).instant + 1)

    #expect(plan.journeys.filter { !$0.changes.isEmpty }.map(\.departure) == (try times.map { try ServiceTime(rfc3339: $0.0) }))
    #expect(plan.journeys.map(\.departure) == plan.journeys.map(\.departure).sorted())
    #expect(plan.journeys.count == 6 && Set(plan.journeys.map(\.id)).count == 6)
    // Nothing new on this side: the page can take the button away.
    #expect(plan.adding(try await server.client.journeys(request)).journeys.count == 6)
}
