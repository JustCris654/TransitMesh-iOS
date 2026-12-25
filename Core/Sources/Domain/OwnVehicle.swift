import Foundation

/// A bicycle, a kick scooter or a car of the traveller, and what a journey may do with it.
public struct OwnVehicle: Hashable, Codable, Sendable {
    public enum Use: String, Codable, CaseIterable, Sendable {
        /// From door to door.
        case wholeWay
        /// Left at a parking place near a stop. When it is `parked`, the other way round: from there to the destination.
        case park
        /// Taken along on rides that take it, and used before, between and after them. Only a bicycle.
        case onBoard
    }

    public var mode: Mode
    /// Never empty.
    public var uses: Set<Use>
    /// Seconds to the first stop, from the last one, or between two. Not from where it is `parked`: there is one way home.
    public var maxRide: Int
    /// Where it stands. `nil`: the traveller has it with them.
    public var parked: ParkedVehicle?

    public init(mode: Mode, uses: Set<Use>) {
        self.mode = mode
        self.uses = uses
        // As the backend does when nobody says.
        maxRide =
            switch mode {
            case .bicycle: 1200
            case .scooter: 900
            default: 1800
            }
    }

    /// The same vehicle where it stands: from there it goes on no ride. `nil`: nothing else was to be done with it.
    public func left(at parked: ParkedVehicle) -> OwnVehicle? {
        var left = self
        left.uses.remove(.onBoard)
        left.parked = parked
        return left.uses.isEmpty ? nil : left
    }
}

/// Where the traveller has left their vehicle: the way home ends there, and goes on with it.
public struct ParkedVehicle: Hashable, Codable, Sendable {
    public var mode: Mode
    /// `nil` where no parking place is known.
    public var parkingID: String?
    /// Of the parking place. Most of them have none.
    public var name: String?
    /// The stop where the journey went on.
    public var stop: String?
    public var coordinate: Coordinate
    public var since: ServiceTime
    /// Where the traveller came from with it.
    public var start: Coordinate

    public init(
        mode: Mode, parkingID: String?, name: String?, stop: String?, coordinate: Coordinate, since: ServiceTime,
        start: Coordinate
    ) {
        self.mode = mode
        self.parkingID = parkingID
        self.name = name
        self.stop = stop
        self.coordinate = coordinate
        self.since = since
        self.start = start
    }

    /// Whether who goes to `destination` wants to fetch it: back to where they came from, or home. Within a walk of it, because
    /// an address, a stop and the own position are never the same point.
    public func isOnTheWay(to destination: Coordinate, home: Coordinate?) -> Bool {
        [start, home].compactMap(\.self).contains { $0.distance(to: destination) <= 1000 }
    }
}

/// A way on the own vehicle. Its times are without traffic.
public struct OwnRide: Hashable, Codable, Sendable {
    public var mode: Mode
    /// Seconds of the leg before the vehicle moves, and after it has stopped.
    public var taking: Int
    public var leaving: Int
    /// The parts of the path of the leg where it is pushed, by their first and last point.
    public var pushed: [ClosedRange<Int>]
    /// As those of a walk. Empty in a car.
    public var steps: [WalkStep]

    public init(mode: Mode, taking: Int, leaving: Int, pushed: [ClosedRange<Int>], steps: [WalkStep]) {
        self.mode = mode
        self.taking = taking
        self.leaving = leaving
        self.pushed = pushed
        self.steps = steps
    }
}

/// A place to park. What is `nil` is not known, which is not a no.
public struct Parking: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case bicycles, parkAndRide
        /// A public car park next to a station, not made for its passengers.
        case carPark
        /// None is known at this stop, whose name the place has: the traveller has to find something to lock the vehicle to.
        case noneKnown
    }

    public var id: String?
    public var kind: Kind?
    public var isCovered: Bool?
    public var isSupervised: Bool?
    public var hasFee: Bool?
    /// Places in all, not those that are free.
    public var capacity: Int?
    /// As OpenStreetMap writes them: "Mo-Fr 06:00-22:00".
    public var openingHours: String?

    public init(
        id: String?, kind: Kind?, isCovered: Bool?, isSupervised: Bool?, hasFee: Bool?, capacity: Int?, openingHours: String?
    ) {
        self.id = id
        self.kind = kind
        self.isCovered = isCovered
        self.isSupervised = isSupervised
        self.hasFee = hasFee
        self.capacity = capacity
        self.openingHours = openingHours
    }
}

extension Journey {
    /// The vehicle that the leg at `index` leaves at a parking place, to be remembered. `nil` for every other leg.
    public func parked(at index: Int) -> ParkedVehicle? {
        let leg = legs[index]
        guard case .own(let ride) = leg.kind, case .parking(let parking) = leg.to.kind else { return nil }
        return ParkedVehicle(
            mode: ride.mode, parkingID: parking.id, name: leg.to.name.isEmpty ? nil : leg.to.name,
            stop: legs[index...].first { $0.ride != nil }?.from.name, coordinate: leg.to.coordinate, since: leg.arrival.best,
            start: legs[0].from.coordinate)
    }

    /// The own vehicle for who goes on from a stop of this journey: with them on board, or still to be fetched. `nil` when it
    /// is behind them, or when the journey does without it. Nobody goes back to the car that they have just parked, and
    /// whoever tells the backend where it stands gets the ways that do.
    func vehicleOnTheWay(of request: JourneyRequest) -> OwnVehicle? {
        guard let own = request.options.own, use == .onBoard || use == .park && own.parked != nil else { return nil }
        return own
    }
}
