import Foundation

/// WGS84 degrees.
public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Metres in a straight line. Exact enough for the size of a region.
    public func distance(to other: Coordinate) -> Double {
        let metresPerDegree = 111_195.0
        let middle = (latitude + other.latitude) / 2 * .pi / 180
        let north = (other.latitude - latitude) * metresPerDegree
        let east = (other.longitude - longitude) * metresPerDegree * cos(middle)
        return (north * north + east * east).squareRoot()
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

    public var center: Coordinate {
        Coordinate(latitude: (south + north) / 2, longitude: (west + east) / 2)
    }

    public func contains(_ point: Coordinate) -> Bool {
        point.latitude >= south && point.latitude <= north && point.longitude >= west && point.longitude <= east
    }

    public func intersects(_ other: Area) -> Bool {
        other.south <= north && other.north >= south && other.west <= east && other.east >= west
    }
}
