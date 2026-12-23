import Foundation

/// A square of the web map grid at zoom 11, about 14 km wide in Italy: what the app loads and keeps of the map at once.
public struct Cell: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int

    static let perSide = 2048.0

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    public init(containing point: Coordinate) {
        let latitude = min(max(point.latitude, -85), 85) * .pi / 180
        let longitude = min(max(point.longitude, -180), 179.999)
        x = Int(((longitude + 180) / 360 * Self.perSide).rounded(.down))
        y = Int(((1 - asinh(tan(latitude)) / .pi) / 2 * Self.perSide).rounded(.down))
    }

    public var area: Area {
        func latitude(_ y: Int) -> Double { atan(sinh(.pi * (1 - 2 * Double(y) / Self.perSide))) * 180 / .pi }
        func longitude(_ x: Int) -> Double { Double(x) / Self.perSide * 360 - 180 }
        return Area(south: latitude(y + 1), west: longitude(x), north: latitude(y), east: longitude(x + 1))
    }

    /// The cells that an area touches, the nearest to its centre first. None when the map shows the antimeridian: its
    /// west is then more than its east, and there are no stops of ours.
    public static func covering(_ area: Area) -> [Cell] {
        guard area.west <= area.east, area.south <= area.north else { return [] }
        let first = Cell(containing: Coordinate(latitude: area.north, longitude: area.west))
        let last = Cell(containing: Coordinate(latitude: area.south, longitude: area.east))
        let middle = Cell(containing: area.center)
        func distance(_ cell: Cell) -> Int { abs(cell.x - middle.x) + abs(cell.y - middle.y) }
        return (first.y...last.y).flatMap { y in (first.x...last.x).map { Cell(x: $0, y: y) } }
            .sorted { distance($0) < distance($1) }
    }
}
