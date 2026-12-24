import Foundation

/// WGS84 degrees.
public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Of latitude.
    fileprivate static let metresPerDegree = 111_195.0

    /// Metres in a straight line. Exact enough for the size of a region.
    public func distance(to other: Coordinate) -> Double {
        let (east, north) = metres(to: other)
        return (north * north + east * east).squareRoot()
    }

    func metres(to other: Coordinate) -> (east: Double, north: Double) {
        let middle = (latitude + other.latitude) / 2 * .pi / 180
        return (
            (other.longitude - longitude) * Self.metresPerDegree * cos(middle), (other.latitude - latitude) * Self.metresPerDegree
        )
    }
}

/// A box in WGS84 degrees, bounds included. It never crosses the antimeridian.
public struct Area: Hashable, Codable, Sendable {
    public var south: Double
    public var west: Double
    public var north: Double
    public var east: Double

    public init(south: Double, west: Double, north: Double, east: Double) {
        self.south = south
        self.west = west
        self.north = north
        self.east = east
    }

    /// The smallest area with all the points; `nil` without points.
    public init?(around points: some Sequence<Coordinate>) {
        var iterator = points.makeIterator()
        guard let first = iterator.next() else { return nil }
        self.init(south: first.latitude, west: first.longitude, north: first.latitude, east: first.longitude)
        while let point = iterator.next() {
            south = min(south, point.latitude)
            north = max(north, point.latitude)
            west = min(west, point.longitude)
            east = max(east, point.longitude)
        }
    }

    /// A square with this distance in metres from its centre to each side.
    public init(around center: Coordinate, reach: Double) {
        let north = reach / Coordinate.metresPerDegree
        let east = north / cos(center.latitude * .pi / 180)
        self.init(
            south: center.latitude - north, west: center.longitude - east, north: center.latitude + north,
            east: center.longitude + east)
    }

    public var center: Coordinate {
        Coordinate(latitude: (south + north) / 2, longitude: (west + east) / 2)
    }

    /// Metres from corner to corner.
    public var diagonal: Double {
        Coordinate(latitude: south, longitude: west).distance(to: Coordinate(latitude: north, longitude: east))
    }

    public func contains(_ point: Coordinate) -> Bool {
        point.latitude >= south && point.latitude <= north && point.longitude >= west && point.longitude <= east
    }

    public func intersects(_ other: Area) -> Bool {
        other.south <= north && other.north >= south && other.west <= east && other.east >= west
    }
}
