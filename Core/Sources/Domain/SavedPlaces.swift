import Foundation

/// A stop that the phone keeps. The place that holds it can change with a new timetable: `BackendClient.places(of:)`
/// finds the one of now.
public struct SavedStop: Hashable, Codable, Sendable, Identifiable {
    public var id: StopID
    public var name: String
    /// The town.
    public var locality: String?
    public var coordinate: Coordinate
    public var modes: [Mode]

    public init(_ place: Place) {
        id = place.id
        name = place.name
        locality = place.locality
        coordinate = place.coordinate
        modes = place.modes
    }

    /// For two platforms, whose ids say nothing. Those of one station are up to 370 m apart.
    package func hasNameAndPosition(of other: SavedStop) -> Bool {
        name.nameWords == other.name.nameWords && coordinate.distance(to: other.coordinate) <= 400
    }
}

/// Where a journey starts or ends, as the traveller chose it. The own position is not one: it changes.
public enum JourneyEnd: Hashable, Codable, Sendable {
    case stop(SavedStop)
    case address(Address)
    /// A point of the map, and the address next to it if there is one: the name is of the address, the position is not.
    case point(Coordinate, near: Address?)

    /// `nil`: a point far from any address.
    public var name: String? {
        switch self {
        case .stop(let stop): stop.name
        case .address(let address): address.name
        case .point(_, let address): address?.name
        }
    }

    /// The town.
    public var locality: String? {
        switch self {
        case .stop(let stop): stop.locality
        case .address(let address): address.locality
        case .point(_, let address): address?.locality
        }
    }

    public var coordinate: Coordinate {
        switch self {
        case .stop(let stop): stop.coordinate
        case .address(let address): address.coordinate
        case .point(let coordinate, _): coordinate
        }
    }

    /// A stop of the place, when it is one with stops.
    public var place: StopID? { if case .stop(let stop) = self { stop.id } else { nil } }

    /// Whether a list with both would seem to repeat itself.
    fileprivate func repeats(_ other: JourneyEnd) -> Bool {
        switch (self, other) {
        case (.stop(let one), .stop(let two)): one.id == two.id || one.hasNameAndPosition(of: two)
        case (.stop, _), (_, .stop): false
        case (.address(let one), .address(let two)): one.repeats(two)
        // A point has only the name of the address next to it, and can be the lawn behind the house.
        default: name?.nameWords == other.name?.nameWords && coordinate.distance(to: other.coordinate) <= 30
        }
    }
}

/// What the traveller keeps: it never leaves the phone.
public struct SavedPlaces: Hashable, Codable, Sendable {
    /// In the order of the traveller, who moves and removes them in a list. To add one: `setFavorite`.
    public var favorites: [SavedStop] = []
    public var home: JourneyEnd?
    public var work: JourneyEnd?
    /// The last used first.
    public private(set) var recents: [JourneyEnd] = []
    /// The own vehicle, until the traveller says that they have it again.
    public var parked: ParkedVehicle?

    public init() {}

    /// The own vehicle, when it stands somewhere at `date`. The traveller can say it before they set out: until they have
    /// left it there it is with them.
    public func parked(at date: Date) -> ParkedVehicle? { parked.flatMap { $0.since.instant <= date ? $0 : nil } }

    /// Whether any platform of the place is a favourite.
    public func isFavorite(_ place: Place) -> Bool {
        favorites.contains(where: place.holds)
    }

    /// A new one goes last.
    public mutating func setFavorite(_ place: Place, _ isFavorite: Bool) {
        if !isFavorite {
            favorites.removeAll(where: place.holds)
        } else if !self.isFavorite(place) {
            favorites.append(SavedStop(place))
        }
    }

    /// Puts it before the other recents, in the place of the one that is the same for a traveller. The oldest goes away.
    public mutating func remember(_ end: JourneyEnd) {
        recents.removeAll(where: end.repeats)
        recents = [end] + recents.prefix(49)
    }

    public mutating func forget(_ end: JourneyEnd) {
        recents.removeAll { $0 == end }
    }

    public mutating func forgetRecents() {
        recents = []
    }

    /// The stop is gone with a new timetable, and `place` is what `BackendClient.places(of:)` found instead of it.
    /// Without this it would be looked for every time, and the place would not be a favourite.
    public mutating func renew(_ stop: SavedStop, as place: Place) {
        func renewed(_ end: JourneyEnd) -> JourneyEnd {
            if case .stop(let saved) = end, saved.id == stop.id { .stop(SavedStop(place)) } else { end }
        }
        favorites = favorites.map { $0.id == stop.id ? SavedStop(place) : $0 }.reduce(into: []) { once, stop in
            // Two platforms can now be one place.
            if !(place.holds(stop) && once.contains(where: place.holds)) { once.append(stop) }
        }
        home = home.map(renewed)
        work = work.map(renewed)
        recents = recents.map(renewed).reduce(into: []) { once, end in
            if !once.contains(where: end.repeats) { once.append(end) }
        }
    }
}

extension Place {
    fileprivate func holds(_ stop: SavedStop) -> Bool {
        stops.contains { $0.id == stop.id }
    }
}
