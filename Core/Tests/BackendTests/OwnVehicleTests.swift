import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

private let home = Coordinate(latitude: 45.492, longitude: 12.16)
/// In Mestre.
private let university = Coordinate(latitude: 45.478, longitude: 12.255)

/// In the morning: the whole way, or left at the station of Spinea.
@Test func bicycleToTheStation() async throws {
    var other: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-own-vehicle")
    let parking = other.itineraries.indices.filter { other.itineraries[$0].vehicleUse == .park }
    // No place is known at the station, and a part that is pushed is not on the path.
    other.itineraries[parking[0]].legs[0].ownVehicle.pushed[1].endIndex = 9999
    other.itineraries[parking[0]].legs[0].to.name = "Spinea"
    other.itineraries[parking[0]].legs[0].to.parking = .with { $0.kind = .noneKnown }
    // A walk that says to be one by bicycle, and a use of a later contract.
    other.itineraries[parking[1]].legs[0].mode = .walk
    let whole = try #require(other.itineraries.firstIndex { $0.vehicleUse == .wholeWay })
    other.itineraries[whole].vehicleUse = .UNRECOGNIZED(4)
    let server = FakeServer(
        .recorded("info-own-vehicle"), .recorded("journeys-own-vehicle"), .recorded("refresh-own-vehicle"), .message(other))
    #expect(
        try await server.client.coverage().ownVehicles
            == [.bicycle: [.wholeWay, .park, .onBoard], .scooter: [.wholeWay, .park], .car: [.park]])

    var request = JourneyRequest(origin: home, destination: university)
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard])
    let plan = try await server.client.journeys(request)
    let question: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(question.ownVehicle.mode == .bicycle && question.ownVehicle.uses == [.wholeWay, .park, .onBoard])
    #expect(question.ownVehicle.maxRideS == 1200 && !question.ownVehicle.hasParkedAt)

    let wholeWay = try #require(plan.journeys.first { $0.use == .wholeWay })
    let parks = plan.journeys.filter { $0.use == .park }
    let others = plan.journeys.filter { $0.use == nil }
    #expect(plan.journeys.count == 8 && parks.count == 2 && others.count == 5)
    #expect(wholeWay.legs.count == 1 && wholeWay.walking == 0)
    #expect(wholeWay.moved(to: wholeWay.departure.instant + 600) != nil)
    #expect(plan.labels(for: request)[wholeWay.id] != .leastWalking)

    let journey = parks[0]
    guard case .own(let ride) = journey.legs[0].kind, case .parking(let place) = journey.legs[0].to.kind else {
        throw BackendError.notFound
    }
    #expect(journey.legs[0].mode == .bicycle && journey.legs[1].mode == .walk && journey.legs[1].from == journey.legs[0].to)
    #expect(ride.leaving == 60 && ride.pushed == [7...10, 12...13, 28...29] && ride.steps.contains { $0.name != nil })
    // Not known is not a no.
    #expect(place.kind == .bicycles && place.isSupervised == false && place.isCovered == nil && place.capacity == nil)
    #expect(journey.walking == journey.legs.filter { $0.mode == .walk }.map(\.duration).reduce(0, +))
    #expect(try JSONDecoder().decode(JourneyPlan.self, from: JSONEncoder().encode(plan)) == plan)

    // The refresh names the one use of the journey, and moves the way on the bicycle with the train.
    let now = journey.departure.instant - 300
    let news = try #require(try await server.client.news(of: journey, from: request, alternatives: false, at: now))
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(refresh.ownVehicle.uses == [.park] && refresh.rides.count == 2)
    #expect(journey.updated(with: news).legs[0].duration == journey.legs[0].duration)

    // Who is at home has the bicycle, who has set out goes on without it: no train back to the station where it is.
    let parked = try #require(journey.parked(at: 0))
    #expect(parked.parkingID == "way/819408016" && parked.name == nil && parked.stop == "Spinea")
    #expect(parked.since == journey.legs[0].arrival.best)
    // Who goes back fetches it, and nobody else: not even for lunch near the university.
    #expect(parked.isOnTheWay(to: home, home: nil) && !parked.isOnTheWay(to: university, home: home))
    #expect(parked.isOnTheWay(to: university, home: university))
    #expect(journey.search(fromRideAt: 2, toCatch: nil, of: request, at: now).options.own == request.options.own)
    let later = journey.legs[2].departure.best.instant
    #expect(journey.search(fromRideAt: 2, toCatch: nil, of: request, at: later).options.own == nil)
    // From there it goes on no train.
    let left = request.options.own?.left(at: parked)
    #expect(left?.parked == parked && left?.uses == [.wholeWay, .park])
    #expect(OwnVehicle(mode: .bicycle, uses: [.onBoard]).left(at: parked) == nil)
    // With a journey that does without it, it has stayed at home.
    #expect(others[0].search(fromRideAt: 1, toCatch: nil, of: request, at: later + 3600).options.own == nil)

    let kept = try await server.client.journeys(request).journeys.filter { $0.use == .park }
    guard kept.count == 1, case .own(let good) = kept[0].legs[0].kind else { throw BackendError.notFound }
    #expect(good.pushed == [7...10, 28...29])
    // Where no place is known the vehicle is at the stop itself, by its name.
    let atStop = try #require(kept[0].parked(at: 0))
    #expect(atStop.parkingID == nil && atStop.name == "Spinea" && atStop.stop == "Spinea")
}

/// Taken along: on it to the train, and from the train to the cable car.
@Test func bicycleOnBoard() async throws {
    let server = FakeServer(.recorded("journeys-on-board"), .recorded("refresh-on-board"))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 46.675, longitude: 11.15), destination: Coordinate(latitude: 46.529, longitude: 11.406))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.onBoard])
    let plan = try await server.client.journeys(request)
    let journeys = plan.journeys.filter { $0.use == .onBoard }
    let journey = try #require(journeys.first)
    // The same trains go without it. The last one with it waits for what else leaves then.
    #expect(journeys.count == 4 && plan.journeys.count == 10 && Set(plan.journeys.map(\.id)).count == 10)
    #expect(journey.legs.map(\.mode) == [.bicycle, .rail, .bicycle, .rail, .bicycle])
    #expect(journey.legs.compactMap { $0.ride?.takesBicycles } == [true, true] && journey.parked(at: 0) == nil)
    // The way between the two rides is the time that the change needs.
    let change = try #require(journey.changes.first)
    #expect(change.walking == journey.legs[2].duration && change.verdict == .safe)
    #expect(journey.walking == 0)

    // It is with the traveller, wherever they are, and moves with a train that comes later.
    let now = journey.departure.instant - 300
    var news = try #require(try await server.client.news(of: journey, from: request, alternatives: false, at: now))
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(1)
    #expect(refresh.ownVehicle.uses == [.onBoard])
    let train = try #require(journey.legs[1].ride)
    guard case .ride(var late) = news.rides[train.id] else { throw BackendError.notFound }
    late.state = .live
    late.stops[late.stops.count - 1].arrival.instant += 120
    late.stops[0].newPlatform = .init(stop: StopID(feed: "sta", stop: "7"), name: "Merano", code: "7")
    news.rides[train.id] = .ride(late)
    let updated = journey.updated(with: news)
    #expect(updated.legs[2].departure.best == updated.legs[1].arrival.best)
    #expect(updated.legs[0].to.newPlatform?.code == "7")
    let later = journey.legs[3].departure.best.instant
    #expect(journey.search(fromRideAt: 3, toCatch: nil, of: request, at: later).options.own == request.options.own)
}

/// Another train, with the bicycle: from another platform it is the same way, from another station nobody knows it.
@Test func anotherTrainWithTheBicycle() async throws {
    var request = JourneyRequest(
        origin: Coordinate(latitude: 46.675, longitude: 11.15), destination: Coordinate(latitude: 46.529, longitude: 11.406))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.onBoard])
    let plan = try await FakeServer(.recorded("journeys-on-board")).client.journeys(request)
    let journeys = plan.journeys.filter { $0.use == .onBoard }
    let (earlier, journey) = (journeys[0], journeys[1])
    // The train half an hour before, at both ends from the platform next to it: it can just be reached.
    let now = earlier.departure.instant - 9
    let other = try #require(journey.alternatives(forRideAt: 1, at: now).first)
    #expect(other.run == earlier.legs[1].ride?.run && other.from.kind != journey.legs[1].from.kind)
    #expect(journey.canTake(other, forRideAt: 1))
    let taken = try #require(
        try await journey.taking(other, forRideAt: 1, trip: trip(of: other, at: now), of: request, at: now, walk: noWalk))
    #expect(taken.legs.map(\.mode) == [.bicycle, .rail, .bicycle, .rail, .bicycle] && taken.obstacle == nil)
    // It is the journey that the plan has with this train, up to the cable car.
    #expect(taken.departure == earlier.departure && taken.legs[0].to == other.from && taken.legs[2].from == other.to)
    #expect(taken.legs[..<3].map(\.duration) == earlier.legs[..<3].map(\.duration))
    #expect(taken.changes.first?.verdict == .safe && taken.arrival == journey.arrival)

    // From another station it is only looked for, with the time to get there.
    var (elsewhere, far) = (journey, other)
    far.from.name = "Merano-Maia Bassa"
    guard case .ride(var ride) = elsewhere.legs[1].kind else { throw BackendError.notFound }
    ride.alternatives = [far]
    elsewhere.legs[1].kind = .ride(ride)
    #expect(!elsewhere.canTake(far, forRideAt: 1))
    #expect(
        try await elsewhere.taking(far, forRideAt: 1, trip: trip(of: far, at: now), of: request, at: now, walk: noWalk) == nil)
    let search = elsewhere.search(fromRideAt: 1, toCatch: far, of: request, at: now)
    #expect(search.origin == request.origin && search.options.own == request.options.own)
    // At a change too it is where the train before ends, and not the next station: the other one can be nearer from there.
    var closer = try #require(journey.alternatives(forRideAt: 3, at: now).first)
    closer.from.name += " Sud"
    closer.walkBefore = 250
    let (end, start) = (journey.legs[1].arrival.best.instant, journey.legs[3].from.coordinate)
    closer.departure.best.instant = end + 330
    var change = journey.search(fromRideAt: 3, toCatch: closer, of: request, at: now)
    #expect(change.origin == journey.legs[1].to.coordinate && change.time == .departure(end))
    #expect(change.options.own == request.options.own)
    // Who is on the way goes on to it.
    change = journey.search(fromRideAt: 3, toCatch: closer, of: request, at: end + 1)
    #expect(change.origin == start && change.time == .departure(journey.legs[2].arrival.best.instant))
    // On foot the way there can be asked for.
    var onFoot = elsewhere
    onFoot.use = nil
    #expect(onFoot.canTake(far, forRideAt: 1))
}

/// In the evening: by public transport to where it was left, then with it.
@Test func bicycleOnTheWayHome() async throws {
    let recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip-own-vehicle")
    let server = FakeServer(.recorded("journeys-to-own-vehicle"), .recorded("trip-own-vehicle"), .recorded("refresh"))
    let parked = ParkedVehicle(
        mode: .bicycle, parkingID: "way/819408016", name: nil, stop: "Spinea",
        coordinate: Coordinate(latitude: 45.4897006, longitude: 12.1756346),
        since: ServiceTime(instant: Date(timeIntervalSince1970: 1_798_000_000), offset: 3600), start: home)
    var request = JourneyRequest(origin: university, destination: home)
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard]).left(at: parked)
    let journey = try #require(try await server.client.journeys(request).journeys.first { $0.use == .park })
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.ownVehicle.uses == [.wholeWay, .park] && question.ownVehicle.parkingID == "way/819408016")
    #expect(question.ownVehicle.parkedAt == parked.coordinate.wire)
    #expect(!question.ownVehicle.hasMaxRideS)

    let last = journey.legs.count - 1
    guard case .own(let ride) = journey.legs[last].kind, case .parking = journey.legs[last].from.kind else {
        throw BackendError.notFound
    }
    #expect(ride.taking == 60 && journey.legs[last].to.kind == .requested && journey.parked(at: last) == nil)
    #expect(!journey.endsAtStop && journey.changes.count == 1)

    // Another train: the walk to the bicycle and the way on it stay, and move with it.
    let now = journey.departure.instant - 300
    let train = try #require(journey.legs.lastIndex { $0.ride != nil })
    let other = try #require(journey.legs[train].ride?.alternatives.first { $0.run.trip == recording.trip.tripID })
    let trip = try await server.client.trip(other.run)
    let taken = try #require(
        try await journey.taking(other, forRideAt: train, trip: trip, of: request, at: now) { start, end in
            Leg(
                kind: .walk([]), from: start, to: end, departure: journey.legs[train + 1].departure,
                arrival: journey.legs[train + 1].arrival, distance: 100, path: [])
        })
    #expect(taken.use == .park && taken.legs[last].kind == journey.legs[last].kind)
    #expect(taken.legs[last].departure.best == taken.legs[last - 1].arrival.best)
    let ways = journey.legs[last - 1].duration + journey.legs[last].duration
    #expect(taken.arrival?.instant == trip.calls[other.alight].arrival.best.instant + ways)

    // What comes after the train is all of that, and the bicycle is still to be taken.
    _ = try await server.client.news(of: taken, from: request, alternatives: true, at: now)
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(refresh.rides[1].walkAfterS == UInt32(ways) && refresh.ownVehicle.uses == [.park] && refresh.ownVehicle.hasParkedAt)
    let atTrain = journey.legs[train].departure.best.instant
    #expect(journey.search(fromRideAt: train, toCatch: nil, of: request, at: atTrain).options.own == request.options.own)
    // Who goes home without it does not go back for it.
    var without = journey
    without.use = nil
    #expect(without.search(fromRideAt: train, toCatch: nil, of: request, at: atTrain).options.own == nil)

    // Kept with what the traveller saves, and read by who had saved nothing of it.
    var saved = SavedPlaces()
    saved.parked = parked
    #expect(try JSONDecoder().decode(SavedPlaces.self, from: JSONEncoder().encode(saved)) == saved)
    // Who says it before they set out has it until then.
    #expect(saved.parked(at: parked.since.instant - 1) == nil && saved.parked(at: parked.since.instant) == parked)
    let before = #"{"avoided": ["bus"], "shared": [], "maxWalk": 1000, "pace": "normal"}"#
    #expect(try JSONDecoder().decode(JourneyOptions.self, from: Data(before.utf8)) == JourneyOptions(avoided: [.bus]))
}
