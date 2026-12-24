import Foundation

extension Journey {
    /// The same journey with another departure in place of the ride at `index` of `legs`, ready for `updated(with:)`.
    ///
    /// `trip` is the run of `alternative`, and tells its present times. When they do not fit any more, or when the
    /// alternative is one that does not keep the connections, the result has an `obstacle`: see
    /// `search(fromRideAt:toCatch:of:at:)`. `nil` when `trip` is another run.
    public func taking(_ alternative: Ride.Alternative, forRideAt index: Int, trip: Trip, at now: Date) -> Journey? {
        guard let old = legs[index].ride else { return nil }
        // A refresh can have come since the traveller chose it: the run is the same, its times are not.
        let alternative = old.alternatives.first { $0.run == alternative.run } ?? alternative
        guard trip.run == alternative.run, 0 <= alternative.board, alternative.board < alternative.alight,
            alternative.alight < trip.calls.count
        else { return nil }
        let start = legs[..<index].lastIndex { $0.ride != nil }.map { $0 + 1 } ?? 0
        let end = legs[(index + 1)...].firstIndex { $0.ride != nil } ?? legs.count

        var leg = Leg(alternative, of: trip, at: now)
        guard var ride = leg.ride else { return nil }
        ride.alternativesAfter = old.alternativesAfter
        ride.alternatives = old.alternatives.filter { $0.run != alternative.run }
        if problem(ofRideAt: index) == nil {
            // So that the traveller can go back to it.
            ride.alternatives.append(
                Ride.Alternative(
                    run: old.run, line: old.line, headsign: old.headsign, trainNumber: old.trainNumber, from: legs[index].from,
                    to: legs[index].to, departure: legs[index].departure, arrival: legs[index].arrival, state: old.state,
                    knownAt: old.knownAt, board: old.board, alight: old.alight, walkAfter: duration(of: index + 1..<end),
                    keepsConnections: end == legs.count || problem(ofRideAt: end) == nil))
            ride.alternatives.sort { $0.departure.best < $1.departure.best }
        }
        leg.kind = .ride(ride)

        var journey = self
        let (before, after) = (way(start..<index, to: alternative), way(index + 1..<end, from: alternative))
        journey.legs.replaceSubrange(start..<end, with: before + [leg] + after)
        // Who takes another first ride after the time to leave may still be at home, or at the stop already.
        let latest = journey.latestDeparture
        let staysLeft = hasLeft(at: now) && (index != rides.first || latest < now)
        journey.fitWalks(leaving: staysLeft ? departure.instant : max(now, latest))
        return journey
    }

    /// The search that takes the place of the rest of the journey, from the stop where the ride at `index` starts. For
    /// an `obstacle`, and for an `alternative` that does not keep the connections: it finds that one, or what is better.
    ///
    /// Who has not left yet starts where the journey does, because the way to the first stop has to change too.
    public func search(
        fromRideAt index: Int, toCatch alternative: Ride.Alternative?, of request: JourneyRequest, at now: Date
    ) -> JourneyRequest {
        var search = request
        // Some minutes more, because the search walks from the middle of the station to the platform.
        let catching = alternative.map { $0.departure.best.instant - 300 }
        if index != rides.first || hasLeft(at: now) {
            let ready = readyAt(index).instant
            search.origin = legs[index].from.coordinate
            search.time = .departure(max(now, ready, catching ?? ready))
        } else if let catching {
            search.time = .departure(max(now, catching - duration(of: 0..<index)))
        } else if case .departure(let earliest) = request.time, earliest < now {
            search.time = .now
        }
        return search
    }

    private func duration(of legs: Range<Int>) -> TimeInterval { self.legs[legs].map(\.duration).reduce(0, +) }

    /// The legs before a ride, for one that leaves from where `alternative` does.
    private func way(_ range: Range<Int>, to alternative: Ride.Alternative) -> [Leg] {
        var way = Array(legs[range])
        let (old, new) = (legs[range.upperBound].from, alternative.from)
        guard new.kind != old.kind else { return way }
        let last = range.lowerBound > 0 ? legs[range.lowerBound - 1] : nil
        if last?.to.kind == new.kind { return [] }
        var walk = way.last?.mode == .walk ? way.removeLast() : Leg(standingAt: old, alternative.departure.best)
        walk.extend(to: new)
        if let last, let ride = legs[range.upperBound].ride, alternative.keepsConnections,
            ride.alternatives.contains(alternative), ride.alternativesAfter == last.arrival.best.instant
        {
            // How long the walk takes is not in the data, but the backend says that it fits, with a minute to change. That
            // holds for the arrival that it was said for: a later one makes the change shorter, not the walk.
            let known = alternative.departure.best.instant.timeIntervalSince(last.arrival.best.instant) - 60
            walk.arrival.best.instant = min(walk.arrival.best.instant, walk.departure.best.instant + max(0, known))
        }
        return way + [walk]
    }

    /// The legs after a ride, for one that ends where `alternative` does.
    private func way(_ range: Range<Int>, from alternative: Ride.Alternative) -> [Leg] {
        var way = Array(legs[range])
        let (old, new) = (legs[range.lowerBound - 1].to, alternative.to)
        guard new.kind != old.kind else { return way }
        if range.upperBound < legs.count, legs[range.upperBound].from.kind == new.kind { return [] }
        var walk = way.first?.mode == .walk ? way.removeFirst() : Leg(standingAt: old, alternative.arrival.best)
        walk.extend(from: new)
        let rest = way.map(\.duration).reduce(0, +)
        walk.arrival.best.instant = walk.departure.best.instant + max(0, alternative.walkAfter - rest)
        return [walk] + way
    }
}

extension Leg {
    /// The ride of `alternative`, without other departures. With the times of its trip, but for live ones that the feed has
    /// dropped a moment ago: as in an open journey, they count more than the timetable for two minutes.
    fileprivate init(_ alternative: Ride.Alternative, of trip: Trip, at now: Date) {
        let calls = trip.calls[alternative.board...alternative.alight]
        let (first, last) = (trip.calls[alternative.board], trip.calls[alternative.alight])
        // Also when only a stop between the two has a prediction, as for the backend.
        let isLive = calls.contains { $0.state.isLive }
        let isDropped =
            !isLive && trip.state != .canceled && alternative.state == .live
            && now.timeIntervalSince(alternative.knownAt) <= RunState.liveLimit
        var ride = Ride(
            run: trip.run, line: alternative.line, headsign: alternative.headsign, trainNumber: alternative.trainNumber,
            state: trip.state == .canceled ? .canceled : isLive || isDropped ? .live : .timetable,
            knownAt: isDropped ? alternative.knownAt : trip.receivedAt, board: alternative.board, alight: alternative.alight,
            passes: calls.dropFirst().dropLast().map {
                Ride.Pass(
                    stop: $0.stop, arrival: $0.arrival.best, departure: $0.departure.best, isSkipped: $0.state == .canceled)
            },
            alerts: trip.alerts, isTightChange: false, alternatives: [])
        ride.skipsStart = first.state == .canceled
        ride.skipsEnd = last.state == .canceled
        let path = trip.path(from: alternative.board, to: alternative.alight)
        self.init(
            kind: .ride(ride), from: alternative.from, to: alternative.to,
            departure: isDropped ? alternative.departure : first.departure,
            arrival: isDropped ? alternative.arrival : last.arrival,
            distance: Int(zip(path, path.dropFirst()).map { $0.distance(to: $1) }.reduce(0, +)), path: path)
    }
}

extension Leg {
    /// A walk of no length, to be extended.
    fileprivate init(standingAt end: LegEnd, _ time: ServiceTime) {
        self.init(
            kind: .walk([]), from: end, to: end, departure: RunTime(best: time), arrival: RunTime(best: time), distance: 0,
            path: [end.coordinate])
    }

    /// In a straight line to another platform: between two of them the data has no way.
    fileprivate mutating func extend(to end: LegEnd) {
        let more = to.coordinate.distance(to: end.coordinate)
        path.append(end.coordinate)
        distance += Int(more)
        // The pace of a search that does not say one.
        arrival.best.instant += (more / 1.3).rounded(.up)
        to = end
        guard case .walk(var steps) = kind, !steps.isEmpty else { return }
        steps[steps.count - 1].distance += Int(more)
        kind = .walk(steps)
    }

    fileprivate mutating func extend(from start: LegEnd) {
        let more = from.coordinate.distance(to: start.coordinate)
        path.insert(start.coordinate, at: 0)
        distance += Int(more)
        from = start
        guard case .walk(var steps) = kind, !steps.isEmpty else { return }
        for index in steps.indices.dropFirst() { steps[index].start += 1 }
        steps[0].distance += Int(more)
        kind = .walk(steps)
    }
}

extension Trip {
    /// The part of `path` between two calls.
    ///
    /// A line can pass twice at one place, or go back along the same road: so the points of all the calls are looked for
    /// together, each one not before that of the call before it, and all as near as possible to their stops.
    func path(from board: Int, to alight: Int) -> [Coordinate] {
        // For each call and each point: which point to take, up to that one.
        var choices: [[Int32]] = []
        var sums = [Double](repeating: 0, count: path.count)
        for call in calls {
            var best = (sum: Double.infinity, point: Int32(0))
            choices.append(
                path.indices.map { index in
                    let sum = sums[index] + call.stop.coordinate.distance(to: path[index])
                    if sum < best.sum { best = (sum, Int32(index)) }
                    sums[index] = best.sum
                    return best.point
                })
        }
        var points: [Int] = []
        for choice in choices.reversed() where !path.isEmpty {
            points.append(Int(choice[points.last ?? path.count - 1]))
        }
        points.reverse()
        guard !points.isEmpty, points[board] < points[alight] else { return calls[board...alight].map(\.stop.coordinate) }
        return Array(path[points[board]...points[alight]])
    }
}
