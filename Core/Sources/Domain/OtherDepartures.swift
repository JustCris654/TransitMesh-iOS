import Foundation

extension Journey {
    /// The same journey with another departure in place of the ride at `index` of `legs`, ready for `updated(with:)`.
    ///
    /// `trip` is the run of `alternative`, and tells its present times. When they do not fit any more, or when the
    /// alternative is one that does not keep the connections, the result has an `obstacle`: see
    /// `search(fromRideAt:toCatch:of:at:)`. `nil` when `trip` is another run, or has other stops where the alternative starts
    /// and ends: a new timetable has moved its positions. And for one that is only to be searched: see `canTake(_:forRideAt:)`.
    ///
    /// `walk` finds the way on foot between two places. The journey has only the ways to the stops of its own ride, and
    /// nobody may guess the one to another stop: a pier can be on the other side of a canal. `request` is the search that
    /// the journey comes from.
    public func taking(
        _ alternative: Ride.Alternative, forRideAt index: Int, trip: Trip, of request: JourneyRequest, at now: Date,
        walk: (_ start: LegEnd, _ end: LegEnd) async throws -> Leg
    ) async rethrows -> Journey? {
        guard let old = legs[index].ride else { return nil }
        // A refresh can have come since the traveller chose it: the run is the same, its times are not.
        let alternative = old.alternatives.first { $0.run == alternative.run } ?? alternative
        guard trip.run == alternative.run, 0 <= alternative.board, alternative.board < alternative.alight,
            alternative.alight < trip.calls.count, alternative.from.kind == .stop(trip.calls[alternative.board].stop.id),
            alternative.to.kind == .stop(trip.calls[alternative.alight].stop.id), hasWay(to: alternative, forRideAt: index)
        else { return nil }
        let start = legs[..<index].lastIndex { $0.ride != nil }.map { $0 + 1 } ?? 0
        let end = legs[(index + 1)...].firstIndex { $0.ride != nil } ?? legs.count

        var leg = Leg(alternative, of: trip)
        guard var ride = leg.ride else { return nil }
        ride.alternatives = old.alternatives.filter { $0.run != alternative.run }
        if problem(ofRideAt: index) == nil {
            // So that the traveller can go back to it.
            ride.alternatives.append(
                Ride.Alternative(
                    run: old.run, line: old.line, headsign: old.headsign, trainNumber: old.trainNumber, from: legs[index].from,
                    to: legs[index].to, departure: legs[index].departure, arrival: legs[index].arrival, state: old.state,
                    knownAt: old.departureKnownAt, board: old.board, alight: old.alight, walkBefore: durationOfWay(to: index),
                    walkAfter: duration(of: index + 1..<end),
                    keepsConnections: end == legs.count || problem(ofRideAt: end) == nil))
            ride.alternatives.sort { $0.departure.best < $1.departure.best }
        }
        leg.kind = .ride(ride)

        var journey = self
        if end < legs.count, alternative.to.kind != legs[index].to.kind, case .ride(var next) = legs[end].kind {
            // The ways to its other departures were from the stop of the ride that goes away.
            next.alternatives = []
            journey.legs[end].kind = .ride(next)
        }
        let before = try await way(start..<index, to: alternative, of: request, at: now, walk)
        let after = try await way(index + 1..<end, after: alternative, walk)
        journey.legs.replaceSubrange(start..<end, with: before + [leg] + after)
        // Who takes another first ride after the time to leave may still be at home, or at the stop already. The way from
        // that stop to another one is only for who is there.
        let latest = journey.latestDeparture
        let isAtStop = latest < now || before.contains { $0.notBefore != nil }
        let staysLeft = hasLeft(at: now) && (index != rides.first || isAtStop)
        journey.fitWalks(leaving: staysLeft ? departure.instant : max(now, latest))
        if start > 0, alternative.from.kind != legs[index].from.kind, case .ride(var last) = legs[start - 1].kind {
            // The ways after its other departures went to the stop of the ride that goes away. Those that end where nobody
            // knows the way to the new one go, until the backend tells them again.
            last.alternatives.removeAll { $0.to.kind != legs[start - 1].to.kind }
            for other in last.alternatives.indices {
                last.alternatives[other].walkAfter = journey.durationOfWay(to: start + before.count)
            }
            journey.legs[start - 1].kind = .ride(last)
        }
        return journey
    }

    /// After an answer without other departures for a ride: those that it would have do not run any more, or are too early.
    ///
    /// The backend looks only until two hours after the last ride that it looks for, and the plan can know a later one. For the
    /// ride that the traveller is on, and after one that cannot be taken or of which it knows nothing, it does not look at all.
    mutating func forgetAlternatives(missingIn news: JourneyNews) {
        var asked: [(ride: Int, news: RideNews)] = []
        var isReached = true
        for index in rides {
            guard let id = legs[index].ride?.id, let answer = news.rides[id] else { continue }
            guard case .ride(let update) = answer else {
                isReached = false
                continue
            }
            if isReached, id != news.rideUnderWay { asked.append((index, update)) }
            isReached = update.state != .canceled && ![update.stops.first, update.stops.last].contains { $0?.state == .canceled }
        }
        guard let end = asked.compactMap({ $0.news.stops.last?.arrival.instant }).max() else { return }
        for (index, update) in asked where update.alternatives.isEmpty {
            guard case .ride(var ride) = legs[index].kind else { continue }
            ride.alternatives.removeAll { $0.departure.best.instant <= end + 7200 }
            legs[index].kind = .ride(ride)
        }
    }

    /// Whether to offer `alternative` for `taking`, or only for a search: when it breaks the connections, and when nobody can
    /// tell the way to it.
    public func canTake(_ alternative: Ride.Alternative, forRideAt index: Int) -> Bool {
        keepsConnections(alternative, forRideAt: index) && hasWay(to: alternative, forRideAt: index)
    }

    /// The backend gives ways on foot, and says only how long those on the bicycle that the traveller takes along are. Between
    /// the platforms of a station that is enough: the way is the one that the journey has.
    private func hasWay(to alternative: Ride.Alternative, forRideAt index: Int) -> Bool {
        let leg = legs[index]
        func isNear(_ stop: LegEnd, _ old: LegEnd) -> Bool {
            stop.kind == old.kind || (stop.name == old.name && leg.mode == .rail && alternative.line.mode == .rail)
        }
        return (isNear(alternative.from, leg.from) || !isByBicycle(index - 1))
            && (isNear(alternative.to, leg.to) || !isByBicycle(index + 1))
    }

    /// With the vehicle that the traveller takes along.
    private func isByBicycle(_ way: Int) -> Bool {
        guard use == .onBoard, legs.indices.contains(way), case .own = legs[way].kind else { return false }
        return true
    }

    /// The search that takes the place of the rest of the journey, from the stop where the ride at `index` starts. For
    /// an `obstacle`, and for an `alternative` that does not keep the connections: it finds that one, or what is better.
    ///
    /// Who has not left yet starts where the journey does, because the way to the first stop has to change too. Who has is
    /// at one stop, also of a place that they chose as the origin: to its other stops they have to walk, so it is a point. With
    /// the bicycle on board it is where the ride before ends, until they are there: another station can be nearer.
    /// Their own vehicle is only a part of it when they have it on board, or are on their way to it.
    public func search(
        fromRideAt index: Int, toCatch alternative: Ride.Alternative?, of request: JourneyRequest, at now: Date
    ) -> JourneyRequest {
        var search = request
        // Some minutes more: a prediction can still move.
        let catching = alternative.map { $0.departure.best.instant - ($0.walkBefore ?? durationOfWay(to: index)) - 300 }
        if index != rides.first || hasLeft(at: now) {
            var (start, ready) = (legs[index].from, readyAt(index).instant)
            if let last = rides.last(where: { $0 < index }), now < legs[last].arrival.best.instant, isByBicycle(index - 1) {
                (start, ready) = (legs[last].to, legs[last].arrival.best.instant)
            }
            (search.origin, search.originPlace) = (start.coordinate, nil)
            search.options.own = vehicleOnTheWay(of: request)
            search.time = .departure(max(now, ready, catching ?? ready))
        } else if let catching {
            search.time = .departure(max(now, catching))
        } else if case .departure(let earliest) = request.time, earliest < now {
            search.time = .now
        }
        return search
    }

    private func duration(of legs: Range<Int>) -> TimeInterval { self.legs[legs].map(\.duration).reduce(0, +) }

    /// The legs before a ride, for another departure. Who has set out goes on from the stop of the ride, where they
    /// wait or will be soon: a way from the start would be of no use to them.
    private func way(
        _ range: Range<Int>, to alternative: Ride.Alternative, of request: JourneyRequest, at now: Date,
        _ walk: (LegEnd, LegEnd) async throws -> Leg
    ) async rethrows -> [Leg] {
        var way = Array(legs[range])
        let stop = alternative.from
        var start = legs[range.upperBound].from
        if stop.kind == start.kind { return way }
        let hasSetOut = now >= (range.lowerBound > 0 ? legs[range.lowerBound - 1].arrival.best : departure).instant
        // The stop is the origin itself, or one of the place that the traveller chose, as the present one is.
        if range.lowerBound == 0, !hasSetOut,
            stop.coordinate == request.origin || (startsAtStop && request.originPlace != nil)
        {
            return [Leg(noWalkFrom: legs[0].from, to: stop)]
        }
        if use == .onBoard, case .own = way.last?.kind {
            // To another platform: see `hasWay`.
            let old = durationOfWay(to: range.upperBound)
            way[way.count - 1].arrival.best.instant += (alternative.walkBefore ?? old) - old
            return way
        }
        // A walk that nobody has to finish: it has not begun, comes from `stop`, or is itself one to another stop, chosen a
        // moment ago.
        if let last = way.last, last.mode == .walk, now < last.arrival.best.instant,
            !hasSetOut || last.from.kind == stop.kind || last.notBefore != nil
        {
            way.removeLast()
            start = last.from
            if stop.kind == start.kind { return way }
        }
        var walk = try await walk(start, stop)
        if hasSetOut { walk.notBefore = now }
        return way + [walk]
    }

    /// The legs after a ride, for another departure.
    private func way(
        _ range: Range<Int>, after alternative: Ride.Alternative, _ walk: (LegEnd, LegEnd) async throws -> Leg
    ) async rethrows -> [Leg] {
        var way = Array(legs[range])
        let stop = alternative.to
        if stop.kind == legs[range.lowerBound - 1].to.kind { return way }
        // It ends at another stop of the place where the traveller goes.
        if range.upperBound == legs.count, alternative.walkAfter == 0, let last = way.last {
            return [Leg(noWalkFrom: stop, to: last.to)]
        }
        if range.upperBound < legs.count, legs[range.upperBound].from.kind == stop.kind { return [] }
        if use == .onBoard, case .own = way.first?.kind {
            way[0].arrival.best.instant += alternative.walkAfter - duration(of: range)
            return way
        }
        let end = way.first?.mode == .walk ? way.removeFirst().to : legs[range.lowerBound - 1].to
        return [try await walk(stop, end)] + way
    }
}

extension Leg {
    /// At an end of the journey, for a stop that is that end itself, as the backend tells it. `fitWalks` gives it its time.
    fileprivate init(noWalkFrom start: LegEnd, to end: LegEnd) {
        var (start, end) = (start, end)
        if start.kind == .requested { start.coordinate = end.coordinate } else { end.coordinate = start.coordinate }
        let time = RunTime(best: ServiceTime(instant: .distantPast, offset: 0))
        self.init(kind: .walk([]), from: start, to: end, departure: time, arrival: time, distance: 0, path: [])
    }

    /// The ride of `alternative`, without other departures. With the times of its trip.
    fileprivate init(_ alternative: Ride.Alternative, of trip: Trip) {
        let calls = trip.calls[alternative.board...alternative.alight]
        let (first, last) = (trip.calls[alternative.board], trip.calls[alternative.alight])
        // Also when only a stop between the two has a prediction, as for the backend.
        let isLive = calls.contains { $0.state.isLive }
        var ride = Ride(
            run: trip.run, line: alternative.line, headsign: alternative.headsign, trainNumber: alternative.trainNumber,
            state: trip.state == .canceled ? .canceled : isLive ? .live : .timetable, knownAt: trip.receivedAt,
            board: alternative.board, alight: alternative.alight,
            passes: calls.dropFirst().dropLast().map {
                Ride.Pass(
                    stop: $0.stop, arrival: $0.arrival.best, departure: $0.departure.best, isSkipped: $0.state == .canceled)
            },
            alerts: trip.alerts, isTightChange: false, alternatives: [])
        if isLive, !first.state.isLive { ride.departureKnownAt = .distantPast }
        if isLive, !last.state.isLive { ride.arrivalKnownAt = .distantPast }
        ride.takesBicycles = trip.takesBicycles
        ride.skipsStart = first.state == .canceled
        ride.skipsEnd = last.state == .canceled
        let path = trip.path(from: alternative.board, to: alternative.alight)
        self.init(
            kind: .ride(ride), from: alternative.from, to: alternative.to,
            departure: first.departure, arrival: last.arrival,
            distance: Int(zip(path, path.dropFirst()).map { $0.distance(to: $1) }.reduce(0, +)), path: path)
    }
}

extension Trip {
    /// The part of `path` between two calls.
    func path(from board: Int, to alight: Int) -> [Coordinate] {
        let points = path.points(of: calls.map(\.stop.coordinate))
        guard !points.isEmpty, points[board] < points[alight] else { return calls[board...alight].map(\.stop.coordinate) }
        return Array(path[points[board]...points[alight]])
    }
}

extension [Coordinate] {
    /// The points of a line where its stops are.
    ///
    /// A line can pass twice at one place, or go back along the same road: so the points of all the stops are looked for
    /// together, each one not before that of the stop before it, and all as near as possible to their stops.
    func points(of stops: [Coordinate]) -> [Int] {
        // For each stop and each point: which point to take, up to that one.
        var choices: [[Int32]] = []
        var sums = [Double](repeating: 0, count: count)
        for stop in stops {
            var best = (sum: Double.infinity, point: Int32(0))
            choices.append(
                indices.map { index in
                    let sum = sums[index] + stop.distance(to: self[index])
                    if sum < best.sum { best = (sum, Int32(index)) }
                    sums[index] = best.sum
                    return best.point
                })
        }
        var points: [Int] = []
        for choice in choices.reversed() where !isEmpty { points.append(Int(choice[points.last ?? count - 1])) }
        return points.reversed()
    }
}
