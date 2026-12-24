import Domain
import MapKit

/// A station of shared vehicles, a vehicle in the street, or several of them that a finger cannot tell apart.
nonisolated struct SharedSpot: Codable, Hashable, Identifiable {
    /// The same while its numbers change.
    struct ID: Hashable {
        var stations: [SharingStation.ID]
        var vehicles: [String?]
        var coordinate: Coordinate?
    }

    var stations: [SharingStation] = []
    var vehicles: [SharedVehicle] = []
    /// When the answer with them arrived. The page asks how old the data itself is.
    var receivedAt: Date

    var id: ID { ID(stations: stations.map(\.id), vehicles: vehicles.map(\.rental.vehicleID), coordinate: coordinate) }

    /// Where the first one is, not a middle where there is nothing.
    var coordinate: Coordinate? { stations.first?.coordinate ?? vehicles.first?.coordinate }
    /// Of a spot that is not empty.
    var point: MKMapPoint { coordinate.map { MKMapPoint($0.location) } ?? .init() }

    var count: Int { stations.count + vehicles.count }

    /// How many of each kind can be rented here, the most common first. The kind of an empty station is not known.
    var available: [(mode: Mode, count: Int)] {
        Mode.shared.map { mode in
            let atStations = stations.map { $0.isRenting ? $0.available[mode] ?? 0 : 0 }.reduce(0, +)
            return (mode, atStations + vehicles.count { $0.rental.mode == mode })
        }
        .filter { $0.count > 0 }.sorted { $0.count > $1.count }
    }

    /// Each one alone.
    var parts: [SharedSpot] {
        stations.map { SharedSpot(stations: [$0], receivedAt: receivedAt) }
            + vehicles.map { SharedSpot(vehicles: [$0], receivedAt: receivedAt) }
    }

    /// Joins what is nearer than a finger. Seen from closer they are apart again, unless they are at one point.
    @concurrent
    static func spots(of all: SharedSpot, zoom: Double) async -> [SharedSpot] {
        struct Square: Hashable {
            var x: Int
            var y: Int
        }
        let side = 44 * MapZoom.pointsOfMap(perScreenPoint: zoom)
        var spots: [(point: MKMapPoint, spot: SharedSpot)] = []
        var squares: [Square: [Int]] = [:]

        // Stations first: they stay where they are, and the vehicles around them come to them.
        for new in all.parts {
            let point = new.point
            let (x, y) = (Int(point.x / side), Int(point.y / side))
            let near = (x - 1...x + 1).flatMap { x in (y - 1...y + 1).flatMap { squares[Square(x: x, y: $0)] ?? [] } }
            func distance(_ index: Int) -> Double { hypot(spots[index].point.x - point.x, spots[index].point.y - point.y) }
            if let nearest = near.min(by: { distance($0) < distance($1) }), distance(nearest) < side {
                spots[nearest].spot.stations += new.stations
                spots[nearest].spot.vehicles += new.vehicles
            } else {
                squares[Square(x: x, y: y), default: []].append(spots.count)
                spots.append((point, new))
            }
        }
        return spots.map(\.spot)
    }
}
