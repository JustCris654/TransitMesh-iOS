import Domain
import MapKit

/// The zooms, of 512 px tiles, at which the look of the places changes.
nonisolated enum MapZoom {
    /// From here all the places, under it only the most important ones.
    static let allPlaces = 11.0
    /// From here the vehicles of the public transport, and a level later than the dots of the stops their names.
    static let vehicles = 12.0
    static let namedVehicles = 14.0
    /// From here a dot is large enough for a finger.
    static let tappable = 13.0
    /// From here icons with a name, and the shared vehicles.
    static let near = 15.0

    static func pointsOfMap(perScreenPoint zoom: Double) -> Double {
        MKMapSize.world.width / (512 * exp2(zoom))
    }

    static func zoom(of pointsOfMapPerScreenPoint: Double) -> Double {
        log2(MKMapSize.world.width / (512 * pointsOfMapPerScreenPoint))
    }
}

extension Coordinate {
    nonisolated init(_ point: CLLocationCoordinate2D) {
        self.init(latitude: point.latitude, longitude: point.longitude)
    }

    nonisolated var location: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

extension Area {
    nonisolated init(_ rect: MKMapRect) {
        let northWest = rect.origin.coordinate
        let southEast = MKMapPoint(x: rect.maxX, y: rect.maxY).coordinate
        self.init(south: southEast.latitude, west: northWest.longitude, north: northWest.latitude, east: southEast.longitude)
    }

    nonisolated var mapRect: MKMapRect {
        let northWest = MKMapPoint(CLLocationCoordinate2D(latitude: north, longitude: west))
        let southEast = MKMapPoint(CLLocationCoordinate2D(latitude: south, longitude: east))
        return MKMapRect(
            x: northWest.x, y: northWest.y, width: southEast.x - northWest.x, height: southEast.y - northWest.y)
    }
}

extension Cell {
    private nonisolated static let side = MKMapSize.world.width / 2048

    nonisolated var mapRect: MKMapRect {
        MKMapRect(x: Double(x) * Self.side, y: Double(y) * Self.side, width: Self.side, height: Self.side)
    }

    nonisolated init(containing point: MKMapPoint) {
        self.init(x: Int(point.x / Self.side), y: Int(point.y / Self.side))
    }

    /// The cells that a box of the map touches, the nearest to its centre first.
    nonisolated static func covering(_ rect: MKMapRect) -> [Cell] {
        let rect = rect.intersection(.world)
        return rect.isNull ? [] : covering(Area(rect))
    }
}

extension MKMapRect {
    nonisolated init(center: MKMapPoint, size: MKMapSize) {
        self.init(
            x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }

    nonisolated var center: MKMapPoint { MKMapPoint(x: midX, y: midY) }

    /// The same centre, with sides longer by this part of them.
    nonisolated func grown(by part: Double) -> MKMapRect {
        insetBy(dx: -width * part / 2, dy: -height * part / 2)
    }
}
