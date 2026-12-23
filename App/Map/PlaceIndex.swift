import Domain
import MapKit

/// A place with what drawing it needs.
nonisolated final class MapPlace: Sendable {
    let place: Place
    let point: MKMapPoint
    let mode: Mode

    init(_ place: Place) {
        self.place = place
        point = MKMapPoint(place.coordinate.location)
        mode = place.mapMode
    }
}

/// The places of an area in small squares. It never changes: MapKit reads it from its drawing threads.
nonisolated struct PlaceGrid: Sendable {
    private struct Square: Hashable {
        var x: Int
        var y: Int
    }

    private static let side = MKMapSize.world.width / 16384

    private let squares: [Square: [MapPlace]]

    @concurrent static func make(_ places: [Place]) async -> PlaceGrid {
        PlaceGrid(places)
    }

    private init(_ places: [Place]) {
        squares = Dictionary(grouping: places.map(MapPlace.init)) {
            Square(x: Int($0.point.x / Self.side), y: Int($0.point.y / Self.side))
        }
    }

    func forEach(in rect: MKMapRect, _ body: (MapPlace) -> Void) {
        guard !rect.isNull else { return }
        let columns = Int(rect.minX / Self.side)...Int(rect.maxX / Self.side)
        let rows = Int(rect.minY / Self.side)...Int(rect.maxY / Self.side)
        if columns.count * rows.count > squares.count {
            for square in squares.values {
                for place in square where rect.contains(place.point) { body(place) }
            }
        } else {
            for x in columns {
                for y in rows {
                    for place in squares[Square(x: x, y: y)] ?? [] where rect.contains(place.point) { body(place) }
                }
            }
        }
    }
}

/// A large area, of which the map asks only the most important places.
nonisolated struct OverviewArea: Sendable {
    let rect: MKMapRect
    /// The one of the map when it asked.
    let zoom: Double

    /// Two levels closer, the same area has more to tell.
    func isEnough(at zoom: Double) -> Bool { zoom <= self.zoom + 2 }
}

/// What the map knows of the places now.
nonisolated struct PlaceIndex: Sendable {
    var cells: [Cell: PlaceGrid] = [:]
    var overview: (places: PlaceGrid, area: OverviewArea)?

    /// Far out only the overview. Closer the cells, and the overview where a cell is not there yet.
    func forEach(in rect: MKMapRect, zoom: Double, _ body: (MapPlace) -> Void) {
        guard zoom >= MapZoom.allPlaces else {
            overview?.places.forEach(in: rect, body)
            return
        }
        for cell in Cell.covering(rect) {
            if let grid = cells[cell] {
                grid.forEach(in: rect, body)
            } else {
                overview?.places.forEach(in: rect.intersection(cell.mapRect), body)
            }
        }
    }

    /// Far out only stations react: the other dots are too close together to choose one.
    func nearest(to point: MKMapPoint, within distance: Double, zoom: Double) -> MapPlace? {
        var best: (place: MapPlace, distance: Double)?
        let side = MKMapSize(width: 2 * distance, height: 2 * distance)
        forEach(in: MKMapRect(center: point, size: side), zoom: zoom) { place in
            guard zoom >= MapZoom.tappable || place.mode == .rail else { return }
            let found = hypot(place.point.x - point.x, place.point.y - point.y)
            if found <= min(distance, best?.distance ?? .infinity) { best = (place, found) }
        }
        return best?.place
    }
}
