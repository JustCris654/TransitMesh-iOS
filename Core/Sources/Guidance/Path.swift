import Domain
import Foundation

/// A line on the map with the distance of each of its points from the start.
struct Path: Equatable, Sendable {
    let points: [Coordinate]
    /// Metres. As many as `points`.
    let alongs: [Double]

    init(_ points: [Coordinate]) {
        self.points = points
        var along = 0.0
        alongs = points.indices.map { index in
            if index > 0 { along += points[index - 1].distance(to: points[index]) }
            return along
        }
    }

    var length: Double { alongs.last ?? 0 }
}

extension Path: Codable {
    /// Only the points: a line has thousands of them, and the distances follow.
    init(from decoder: any Decoder) throws {
        self.init(try [Coordinate](from: decoder))
    }

    func encode(to encoder: any Encoder) throws {
        try points.encode(to: encoder)
    }
}

/// Where a line passes a point.
struct Projection: Equatable, Sendable {
    /// Metres from the start of the line.
    var along: Double
    /// Metres from the line.
    var beside: Double
}

extension Path {
    /// A stop this close to the line is on it, and the line comes back to another one only later.
    private static let stopBeside = 60.0
    private static let stopAgain = 150.0
    /// Parts of a line whose distances from a point differ by less than this are about as near: the two directions of a road.
    private static let sameRoad = 20.0
    /// Closer than this along the line, they are one part.
    private static let samePart = 100.0
    /// Less is rounding, and says nothing.
    private static let rounding = 0.000_001

    // A line often goes back over itself for some metres, at a pier or at the end of a street. There every point has two
    // places on it that are as near as each other, and `after` tells them apart: nobody turns back, so it is the first one
    // that is not behind it.

    /// The nearest point of the part between two distances from the start.
    func nearest(
        to point: Coordinate, from: Double = 0, to: Double = .infinity, after: Double = -.infinity
    ) -> Projection {
        let found = projections(of: point, from: from, to: to)
        guard let least = found.map(\.beside).min() else { return Projection(along: max(0, from), beside: .infinity) }
        let nearest = found.filter { $0.beside <= least + Self.rounding }
        return nearest.first { $0.along >= after } ?? nearest[nearest.count - 1]
    }

    /// Where the part between two distances from the start passes a point, in order: more than once on a road that the line
    /// uses twice.
    func passes(of point: Coordinate, from: Double, to: Double, after: Double = -.infinity) -> [Projection] {
        let found = projections(of: point, from: from, to: to)
        let least = found.map(\.beside).min() ?? .infinity
        var passes: [Projection] = []
        for part in found where part.beside <= least + Self.sameRoad {
            guard let last = passes.last, part.along - last.along <= Self.samePart else {
                passes.append(part)
                continue
            }
            let isAsNear = abs(part.beside - last.beside) <= Self.rounding
            if isAsNear ? last.along < after : part.beside < last.beside { passes[passes.count - 1] = part }
        }
        return passes
    }

    /// Of the passes the one closest to `around` along the line.
    func pass(
        of point: Coordinate, from: Double, to: Double, around: Double, after: Double = -.infinity
    ) -> Projection {
        passes(of: point, from: from, to: to, after: after).min { abs($0.along - around) < abs($1.along - around) }
            ?? Projection(along: max(0, from), beside: .infinity)
    }

    /// Where the stops of a trip are. A stop can come twice: each one is looked for after the one before it.
    func places(of stops: [Coordinate]) -> [Double] {
        var from = 0.0
        return stops.map { stop in
            let plane = Plane(around: stop)
            var best = Projection(along: from, beside: .infinity)
            for index in segments(from: from) {
                if best.beside <= Self.stopBeside, alongs[index - 1] > best.along + Self.stopAgain { break }
                let found = projection(on: plane, ofSegmentTo: index, from: from, to: .infinity)
                if found.beside < best.beside - Self.rounding { best = found }
            }
            from = best.along
            return best.along
        }
    }

    /// `nil` for a line without points.
    func point(at along: Double) -> Coordinate? {
        let end = alongs.partitionPoint { $0 >= along }
        guard end > 0, end < points.count else { return end == 0 ? points.first : points.last }
        let (start, stop) = (points[end - 1], points[end])
        let share = (along - alongs[end - 1]) / (alongs[end] - alongs[end - 1])
        return Coordinate(
            latitude: start.latitude + (stop.latitude - start.latitude) * share,
            longitude: start.longitude + (stop.longitude - start.longitude) * share)
    }

    /// On each segment.
    private func projections(of point: Coordinate, from: Double, to: Double) -> [Projection] {
        let plane = Plane(around: point)
        return segments(from: from).prefix { alongs[$0 - 1] <= to }
            .map { projection(on: plane, ofSegmentTo: $0, from: from, to: to) }
    }

    /// The points where the segments end that are not over at `from`.
    private func segments(from: Double) -> Range<Int> {
        let first = max(1, alongs.partitionPoint { $0 >= from })
        return first..<max(first, points.count)
    }

    private func projection(on plane: Plane, ofSegmentTo index: Int, from: Double, to: Double) -> Projection {
        let (a, b) = (plane.place(of: points[index - 1]), plane.place(of: points[index]))
        let (dx, dy) = (b.x - a.x, b.y - a.y)
        let start = alongs[index - 1]
        let length = alongs[index] - start
        guard length > 0 else { return Projection(along: start, beside: hypot(a.x, a.y)) }
        func limited(_ share: Double) -> Double { min(1, max(0, share)) }
        let nearest = limited(-(a.x * dx + a.y * dy) / (dx * dx + dy * dy))
        let share = min(limited((to - start) / length), max(limited((from - start) / length), nearest))
        // Exactly the point at the end, where a stop can be.
        let along = share == 1 ? alongs[index] : start + share * length
        return Projection(along: along, beside: hypot(a.x + dx * share, a.y + dy * share))
    }
}

/// Metres to the east and north of a point: exact enough for one street.
private struct Plane {
    let origin: Coordinate
    let metresPerDegreeEast: Double
    static let metresPerDegreeNorth = 111_195.0

    init(around origin: Coordinate) {
        self.origin = origin
        metresPerDegreeEast = Self.metresPerDegreeNorth * cos(origin.latitude * .pi / 180)
    }

    func place(of point: Coordinate) -> (x: Double, y: Double) {
        (
            (point.longitude - origin.longitude) * metresPerDegreeEast,
            (point.latitude - origin.latitude) * Self.metresPerDegreeNorth
        )
    }
}

extension [Double] {
    /// The first position whose value and all after it fulfil the condition, in an array that rises.
    fileprivate func partitionPoint(where isAfter: (Double) -> Bool) -> Int {
        var (low, high) = (0, count)
        while low < high {
            let middle = (low + high) / 2
            if isAfter(self[middle]) { high = middle } else { low = middle + 1 }
        }
        return low
    }
}
