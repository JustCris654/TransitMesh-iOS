import Domain
import Foundation

nonisolated enum DepartureOrder: String, CaseIterable {
    case line, time
}

/// A line as a traveller knows it: what looks the same is the same. A railway has many routes with one name,
/// and two operators can list the same trains.
nonisolated struct LineKey: Hashable {
    var mode: Mode
    var label: String
    var color: LineColor?

    init(_ line: Line) {
        mode = line.mode
        label = line.label
        color = line.color
    }
}

/// What the stop page shows of a board at a given moment.
nonisolated struct PlaceContent: Hashable {
    struct Row: Hashable, Identifiable {
        enum ID: Hashable {
            case direction(LineKey, String)
            case run(Departure.ID)
        }

        var id: ID
        var departure: DepartureSummary
    }

    /// Of all the departures, also when only some lines are chosen.
    var lines: [Line]
    var rows: [Row]

    /// `chosen` empty: all the lines.
    init(_ board: DepartureBoard, order: DepartureOrder, chosen: Set<LineKey>, now: Date) {
        let isOld = now.timeIntervalSince(board.receivedAt) > Refresh.liveLimit
        let coming = Self.withoutRepetitions(board.departures)
            .map { departure in
                var shown = departure
                (shown.time, shown.state) = departure.state.shown(departure.time, isOld: isOld)
                return shown
            }
            .filter { $0.time.best.instant > now.addingTimeInterval(-60) }
            .sorted { $0.time.best < $1.time.best }

        lines = Dictionary(coming.map { (LineKey($0.line), $0.line) }) { first, _ in first }.values.sorted(by: Self.isBefore)
        let visible = chosen.isEmpty ? coming : coming.filter { chosen.contains(LineKey($0.line)) }
        rows =
            switch order {
            case .time: visible.map { Row(id: .run($0.id), departure: DepartureSummary($0, now: now)) }
            case .line: Self.byDirection(visible, now: now)
            }
    }

    /// A run that passes at two stops of the place counts once, at the first one. A circular line that comes
    /// back to the same stop counts each time.
    private static func withoutRepetitions(_ departures: [Departure]) -> [Departure] {
        var stops: [RunID: StopID] = [:]
        return departures.filter { departure in
            let first = stops[departure.run, default: departure.stop]
            stops[departure.run] = first
            return first == departure.stop
        }
    }

    /// In the order of the lines and not of the times: a row stays where it is when the board changes.
    private static func byDirection(_ departures: [Departure], now: Date) -> [Row] {
        Dictionary(grouping: departures) { Row.ID.direction(LineKey($0.line), $0.direction) }
            .map { (id: $0.key, runs: $0.value) }
            .sorted { left, right in
                let (one, other) = (left.runs[0], right.runs[0])
                if LineKey(one.line) != LineKey(other.line) { return isBefore(one.line, other.line) }
                return one.direction.localizedStandardCompare(other.direction) == .orderedAscending
            }
            .map { Row(id: $0.id, departure: DepartureSummary(next: $0.runs, now: now)) }
    }

    private static func isBefore(_ one: Line, _ other: Line) -> Bool {
        func rank(_ line: Line) -> Int { Mode.transit.firstIndex(of: line.mode) ?? Mode.transit.count }
        if rank(one) != rank(other) { return rank(one) < rank(other) }
        let byName = one.label.localizedStandardCompare(other.label)
        return byName == .orderedSame ? one.id.feed < other.id.feed : byName == .orderedAscending
    }
}

nonisolated extension Departure {
    var direction: String {
        headsign ?? line.longName ?? line.label
    }
}

nonisolated extension DepartureSummary {
    /// One run.
    init(_ departure: Departure, now: Date) {
        self.init(next: [departure], now: now)
    }

    /// The next runs of one line in one direction, in order of time, at least one. The first that takes place is
    /// the large one; the canceled ones before it are named, because someone may be waiting for them.
    init(next runs: [Departure], now: Date) {
        let main = runs.firstIndex { $0.state != .canceled } ?? 0
        let run = runs[main]
        let time = DepartureTime(run.time, state: run.state, now: now)
        let canceled = runs[..<main].map(\.time.best)
        let later = runs[(main + 1)...].filter { $0.state != .canceled }.prefix(2).map(\.time.best)

        let name = [run.line.spokenName, runs.count == 1 ? run.trainNumber : nil].compactMap(\.self).joined(separator: " ")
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
