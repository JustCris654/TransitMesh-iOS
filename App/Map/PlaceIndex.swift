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
        mode = place.modes.main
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
    /// In the order of the backend: stations first, then those with the most lines.
    private let important: [MapPlace]

    @concurrent static func make(_ places: [Place]) async -> PlaceGrid {
        PlaceGrid(places)
    }

    private init(_ places: [Place]) {
        let places = places.map(MapPlace.init)
        squares = Dictionary(grouping: places) {
            Square(x: Int($0.point.x / Self.side), y: Int($0.point.y / Self.side))
        }
        important = Array(places.prefix(Self.importantCount))
    }

    private static let importantCount = 130

    /// The most important ones of a cell, as many as an overview would have there.
    func importantPlaces(zoom: Double) -> ArraySlice<MapPlace> {
        important.prefix(Int((Double(Self.importantCount) * exp2(2 * (zoom - MapZoom.allPlaces))).rounded(.up)))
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
    /// The traveller does not want to see some of them.
    var layers = MapLayers()

    func forEach(in rect: MKMapRect, zoom: Double, _ body: (MapPlace) -> Void) {
        let body = { (place: MapPlace) in if !layers.hides(place.place.modes) { body(place) } }
        if zoom < MapZoom.allPlaces {
            forEachImportant(in: rect, zoom: zoom, body)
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

    /// Those of the overview. Where it does not reach, or is of a much larger area, those of the cells that are here:
    /// a new overview may take long, or never come.
    private func forEachImportant(in rect: MKMapRect, zoom: Double, _ body: (MapPlace) -> Void) {
        let answered = overview.flatMap { $0.area.isEnough(at: zoom) ? $0.area.rect : nil } ?? .null
        overview?.places.forEach(in: rect) { place in
            if answered.contains(place.point) || cells[Cell(containing: place.point)] == nil { body(place) }
        }
        for (cell, grid) in cells where cell.mapRect.intersects(rect) {
            for place in grid.importantPlaces(zoom: zoom) where rect.contains(place.point) && !answered.contains(place.point) {
                body(place)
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
