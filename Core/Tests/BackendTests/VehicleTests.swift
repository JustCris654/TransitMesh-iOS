import Domain
import Foundation
import Testing

@testable import Backend

/// A boat on the Canal Grande, from the answer of the server to where the map draws it at any moment.
@Test @MainActor func aVehicleFollowsTheLineOfItsRun() async throws {
    let server = FakeServer(.recorded("trip-followed"), .recorded("vehicles-of-line"), .recorded("lines"))
    let run = RunID(feed: "actv-nav", trip: "NAV_ACTV_657_269", serviceDate: "2026-12-24")
    let trip = try await server.client.trip(run)
    let first = try #require(try await server.client.vehicles(of: trip.line.id).first { $0.run == run })
    let question: Transitmesh_V1_ListVehiclePositionsRequest = try server.question(1)
    #expect(question.feedID == "actv-nav" && question.routeID == trip.line.id.route && !question.hasBbox)
    // For a vehicle among others, whose answer has only the id of the line.
    #expect(try await server.client.lines(of: "actv-nav").first { $0.id == first.line } == trip.line)

    let stops = trip.calls.map(\.stop)
    let next = try #require(stops.firstIndex { $0.name == "S. Marcuola-Casino' \"A\"" })
    let track = try #require(await Track.made(of: trip.path, stops: stops))
    var motion = VehicleMotion(first, of: trip, track: track)
    let now = first.measuredAt + 40
    #expect(motion.place(at: now).coordinate.distance(to: first.coordinate) < 60)
    #expect(motion.place(at: now).measuredAt == first.measuredAt)
    #expect(motion.nextStop(at: now) == next)

    // Half a minute later it is at the next stop but one: it goes there along the canal, in the time that it took.
    var second = first
    (second.coordinate, second.measuredAt) = (stops[next + 1].coordinate, first.measuredAt + 30)
    motion.take(second, at: now)
    let halfway = motion.place(at: now + 15)
    #expect(halfway.measuredAt == first.measuredAt + 15)
    #expect(trip.path.contains { $0.distance(to: halfway.coordinate) < 30 })
    let ways = [first, second].map { $0.coordinate.distance(to: halfway.coordinate) }
    #expect(ways.allSatisfy { $0 > 50 })
    #expect(try #require(halfway.heading) > 180, "it goes to the west")
    #expect(motion.place(at: now + 15, jumps: true) == motion.place(at: now + 30))
    #expect(motion.place(at: now + 90).coordinate.distance(to: second.coordinate) < 60)
    #expect(motion.nextStop(at: now + 90) == next + 1)

    // An older answer that comes late changes nothing, and a vehicle that stands does not go back and forth.
    motion.take(first, at: now + 91)
    let place = motion.place(at: now + 90)
    second.measuredAt += 30
    second.coordinate.latitude += 0.0002
    second.coordinate.longitude += 0.0002
    motion.take(second, at: now + 91)
    #expect(motion.place(at: now + 200).coordinate.distance(to: place.coordinate) < 1)
    #expect(motion.place(at: now + 200).measuredAt == second.measuredAt)

    // Away from its line it is where it was measured. After minutes without answers nobody knows how it got there.
    second.measuredAt += 200
    second.coordinate = Coordinate(latitude: 45.45, longitude: 12.34)
    motion.take(second, at: now + 300)
    #expect(motion.place(at: now + 300).coordinate == second.coordinate)
    #expect(motion.nextStop(at: now + 300) == nil)

    // A line that comes back to all of its stops, along the same canal: the times tell on which way the boat is.
    var circle = trip
    circle.path += trip.path.reversed()
    let turn = trip.calls[trip.calls.count - 1].departure.best.instant
    circle.calls += trip.calls.reversed().dropFirst().map { call in
        var call = call
        call.departure.best.instant = turn + turn.timeIntervalSince(call.departure.best.instant)
        return call
    }
    let whole = try #require(await Track.made(of: circle.path, stops: circle.calls.map(\.stop)))
    for index in [0, next, circle.calls.count - 1 - next, circle.calls.count - 1] {
        var boat = first
        (boat.coordinate, boat.stop) = (circle.calls[index].stop.coordinate, circle.calls[index].stop.id)
        boat.measuredAt = circle.calls[index].departure.best.instant - 20
        #expect(VehicleMotion(boat, of: circle, track: whole).nextStop(at: boat.measuredAt) == index)
    }

    // Who follows it through the turn never sees it go back, also when the feed does not say its next stop. Before it leaves
    // it moves about at its first stop, and is not at the end of the line for that.
    let away = try #require(circle.path.first { $0.distance(to: circle.path[0]) > 60 })
    for namesStop in [true, false] {
        var boat = first
        (boat.coordinate, boat.stop) = (away, namesStop ? circle.calls[0].stop.id : nil)
        boat.measuredAt = circle.calls[0].departure.best.instant - 60
        var followed = VehicleMotion(boat, of: circle, track: whole)
        for (index, call) in circle.calls.enumerated() {
            (boat.coordinate, boat.stop) = (call.stop.coordinate, namesStop ? call.stop.id : nil)
            boat.measuredAt = call.departure.best.instant - 20
            followed.take(boat, at: boat.measuredAt)
            #expect(followed.nextStop(at: boat.measuredAt, jumps: true) == index)
        }
    }
}
