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
        plan = plan.adding(try await server.client.journeys(try #require(plan.request(for: side, of: request))), on: side)
    }

    let earlier: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(earlier.arriveBy && earlier.maxTransfers == 2 && earlier.searchWindowS == 43200)
    #expect(try ServiceTime(rfc3339: earlier.departure).instant == ServiceTime(rfc3339: times[1].1).instant - 1)
    let later: Transitmesh_V1_PlanRequest = try server.question(2)
    #expect(!later.arriveBy && later.maxTransfers == 2 && later.searchWindowS == 43200)
    // The one on foot can leave at any time: it does not say where the list ends.
    #expect(try ServiceTime(rfc3339: later.departure).instant == ServiceTime(rfc3339: times[2].0).instant + 1)

    #expect(plan.journeys.filter { !$0.changes.isEmpty }.map(\.departure) == (try times.map { try ServiceTime(rfc3339: $0.0) }))
    #expect(plan.journeys.map(\.departure) == plan.journeys.map(\.departure).sorted())
    #expect(plan.journeys.count == 6 && Set(plan.journeys.map(\.id)).count == 6)
    // Nothing new on this side: the page can take the button away.
    #expect(plan.adding(try await server.client.journeys(request), on: .later).journeys.count == 6)
}

@Test func nothingFoundLooksFurther() async throws {
    let server = FakeServer(.message(Transitmesh_V1_PlanResponse()), .message(Transitmesh_V1_PlanResponse()))
    let evening = Date(timeIntervalSince1970: 1_798_146_000)
    for (time, side, other, sign) in [
        (JourneyRequest.Time.departure(evening), JourneyPlan.Side.later, JourneyPlan.Side.earlier, 1.0),
        (.arrival(evening), .earlier, .later, -1.0),
    ] {
        let request = JourneyRequest(
            origin: Coordinate(latitude: 45.4822, longitude: 12.2318),
            destination: Coordinate(latitude: 45.417, longitude: 12.369), time: time)
        let plan = try await server.client.journeys(request)
        #expect(plan.request(for: other, of: request) == nil)
        // The three hours that the first search has looked at are not asked again, nor the twelve of the second one.
        let next = try #require(plan.request(for: side, of: request))
        let after = try #require(plan.request(for: side, of: next))
        #expect(plan.horizon(of: request) == evening + sign * 3 * 3600)
        #expect(plan.horizon(of: next) == evening + sign * 15 * 3600)
        #expect(plan.horizon(of: after) == evening + sign * 27 * 3600)
        #expect(after.wire.searchWindowS == 43200 && after.wire.arriveBy == (sign < 0))
    }
}

/// The backend looks for the journeys without the own bicycle and for those that take it along by themselves, five of each.
@Test func moreOfAListWithTheOwnBicycle() throws {
    // Every ten minutes, but not for twelve hours of the night.
    let buses = (Array(0..<48) + Array(121..<130)).map { journey($0, at: Double($0 * 10), ("b", 20)) }
    // Every hour.
    let trains = (0..<24).map { number in
        var train = journey(200 + number, at: Double(number * 60 + 5), ("t", 25))
        train.use = .onBoard
        return train
    }
    func answer(to request: JourneyRequest) -> JourneyPlan {
        let window = TimeInterval(request.window ?? 10800)
        func found(_ journeys: [Journey]) -> [Journey] {
            switch request.time {
            case .now: []
            case .departure(let start):
                Array(journeys.filter { (0...window) ~= $0.departure.instant.timeIntervalSince(start) }.prefix(5))
            case .arrival(let end):
                journeys.filter { (0...window) ~= end.timeIntervalSince($0.legs[0].arrival.best.instant) }.suffix(5)
            }
        }
        return JourneyPlan(
            journeys: found(buses) + found(trains), silentFeeds: [], expiredFeeds: [], receivedAt: noon,
            side: request.time.isArrival ? .earlier : .later)
    }
    let all = (buses + trains).sorted { $0.departure < $1.departure }
    /// After each answer.
    func lists(_ time: JourneyRequest.Time, longer side: JourneyPlan.Side) throws -> [[Journey]] {
        let request = JourneyRequest(
            origin: Coordinate(latitude: 45, longitude: 12), destination: Coordinate(latitude: 46, longitude: 12), time: time)
        var plan = answer(to: request)
        var lists = [plan.journeys]
        for _ in 0..<14 {
            plan = plan.adding(answer(to: try #require(plan.request(for: side, of: request))), on: side)
            lists.append(plan.journeys)
        }
        return lists
    }

    // The trains of the next hours come with the first buses, but nothing is ever missing between two rows.
    let later = try lists(.departure(noon), longer: .later)
    #expect(later[0].count == 6)
    for list in later { #expect(list.map(\.id) == all.prefix(list.count).map(\.id)) }
    #expect(try #require(later.last?.last).departure.instant > noon + 20 * 3600)

    let evening = noon + 470 * 60
    let before = all.filter { $0.legs[0].arrival.best.instant <= evening }
    let earlier = try lists(.arrival(evening), longer: .earlier)
    #expect(earlier[0].count == 6 && earlier.last?.count == before.count)
    for list in earlier { #expect(list.map(\.id) == before.suffix(list.count).map(\.id)) }

    // On the side where the first search has not looked everything of its answer is shown.
    let back = try lists(.departure(noon + 300 * 60), longer: .earlier)
    #expect(try #require(back.last?.first).id == all[0].id)
}

private let noon = Date(timeIntervalSince1970: 1_798_110_000)

/// A journey that leaves some minutes after noon. A letter is a leg and its minutes: `w`alk, `b`us, `m`etro, `t`rain,
/// b`i`cycle, and `-` for waiting.
private func journey(_ number: Int, at start: Double, _ legs: (Character, Double)...) -> Journey {
    var time = ServiceTime(instant: noon + start * 60, offset: 3600)
    let end = LegEnd(kind: .street, name: "", coordinate: Coordinate(latitude: 45, longitude: 12))
    return Journey(
        legs: legs.compactMap { letter, minutes in
            let departure = RunTime(best: time)
            time.instant += minutes * 60
            func ride(_ mode: Mode, _ routeType: Int) -> Leg.Kind {
                .ride(
                    Ride(
                        run: RunID(feed: "f", trip: "\(number)-\(time.instant)", serviceDate: "2026-12-24"),
                        line: Line(id: LineID(feed: "f", route: "r"), mode: mode, routeType: routeType), headsign: nil,
                        trainNumber: nil, state: .timetable, knownAt: noon, board: 0, alight: 1, passes: [], alerts: [],
                        isTightChange: false, alternatives: []))
            }
            let kind: Leg.Kind? =
                switch letter {
                case "w": .walk([])
                case "b": ride(.bus, 3)
                case "m": ride(.rail, 1)
                case "t": ride(.rail, 2)
                case "i":
                    .shared(
                        Rental(
                            systemID: "s", systemName: "", mode: .bicycle, vehicleID: nil, isMotorized: false,
                            range: nil, link: nil, price: nil))
                default: nil
                }
            return kind.map {
                Leg(kind: $0, from: end, to: end, departure: departure, arrival: RunTime(best: time), distance: 0, path: [])
            }
        })
}

/// The label of each journey, and the one that the map shows, by their places in the list.
private func choice(_ journeys: [Journey], _ time: JourneyRequest.Time = .departure(noon)) -> ([Journey.Label?], Int?) {
    let plan = JourneyPlan(journeys: journeys, silentFeeds: [], expiredFeeds: [], receivedAt: noon)
    let request = JourneyRequest(
        origin: Coordinate(latitude: 45, longitude: 12), destination: Coordinate(latitude: 46, longitude: 12), time: time)
    let labels = plan.labels(for: request)
    let first = plan.shownFirst(for: request)
    return (journeys.map { labels[$0.id] }, journeys.firstIndex { $0.id == first?.id })
}

@Test func labelsAndTheJourneyOnTheMap() {
    // The same bus every ten minutes, one of them a little slower: nothing to choose but the time.
    #expect(
        choice([
            journey(1, at: 5, ("w", 5), ("b", 20)), journey(2, at: 15, ("w", 5), ("b", 22)),
            journey(3, at: 25, ("w", 5), ("b", 20)),
        ]) == ([nil, nil, nil], 0))
    // Each one is good at something. The fast one has a change and a longer walk, the direct one feels shorter.
    #expect(
        choice([
            journey(1, at: 0, ("w", 12), ("m", 10), ("w", 3), ("-", 4), ("b", 6), ("w", 10)),
            journey(2, at: 1, ("w", 10), ("b", 41), ("w", 3)),
            journey(3, at: 2, ("w", 1), ("b", 20), ("w", 1), ("-", 5), ("m", 28), ("w", 2)),
        ]) == ([.fastest, .fewestChanges, .leastWalking], 1))
    // The best in everything says it once, and no other one is said to have the fewest changes.
    #expect(
        choice([
            journey(1, at: 0, ("w", 2), ("t", 30)), journey(2, at: 5, ("w", 9), ("t", 40)),
            journey(3, at: 9, ("w", 9), ("t", 20), ("-", 8), ("t", 15)),
        ]) == ([.fastest, nil, nil], 0))
    // Four minutes of four hours are no reason, a direct train is.
    #expect(
        choice([
            journey(1, at: 0, ("t", 120), ("-", 10), ("t", 100)), journey(2, at: 2, ("t", 234)),
            journey(3, at: 60, ("t", 120), ("-", 10), ("t", 100)),
        ]) == ([nil, .fewestChanges, nil], 1))
    // That who walks does not change is no news, and a journey on foot can be the fastest.
    #expect(
        choice([
            journey(1, at: 0, ("w", 12)), journey(2, at: 6, ("w", 6), ("b", 5), ("w", 7)),
            journey(3, at: 0, ("w", 3), ("i", 7), ("w", 9)),
        ]) == ([.fastest, nil, nil], 0))
    // A shorter journey in three hours is not the one to show, nor for an arrival one that is there hours before.
    let trains = [journey(1, at: 10, ("t", 60)), journey(2, at: 190, ("t", 54))]
    #expect(choice(trains).1 == 0)
    #expect(choice(trains, .arrival(noon + 250 * 60)).1 == 1)
    // "Dopo" adds journeys that are there after the latest arrival: the shorter one is no reason to come late.
    let late = [journey(1, at: 0, ("b", 40)), journey(2, at: 3, ("b", 40)), journey(3, at: 20, ("t", 21))]
    #expect(choice(late, .departure(noon)) == ([nil, nil, .fastest], 0))
    #expect(choice(late, .arrival(noon + 40 * 60)) == ([nil, nil, nil], 0))
    #expect(late.map { JourneyRequest.Time.arrival(noon + 40 * 60).isMissed(by: $0) } == [false, true, true])
    // A journey that leaves before the time of the search is not what was asked.
    #expect(choice(trains, .departure(noon + 3600)).1 == 1)
}

@Test func whoIsBoundToNoTimetableLeavesLater() throws {
    // 40 seconds after noon, for six minutes and a half: 12:00 to 12:07.
    let onFoot = journey(1, at: 40.0 / 60, ("w", 6.5))
    #expect(onFoot.moved(to: noon + 59) == nil)
    let later = try #require(onFoot.moved(to: noon + 7 * 60 + 5))
    #expect(later.departure.minutes(from: onFoot.departure) == 7 && later.minutes == onFoot.minutes && later.id == onFoot.id)

    let bicycle = try #require(journey(2, at: 0, ("w", 2), ("i", 10), ("w", 3)).moved(to: noon + 60))
    #expect(bicycle.legs.map { $0.departure.best.instant } == [1, 3, 13].map { noon + $0 * 60 })
    #expect(bicycle.arrival?.instant == noon + 16 * 60)

    #expect(journey(3, at: 0, ("w", 2), ("b", 10)).moved(to: noon + 60) == nil)
}
