import Domain
import Foundation

nonisolated enum DepartureOrder: String, CaseIterable {
    case line, time
}

/// A line as a traveller knows it: what looks the same is the same. A railway has many routes with one name,
/// and two operators can list the same trains.
nonisolated struct LineKey: Hashable, Comparable {
    var mode: Mode
    var name: String
    var color: LineColor?

    init(_ line: Line) {
        mode = line.mode
        name = line.name
        color = line.color
    }

    static func < (one: LineKey, other: LineKey) -> Bool {
        if one.mode != other.mode { return rank(one.mode) < rank(other.mode) }
        if one.name != other.name { return one.name.isBefore(other.name) }
        // Only to be always in the same order.
        func number(_ color: LineColor?) -> (UInt8, UInt8, UInt8) { color.map { ($0.red, $0.green, $0.blue) } ?? (0, 0, 0) }
        return number(one.color) < number(other.color)
    }

    private static func rank(_ mode: Mode) -> Int { Mode.transit.firstIndex(of: mode) ?? Mode.transit.count }
}

/// What the stop page shows of the departures at a given moment.
nonisolated struct PlaceContent: Hashable {
    struct Row: Hashable, Identifiable {
        enum ID: Hashable {
            case direction(LineKey, String)
            case run(Departure.ID)
        }

        var id: ID
        /// The next ones that take place. None when all are canceled.
        var next: [KnownDepartures.Run]
        /// Those before `next`: someone may be waiting for them.
        var canceled: [KnownDepartures.Run]

        /// `runs` in order of time.
        fileprivate init(id: ID, runs: [KnownDepartures.Run]) {
            self.id = id
            next = Array(runs.lazy.filter { $0.departure.state != .canceled }.prefix(3))
            canceled = Array(runs.prefix { $0.departure.state == .canceled }.prefix(3))
        }

        /// The one that the row opens.
        fileprivate var main: KnownDepartures.Run { next.first ?? canceled[0] }

        var line: Line { main.departure.line }

        /// Whether its operator has not answered for so long that its times are old, while others can be new. The rest is
        /// that of the content.
        func isOld(for gaps: [Gap], at receivedAt: Date?) -> Bool {
            guard let receivedAt, receivedAt.timeIntervalSince(main.seenAt) > Refresh.liveLimit else { return false }
            let feed = main.departure.stop.feed
            return gaps.contains { if case .silent(let feeds, since: _) = $0 { feeds.contains(feed) } else { false } }
        }
    }

    /// Why some departures can be missing.
    enum Gap: Hashable {
        /// `since`: how old the rows of these feeds are, when there are some.
        case silent([String], since: Date?)
        case expired([String])

        var isSilent: Bool { if case .silent = self { true } else { false } }
    }

    /// Of all the departures, also when only some lines are chosen.
    var lines: [Line]
    var rows: [Row]
    /// From this row on some runs are missing, because the answer has only the first ones of each line.
    var missingFrom: Int?
    var alerts: [Alert]
    var gaps: [Gap]
    var receivedAt: Date
    /// See `KnownDepartures`.
    var isRecent: Bool
    /// How far the departures reach.
    var window: Duration

    /// `chosen` empty: all the lines. `nil` when the content is the same as `old`.
    @concurrent
    static func made(
        of known: KnownDepartures, order: DepartureOrder, chosen: Set<LineKey>, now: Date, unless old: PlaceContent?
    ) async -> PlaceContent? {
        let new = PlaceContent(known, order: order, chosen: chosen, now: now)
        return new == old ? nil : new
    }

    private init(_ known: KnownDepartures, order: DepartureOrder, chosen: Set<LineKey>, now: Date) {
        let coming = Self.withoutRepetitions(known.runs.filter { !$0.hasLeft(by: now) })
        let byLine = Dictionary(coming.map { (LineKey($0.departure.line), $0.departure.line) }) { first, _ in first }
        lines = byLine.sorted { $0.key < $1.key }.map(\.value)

        let visible = chosen.isEmpty ? coming : coming.filter { chosen.contains(LineKey($0.departure.line)) }
        switch order {
        case .time:
            rows = visible.map { Row(id: .run($0.departure.id), runs: [$0]) }
            if let end = Self.end(of: known, chosen: chosen) {
                missingFrom = visible.firstIndex { $0.departure.time.best > end } ?? visible.count
            }
        case .line:
            rows = Self.byDirection(visible)
        }

        alerts = known.alerts
        gaps = Self.gaps(of: known, among: coming)
        receivedAt = known.receivedAt
        isRecent = known.isRecent(at: now)
        window = known.query.window
    }

    /// `feeds`: only about these, `nil` for all of them.
    static func gaps(
        of known: KnownDepartures, among coming: [KnownDepartures.Run], in feeds: Set<String>? = nil
    ) -> [Gap] {
        let silent = known.silentFeeds.intersection(feeds ?? known.silentFeeds)
        let expired = known.expiredFeeds.intersection(feeds ?? known.expiredFeeds)
        var gaps: [Gap] = []
        if !silent.isEmpty {
            let old = coming.filter { silent.contains($0.departure.stop.feed) }
            gaps.append(.silent(silent.sorted(), since: old.map(\.seenAt).min()))
        }
        if !expired.isEmpty { gaps.append(.expired(expired.sorted())) }
        return gaps
    }

    /// A run that passes at two stops of the place counts once, at the first one where it still stops. A circular line
    /// that comes back to the same stop counts each time.
    private static func withoutRepetitions(_ runs: [KnownDepartures.Run]) -> [KnownDepartures.Run] {
        var stops: [RunID: StopID] = [:]
        // The canceled calls only for a run that stops nowhere here.
        for isCanceled in [false, true] {
            for case let departure in runs.lazy.map(\.departure) where (departure.state == .canceled) == isCanceled {
                stops[departure.run] = stops[departure.run] ?? departure.stop
            }
        }
        return runs.filter { stops[$0.departure.run] == $0.departure.stop }
    }

    /// The moment until which no run is missing: the last run of the first line that ends at the limit of the answer.
    private static func end(of known: KnownDepartures, chosen: Set<LineKey>) -> ServiceTime? {
        struct Limited: Hashable {
            var stop: StopID
            var line: LineID
            var headsign: String?
        }
        guard let limit = known.query.perLine else { return nil }
        // Also those that have left: they counted when the answer was made.
        let taking = known.runs.map(\.departure)
            .filter { $0.state != .canceled && (chosen.isEmpty || chosen.contains(LineKey($0.line))) }
        return Dictionary(grouping: taking) { Limited(stop: $0.stop, line: $0.line.id, headsign: $0.headsign) }
            .values.filter { $0.count >= limit }.compactMap { $0.last?.time.best }.min()
    }

    /// The next runs of each line in each direction, from the stops of one place. `runs` in order of time.
    static func directions(of runs: [KnownDepartures.Run], now: Date) -> [Row] {
        byDirection(withoutRepetitions(runs.filter { !$0.hasLeft(by: now) }))
    }

    /// In the order of the lines and not of the times: a row stays where it is when the board changes.
    private static func byDirection(_ runs: [KnownDepartures.Run]) -> [Row] {
        struct Direction: Hashable {
            var line: LineKey
            var name: String
        }
        return Dictionary(grouping: runs) { Direction(line: LineKey($0.departure.line), name: $0.departure.direction) }
            .sorted { one, other in
                one.key.line == other.key.line ? one.key.name.isBefore(other.key.name) : one.key.line < other.key.line
            }
            .map { Row(id: .direction($0.key.line, $0.key.name), runs: $0.value) }
    }
}

nonisolated extension String {
    /// As people order names: "2" before "10". Two different texts are never equal.
    fileprivate func isBefore(_ other: String) -> Bool {
        let order = localizedStandardCompare(other)
        return order == .orderedSame ? self < other : order == .orderedAscending
    }
}

nonisolated extension Departure {
    var direction: String {
        headsign ?? line.longName ?? line.label
    }
}

nonisolated extension DepartureSummary {
    /// The next runs of one line in one direction, or one run.
    init(_ row: PlaceContent.Row, now: Date) {
        let main = row.main
        let run = main.departure
        let time = DepartureTime(run.time, state: run.state, seenAt: main.seenAt, now: now)
        let canceled = (row.next.isEmpty ? row.canceled.dropFirst() : row.canceled[...]).map(\.departure.time.best)
        let later = row.next.dropFirst().map(\.departure.time.best)

        let isOnlyRun = row.next.count + row.canceled.count == 1
        let name = [run.line.spokenName, isOnlyRun ? run.trainNumber : nil].compactMap(\.self).joined(separator: " ")
        var spoken = [String(localized: "\(name) per \(run.direction)"), time.spoken]
        if !canceled.isEmpty {
            let clocks = canceled.map(\.spokenClock).formatted(.list(type: .and))
            spoken.append(
                canceled.count == 1
                    ? String(localized: "cancellata la corsa \(clocks)") : String(localized: "cancellate le corse \(clocks)"))
        }
        if !later.isEmpty {
            spoken.append(String(localized: "poi \(later.map(\.spokenClock).formatted(.list(type: .and)))"))
        }
        self.init(
            line: run.line, trainNumber: run.trainNumber, direction: run.direction, time: time, canceled: canceled.map(\.clock),
            later: later.map(\.clock), spoken: spoken.joined(separator: ", "),
            trip: TripReference(
                run: run.run, line: run.line, headsign: run.headsign, trainNumber: run.trainNumber,
                boarding: .init(stop: run.stop, time: (run.time.scheduled ?? run.time.best).instant)))
    }
}
