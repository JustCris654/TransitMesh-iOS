import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

// The answers are made by hand after the contract, from recorded journeys: no server has them yet.

private let home = Coordinate(latitude: 45.4915, longitude: 12.243)

/// In the morning: the whole way, or left at the station of Mestre.
@Test func bicycleToTheStation() async throws {
    var damaged: Transitmesh_V1_PlanResponse = try await message(recorded: "journeys-own-vehicle")
    // A part that is not on the path, a walk that says to be one by bicycle, a use of a later contract.
    damaged.itineraries[1].legs[0].ownVehicle.pushed[1].endIndex = 9999
    damaged.itineraries[2].legs[0].mode = .walk
    damaged.itineraries[3].vehicleUse = .UNRECOGNIZED(4)
    let server = FakeServer(
        .recorded("info-own-vehicle"), .recorded("journeys-own-vehicle"), .recorded("refresh"), .message(damaged))
    #expect(
        try await server.client.coverage().ownVehicles
            == [.bicycle: [.wholeWay, .park, .onBoard], .scooter: [.wholeWay, .park], .car: [.park]])

    var request = JourneyRequest(origin: home, destination: Coordinate(latitude: 45.417, longitude: 12.369))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard])
    let plan = try await server.client.journeys(request)
    let question: Transitmesh_V1_PlanRequest = try server.question(1)
    #expect(question.ownVehicle.mode == .bicycle && question.ownVehicle.uses == [.wholeWay, .park, .onBoard])
    #expect(question.ownVehicle.maxRideS == 1200 && !question.ownVehicle.hasParkedAt)

    let whole = try #require(plan.journeys.first { $0.use == .wholeWay })
    let parks = plan.journeys.filter { $0.use == .park }
    let others = plan.journeys.filter { $0.use == nil }
    #expect(plan.journeys.count == 8 && parks.count == 3 && others.count == 2)
    // One has the vehicles of a journey without the bicycle, which is pushed to them.
    #expect(Set(plan.journeys.map(\.id)).count == 8)
    #expect(whole.legs.count == 1 && whole.walking == 0 && whole.moved(to: whole.departure.instant + 600) != nil)
    #expect(plan.labels(for: request)[whole.id] != .leastWalking)

    let journey = parks[0]
    guard case .own(let ride) = journey.legs[0].kind, case .parking(let parking) = journey.legs[0].to.kind else {
        throw BackendError.notFound
    }
    #expect(journey.legs[0].mode == .bicycle && journey.legs[1].mode == .walk && journey.legs[1].from == journey.legs[0].to)
    #expect(ride.leaving == 60 && ride.pushed == [33...37, 82...84] && ride.steps.contains { $0.name != nil })
    #expect(parking.kind == .bicycles && parking.isCovered == true && parking.capacity == 807)
    // Not known is not a no.
    #expect(parking.isSupervised == nil && parking.hasFee == true)
    #expect(journey.walking == journey.legs.filter { $0.mode == .walk }.map(\.duration).reduce(0, +))
    #expect(try JSONDecoder().decode(JourneyPlan.self, from: JSONEncoder().encode(plan)) == plan)

    // The refresh names the one use of the journey, and moves the way on the bicycle with the train.
    let now = journey.departure.instant - 300
    let news = try #require(try await server.client.news(of: journey, from: request, alternatives: false, at: now))
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(refresh.ownVehicle.uses == [.park] && refresh.rides.count == 2)
    #expect(journey.updated(with: news).legs[0].duration == journey.legs[0].duration)

    // Who is at home has the bicycle, who has set out has left it at the station: also without having told the app.
    let parked = try #require(journey.parked(at: 0))
    #expect(parked.parkingID == "way/88291078" && parked.name == "Bici Park Mestre" && parked.stop == "VENEZIA MESTRE")
    #expect(parked.since == journey.legs[0].arrival.best)
    #expect(journey.search(fromRideAt: 2, toCatch: nil, of: request, at: now).options.own == request.options.own)
    let later = journey.legs[2].departure.best.instant
    let left = journey.search(fromRideAt: 2, toCatch: nil, of: request, at: later).options.own
    // From there it goes on no train.
    #expect(left?.parked == parked && left?.uses == [.wholeWay, .park])
    #expect(OwnVehicle(mode: .bicycle, uses: [.onBoard]).left(at: parked) == nil)
    // Where no place is known the vehicle is at the stop itself, by its name.
    let atStop = try #require(parks[2].parked(at: 0))
    #expect(atStop.parkingID == nil && atStop.name == atStop.stop)
    // With a journey that does without it, it has stayed at home.
    #expect(others[0].search(fromRideAt: 1, toCatch: nil, of: request, at: later + 3600).options.own == nil)

    let kept = try await server.client.journeys(request).journeys.filter { $0.use == .park }
    guard kept.count == 1, case .own(let good) = kept[0].legs[0].kind else { throw BackendError.notFound }
    #expect(good.pushed == [33...37])
}

/// Taken along: on it to the train, and from the train to the boat.
@Test func bicycleOnBoard() async throws {
    let server = FakeServer(.recorded("journeys-own-vehicle"), .recorded("refresh"))
    var request = JourneyRequest(origin: home, destination: Coordinate(latitude: 45.417, longitude: 12.369))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.onBoard])
    let journeys = try await server.client.journeys(request).journeys.filter { $0.use == .onBoard }
    let journey = try #require(journeys.first { $0.legs[0].mode == .bicycle })
    #expect(journeys.count == 2 && journey.legs.map(\.mode) == [.bicycle, .rail, .bicycle, .ferry, .walk])
    #expect(journey.legs.compactMap { $0.ride?.takesBicycles } == [true, true] && journey.parked(at: 0) == nil)
    // The way between the two rides is the time that the change needs.
    let change = try #require(journey.changes.first)
    #expect(change.walking == journey.legs[2].duration && change.verdict == .safe)
    #expect(journey.walking == journey.legs[4].duration)

    // It is with the traveller, wherever they are, and moves with a train that comes later.
    let now = journey.departure.instant - 300
    var news = try #require(try await server.client.news(of: journey, from: request, alternatives: false, at: now))
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(1)
    #expect(refresh.ownVehicle.uses == [.onBoard])
    let train = try #require(journey.legs[1].ride)
    guard case .ride(var late) = news.rides[train.id] else { throw BackendError.notFound }
    late.state = .live
    late.stops[late.stops.count - 1].arrival.instant += 120
    late.stops[0].newPlatform = .init(stop: StopID(feed: "trenitalia", stop: "7"), name: "Mestre", code: "7")
    news.rides[train.id] = .ride(late)
    let updated = journey.updated(with: news)
    #expect(updated.legs[2].departure.best == updated.legs[1].arrival.best)
    #expect(updated.legs[0].to.newPlatform?.code == "7")
    let later = journey.legs[3].departure.best.instant
    #expect(journey.search(fromRideAt: 3, toCatch: nil, of: request, at: later).options.own == request.options.own)
}

/// In the evening: by public transport to where it was left, then with it.
@Test func bicycleOnTheWayHome() async throws {
    let recording: Transitmesh_V1_GetTripResponse = try await message(recorded: "trip-other")
    let server = FakeServer(.recorded("journeys-to-own-vehicle"), .recorded("trip-other"), .recorded("refresh"))
    let parked = ParkedVehicle(
        mode: .bicycle, parkingID: "node/5512", name: nil, stop: "Lido S.M.E.",
        coordinate: Coordinate(latitude: 45.417, longitude: 12.369),
        since: ServiceTime(instant: Date(timeIntervalSince1970: 1_798_000_000), offset: 3600))
    var request = JourneyRequest(
        origin: Coordinate(latitude: 45.4822, longitude: 12.2318), destination: Coordinate(latitude: 45.4085, longitude: 12.3655))
    request.options.own = OwnVehicle(mode: .bicycle, uses: [.wholeWay, .park, .onBoard]).left(at: parked)
    let journey = try #require(try await server.client.journeys(request).journeys.first { $0.use == .park })
    let question: Transitmesh_V1_PlanRequest = try server.question(0)
    #expect(question.ownVehicle.uses == [.wholeWay, .park] && question.ownVehicle.parkingID == "node/5512")
    #expect(question.ownVehicle.parkedAt.lat == 45.417 && question.ownVehicle.parkedAt.lon == 12.369)
    #expect(!question.ownVehicle.hasMaxRideS)

    let last = journey.legs.count - 1
    guard case .own(let ride) = journey.legs[last].kind, case .parking = journey.legs[last].from.kind else {
        throw BackendError.notFound
    }
    #expect(ride.taking == 60 && journey.legs[last].to.kind == .requested && journey.parked(at: last) == nil)
    #expect(!journey.endsAtStop && journey.changes.count == 1)

    // Another boat: the walk to the bicycle and the way on it stay, and move with it.
    let now = journey.departure.instant - 300
    let boat = try #require(journey.legs.lastIndex { $0.ride != nil })
    let other = try #require(journey.legs[boat].ride?.alternatives.first { $0.run.trip == recording.trip.tripID })
    let trip = try await server.client.trip(other.run)
    let taken = try #require(
        try await journey.taking(other, forRideAt: boat, trip: trip, of: request, at: now) { start, end in
            Leg(
                kind: .walk([]), from: start, to: end, departure: journey.legs[boat + 1].departure,
                arrival: journey.legs[boat + 1].arrival, distance: 100, path: [])
        })
    #expect(taken.use == .park && taken.legs[last].kind == journey.legs[last].kind)
    #expect(taken.legs[last].departure.best == taken.legs[last - 1].arrival.best)
    let ways = journey.legs[last - 1].duration + journey.legs[last].duration
    #expect(taken.arrival?.instant == trip.calls[other.alight].arrival.best.instant + ways)

    // What comes after the boat is all of that, and the bicycle is still to be taken.
    _ = try await server.client.news(of: taken, from: request, alternatives: true, at: now)
    let refresh: Transitmesh_V1_RefreshItineraryRequest = try server.question(2)
    #expect(refresh.rides[1].walkAfterS == UInt32(ways) && refresh.ownVehicle.uses == [.park] && refresh.ownVehicle.hasParkedAt)
    let search = journey.search(fromRideAt: boat, toCatch: nil, of: request, at: journey.legs[boat].departure.best.instant)
    #expect(search.options.own == request.options.own)

    // Kept with what the traveller saves, and read by who had saved nothing of it.
    var saved = SavedPlaces()
    saved.parked = parked
    #expect(try JSONDecoder().decode(SavedPlaces.self, from: JSONEncoder().encode(saved)) == saved)
    // Who says it before they set out has it until then.
    #expect(saved.parked(at: parked.since.instant - 1) == nil && saved.parked(at: parked.since.instant) == parked)
    let before = #"{"avoided": ["bus"], "shared": [], "maxWalk": 1000, "pace": "normal"}"#
    #expect(try JSONDecoder().decode(JourneyOptions.self, from: Data(before.utf8)) == JourneyOptions(avoided: [.bus]))
}
