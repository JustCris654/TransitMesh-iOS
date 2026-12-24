import Domain
import Foundation

/// The line of a leg, and where on it the vehicle is due. That of a ride goes on before and after the traveller's own
/// stops, once its trip is known.
struct LegTrack: Codable, Equatable, Sendable {
    struct Stop: Codable, Equatable, Sendable {
        var id: StopID
        var name: String
        var coordinate: Coordinate
        var arrival: ServiceTime
        var departure: ServiceTime
        var isSkipped: Bool
        /// Metres from the start of the line.
        var along: Double
    }

    var path: Path
    /// `false`: only straight lines between the stops, so nobody can be beside the line.
    var isExact: Bool
    /// Empty for a walk.
    var stops: [Stop]
    /// From the first to the last stop of the trip, not only those of the ride.
    var isWhole: Bool
    /// Where the traveller gets on and off, in `stops`.
    var board: Int
    var alight: Int
}

extension LegTrack {
    /// As far as the journey knows it.
    init(_ leg: Leg) {
        guard let ride = leg.ride else {
            self.init(path: Path(leg.path), isExact: true, stops: [], isWhole: false, board: 0, alight: 0)
            return
        }
        let calls =
            [Stop(leg.from, of: ride, at: leg.departure.best, isSkipped: ride.skipsStart)] + ride.passes.map(Stop.init)
            + [Stop(leg.to, of: ride, at: leg.arrival.best, isSkipped: ride.skipsEnd)]
        self.init(along: leg.path, calls: calls, isWhole: false, board: 0, alight: calls.count - 1)
    }

    /// The whole line of `trip`, with the times that the journey has for the ride. `nil` when it is another run, or another
    /// version of it with other stops.
    init?(_ leg: Leg, on trip: Trip) {
        guard let ride = leg.ride, ride.run == trip.run, 0 <= ride.board, ride.board < ride.alight,
            ride.alight < trip.calls.count, leg.from.isAt(trip.calls[ride.board].stop), leg.to.isAt(trip.calls[ride.alight].stop)
        else { return nil }
        self.init(along: trip.path, calls: trip.calls.map(Stop.init), isWhole: true, board: ride.board, alight: ride.alight)
        takeTimes(of: leg)
    }

    private init(along given: [Coordinate], calls: [Stop], isWhole: Bool, board: Int, alight: Int) {
        let line = Path(given)
        let isSketch = given.count < 2 || line.length / Double(given.count) > Settings.sketch
        let path = isSketch ? Path(calls.map(\.coordinate)) : line
        var stops = calls
        for (index, along) in path.places(of: calls.map(\.coordinate)).enumerated() { stops[index].along = along }
        self.init(
            path: path, isExact: !isSketch && given.count > calls.count, stops: stops, isWhole: isWhole, board: board,
            alight: alight)
    }

    /// Takes the times of the ride from the journey. Nothing is known of the stops before and after it: the vehicle is there
    /// as much later as at the two ends of the ride.
    mutating func takeTimes(of leg: Leg) {
        guard let ride = leg.ride else { return }
        let laterAtStart = leg.departure.best.instant.timeIntervalSince(stops[board].departure.instant)
        let laterAtEnd = leg.arrival.best.instant.timeIntervalSince(stops[alight].arrival.instant)
        for index in 0...board { stops[index].move(by: laterAtStart) }
        for index in alight..<stops.count { stops[index].move(by: laterAtEnd) }
        // As written in the journey: at the end of a ride its clock can be another one.
        (stops[board].departure, stops[alight].arrival) = (leg.departure.best, leg.arrival.best)
        (stops[board].isSkipped, stops[alight].isSkipped) = (ride.skipsStart, ride.skipsEnd)
        guard ride.passes.count == alight - board - 1 else { return }
        for (index, pass) in zip(board + 1..<alight, ride.passes) {
            (stops[index].arrival, stops[index].departure) = (pass.arrival, pass.departure)
            stops[index].isSkipped = pass.isSkipped
        }
    }

    var boardAlong: Double { stops[board].along }
    var alightAlong: Double { stops[alight].along }

    /// When the vehicle is due at a point of its line.
    func time(at along: Double) -> Date {
        guard let next = stops.firstIndex(where: { $0.along >= along }) else { return stops[stops.count - 1].arrival.instant }
        if next == 0 { return stops[0].departure.instant }
        let (from, to) = (stops[next - 1], stops[next])
        let share = (along - from.along) / (to.along - from.along)
        return from.departure.instant + to.arrival.instant.timeIntervalSince(from.departure.instant) * share
    }

    /// How late a vehicle is that is at a point of its line. One that stands at a stop as long as planned is not.
    func lag(at along: Double, now: Date) -> TimeInterval {
        let standsAt = stops.first {
            $0.departure.instant > $0.arrival.instant && now >= $0.arrival.instant && abs($0.along - along) <= Settings.standing
        }
        if let standsAt { return max(0, now.timeIntervalSince(standsAt.departure.instant)) }
        return now.timeIntervalSince(time(at: along))
    }

    /// Where on its line the vehicle is due at a time.
    func along(at time: Date) -> Double {
        guard let next = stops.firstIndex(where: { $0.arrival.instant > time }) else { return stops[stops.count - 1].along }
        if next == 0 { return stops[0].along }
        let (from, to) = (stops[next - 1], stops[next])
        // The timetable of a town gives some hops no time at all.
        let onTheWay = max(0.001, to.arrival.instant.timeIntervalSince(from.departure.instant))
        return from.along + (to.along - from.along) * max(0, time.timeIntervalSince(from.departure.instant)) / onTheWay
    }
}

extension LegTrack.Stop {
    fileprivate init(_ end: LegEnd, of ride: Ride, at time: ServiceTime, isSkipped: Bool) {
        self.init(
            // A ride has a stop at both ends.
            id: end.stop ?? StopID(feed: ride.run.feed, stop: ""), name: end.name, coordinate: end.coordinate, arrival: time,
            departure: time, isSkipped: isSkipped, along: 0)
    }

    fileprivate init(_ pass: Ride.Pass) {
        self.init(
            id: pass.stop.id, name: pass.stop.name, coordinate: pass.stop.coordinate, arrival: pass.arrival,
            departure: pass.departure, isSkipped: pass.isSkipped, along: 0)
    }

    fileprivate init(_ call: Trip.Call) {
        self.init(
            id: call.stop.id, name: call.stop.name, coordinate: call.stop.coordinate, arrival: call.arrival.best,
            departure: call.departure.best, isSkipped: call.state == .canceled, along: 0)
    }

    fileprivate mutating func move(by seconds: TimeInterval) {
        arrival.instant += seconds
        departure.instant += seconds
    }
}

extension LegEnd {
    var stop: StopID? { if case .stop(let stop) = kind { stop } else { nil } }

    /// Another platform of the station is another stop.
    fileprivate func isAt(_ stop: Stop) -> Bool {
        self.stop == stop.id || coordinate.distance(to: stop.coordinate) <= Settings.platform
    }
}
