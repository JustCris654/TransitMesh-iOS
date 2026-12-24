import Foundation

extension Vehicle {
    /// In a December morning a new position came every 30 to 45 seconds in Rome and Venice and every 60 in South Tyrol. All
    /// but 1 of 2,000 in the first two were younger than this when they arrived, and 93 of 100 in the third.
    public static let doubtAge: TimeInterval = 180
    /// After this the vehicle is somewhere else, or not on the road any more.
    public static let lostAge: TimeInterval = 300
}

/// A vehicle between two answers. It goes from one measured position to the next in the time that it took, and never ahead
/// of what was measured: so it is where it was some time ago, and `Place.measuredAt` says when.
public struct VehicleMotion: Hashable, Sendable {
    public struct Place: Hashable, Sendable {
        public var coordinate: Coordinate
        /// Degrees clockwise from north. `nil`: not known.
        public var heading: Double?
        public var measuredAt: Date
        /// On the track.
        fileprivate var length: Double?
    }

    /// As the last answer had it.
    public private(set) var vehicle: Vehicle
    private var track: Track?
    /// When it leaves the stops of the track, as was known when it was first seen: to tell on which of two ways through one
    /// place it is.
    private let times: [Date]
    private var start: Place
    private var end: Place
    private var startedAt = Date.distantPast

    /// One that goes straight from one position to the next.
    public init(_ vehicle: Vehicle) { self.init(vehicle, track: nil, times: []) }

    /// `track`: of `trip`.
    public init(_ vehicle: Vehicle, of trip: Trip, track: Track?) {
        self.init(vehicle, track: track, times: trip.calls.map(\.departure.best.instant))
    }

    fileprivate init(_ vehicle: Vehicle, track: Track?, times: [Date]) {
        self.vehicle = vehicle
        self.track = track
        self.times = times
        end = Place(vehicle, on: track, after: nil, times: times)
        start = end
    }

    fileprivate var hasTrack: Bool { track != nil }

    /// From its next position on: the last one was measured before the track.
    fileprivate mutating func follow(_ new: Track?) {
        (track, start.length, end.length) = (new, nil, nil)
    }

    /// What a new answer says of the same vehicle, or of another one that runs the trip now.
    public mutating func take(_ new: Vehicle, at now: Date) {
        guard new.measuredAt > vehicle.measuredAt else { return }
        let here = place(at: now)
        var next = Place(new, on: track, after: end.length, times: times)
        if let (last, length) = both(here.length, next.length) {
            // The position is not exact: a vehicle that stands seems to go back and forth.
            if length < last, length > last - 50 {
                (next.coordinate, next.heading, next.length) = (here.coordinate, here.heading, last)
            }
        } else if here.coordinate.distance(to: next.coordinate) >= 20 {
            next.heading = here.coordinate.heading(to: next.coordinate)
        } else {
            next.heading = next.heading ?? here.heading
        }
        // Nobody knows how it got there: after a while without answers, and on the way back of its line.
        let isJump =
            new.id != vehicle.id || next.measuredAt.timeIntervalSince(here.measuredAt) > 120
            || both(here.length, next.length).map { $1 < $0 } == true
        (vehicle, start, end, startedAt) = (new, isJump ? next : here, next, now)
    }

    /// `jumps`: where it was last measured, for who does not want moving things.
    public func place(at now: Date, jumps: Bool = false) -> Place {
        let duration = end.measuredAt.timeIntervalSince(start.measuredAt)
        let part = now.timeIntervalSince(startedAt) / min(duration, 60)
        guard !jumps, duration > 0, part < 1 else { return end }
        var place = end
        place.measuredAt = start.measuredAt + duration * max(0, part)
        if let track, let (first, last) = both(start.length, end.length) {
            place = track.place(at: first + (last - first) * max(0, part), measuredAt: place.measuredAt)
        } else {
            place.length = nil
            place.coordinate = start.coordinate.point(on: end.coordinate, part: max(0, part))
        }
        return place
    }

    /// The stop where it goes, or stands: its position in those of the track. `nil` when it is not on the line of its run.
    public func nextStop(at now: Date, jumps: Bool = false) -> Int? {
        place(at: now, jumps: jumps).length.flatMap { track?.stop(after: $0) }
    }
}

private func both(_ one: Double?, _ two: Double?) -> (Double, Double)? {
    if let one, let two { (one, two) } else { nil }
}

extension VehicleMotion.Place {
    fileprivate init(_ vehicle: Vehicle, on track: Track?, after last: Double?, times: [Date]) {
        self.init(coordinate: vehicle.coordinate, heading: vehicle.bearing, measuredAt: vehicle.measuredAt)
        guard let track, let length = track.length(of: vehicle, after: last, times: times) else { return }
        self = track.place(at: length, measuredAt: vehicle.measuredAt)
    }
}

/// The line that a run follows, with its stops: to say where on it a vehicle is. All lengths are metres from its start.
public struct Track: Hashable, Sendable {
    private let path: [Coordinate]
    /// Of each point of `path`.
    private let lengths: [Double]
    private let stops: [StopID]
    private let stopLengths: [Double]

    /// `nil` for a run without a line. All its points are compared with all the stops.
    @concurrent
    public static func made(of path: [Coordinate], stops: [Stop]) async -> Track? {
        path.count > 1 ? Track(path: path, stops: stops) : nil
    }

    private init(path: [Coordinate], stops: [Stop]) {
        var lengths = [0.0]
        for (one, two) in zip(path, path.dropFirst()) { lengths.append(lengths[lengths.count - 1] + one.distance(to: two)) }
        (self.path, self.lengths, self.stops) = (path, lengths, stops.map(\.id))
        stopLengths = zip(stops, path.points(of: stops.map(\.coordinate))).map { stop, point in
            // Along a railway two points can be a kilometre apart: on the lines before and after the nearest one.
            let lines = [point - 1, point].filter { $0 >= 0 && $0 + 1 < path.count }
            return lines.map { stop.coordinate.nearest(from: path[$0], to: path[$0 + 1], startingAt: lengths[$0]) }
                .min { $0.away < $1.away }?.length ?? 0
        }
    }

    /// `last`: where the vehicle was measured before. `times`: when it leaves the stops. `nil` when it is not on the line.
    fileprivate func length(of vehicle: Vehicle, after last: Double?, times: [Date]) -> Double? {
        let passages = passages(at: vehicle.coordinate)
        if let last {
            // It goes on along its line, but no position is exact: it can be a little behind. The nearest place would be wrong
            // after it has turned round on the same road, because that is on the way out, and moves back from then on. In 20
            // minutes of three feeds 126 of 668 runs with two ways through one place were on the wrong one like that, and 166
            // near the stop that the feed names, often far ahead: many name the last one that was served. So they are 13.
            func way(to length: Double) -> Double { length < last ? (last - length) * 20 : length - last }
            if let next = passages.min(by: { way(to: $0) < way(to: $1) }), next > last - 50 { return next }
        }
        // Seen for the first time, or on the wrong way until now: near the stop that its feed names.
        let expected = length(of: vehicle.stop, near: times.firstIndex { $0 > vehicle.measuredAt } ?? times.count - 1)
        return passages.min { abs($0 - expected) < abs($1 - expected) }
    }

    /// Where it comes to a position: a line can pass twice at one place, or go back along the same road.
    ///
    /// Empty when the position is not on it: a detour, the way to the depot, or a feed that has no lines, where the backend
    /// joins the stops. Of 40 vehicles 37 were less than 15 metres away, the others more than 100.
    private func passages(at position: Coordinate) -> [Double] {
        let found = path.indices.dropLast().map { position.nearest(from: path[$0], to: path[$0 + 1], startingAt: lengths[$0]) }
        guard let least = found.map(\.away).min(), least < 60 else { return [] }
        var passages: [(away: Double, length: Double)] = []
        var previous = -Double.infinity
        for place in found where place.away < least + 30 {
            if place.length - previous >= 60 {
                passages.append(place)
            } else if place.away < passages[passages.count - 1].away {
                passages[passages.count - 1] = place
            }
            previous = place.length
        }
        return passages.map(\.length)
    }

    /// The one nearest to the stop at `index`: a circular line ends where it starts. That one when the stop is not known.
    private func length(of stop: StopID?, near index: Int) -> Double {
        let nearest = stops.indices.filter { stops[$0] == stop }.min { abs($0 - index) < abs($1 - index) } ?? index
        return stopLengths.indices.contains(nearest) ? stopLengths[nearest] : 0
    }

    fileprivate func stop(after length: Double) -> Int? {
        // The length of a bus: one that stands at a stop is not past it.
        stopLengths.firstIndex { $0 > length - 30 } ?? stops.indices.last
    }

    fileprivate func place(at length: Double, measuredAt: Date) -> VehicleMotion.Place {
        // The points are a few metres apart in a bend: the direction is the one of the whole vehicle.
        let (back, front) = (point(at: length - 15), point(at: length + 15))
        return VehicleMotion.Place(
            coordinate: point(at: length), heading: back.heading(to: front), measuredAt: measuredAt, length: length)
    }

    private func point(at length: Double) -> Coordinate {
        var (low, high) = (0, path.count - 1)
        while high - low > 1 {
            let middle = (low + high) / 2
            if lengths[middle] <= length { low = middle } else { high = middle }
        }
        let whole = lengths[high] - lengths[low]
        return path[low].point(on: path[high], part: whole > 0 ? min(max((length - lengths[low]) / whole, 0), 1) : 0)
    }
}

extension Leg {
    /// Of a ride, from the first to the last.
    public var stops: [Stop] {
        func stop(_ end: LegEnd) -> [Stop] {
            if case .stop(let id) = end.kind { [Stop(id: id, name: end.name, coordinate: end.coordinate)] } else { [] }
        }
        return stop(from) + (ride?.passes.map(\.stop) ?? []) + stop(to)
    }

    /// The vehicle of a ride, that goes on from where `known` has it.
    ///
    /// Until it has left the stop of the traveller it is not on the line of the leg, however near it is: a run can end where
    /// it starts, or come back along the same road. So 4 of 13 rides in Rome had a next stop behind the traveller's one, up
    /// to 72 minutes before their vehicle came.
    public func motion(after known: VehicleMotion?, at now: Date) async -> VehicleMotion? {
        guard let ride, let vehicle = ride.vehicle else { return nil }
        if var known, known.hasTrack == ride.isGone {
            known.take(vehicle, at: now)
            return known
        }
        let track = ride.isGone ? await Track.made(of: path, stops: stops) : nil
        guard var known else {
            let times = [departure.best] + ride.passes.map(\.departure) + [arrival.best]
            return VehicleMotion(vehicle, track: track, times: times.map(\.instant))
        }
        known.follow(track)
        known.take(vehicle, at: now)
        return known
    }
}

extension Coordinate {
    fileprivate func point(on other: Coordinate, part: Double) -> Coordinate {
        Coordinate(
            latitude: latitude + (other.latitude - latitude) * part, longitude: longitude + (other.longitude - longitude) * part)
    }

    /// Degrees clockwise from north.
    fileprivate func heading(to other: Coordinate) -> Double {
        let (east, north) = metres(to: other)
        return (atan2(east, north) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The nearest point of a line, by its length, and how far away it is.
    fileprivate func nearest(
        from one: Coordinate, to two: Coordinate, startingAt length: Double
    ) -> (away: Double, length: Double) {
        let (line, own) = (one.metres(to: two), one.metres(to: self))
        let square = line.east * line.east + line.north * line.north
        let part = square > 0 ? min(max((own.east * line.east + own.north * line.north) / square, 0), 1) : 0
        let away = hypot(own.east - part * line.east, own.north - part * line.north)
        return (away, length + part * square.squareRoot())
    }
}
