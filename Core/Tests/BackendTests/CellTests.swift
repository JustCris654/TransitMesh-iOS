import Domain
import Testing

@Test func cellsCoverTheAreaOnTheScreen() {
    let rome = Area(south: 41.85, west: 12.40, north: 41.95, east: 12.60)
    let cells = Cell.covering(rome)
    #expect(cells.first == Cell(containing: rome.center))
    #expect(cells.allSatisfy { $0.area.intersects(rome) })
    let corners = [(41.85, 12.40), (41.85, 12.60), (41.95, 12.40), (41.95, 12.60)].map { Coordinate(latitude: $0, longitude: $1) }
    #expect(corners.allSatisfy { corner in cells.contains { $0.area.contains(corner) } })
}

@Test func aMapAcrossTheEdgeOfTheWorld() {
    #expect(Cell.covering(Area(south: -18, west: 179.91, north: -17, east: -179.91)).isEmpty)
    #expect(Cell.covering(Area(south: 41.9, west: -200, north: 41.9, east: 200)).count == 2048)
}
