import Domain
import Foundation

/// What is known of the departures of a place: the last answer, and what older ones knew better.
///
/// Operators take a run out of their real-time data around its departure: without its last prediction the time of a
/// late run would jump back to the timetable, or its row would disappear, while the traveller is getting on. And the
/// silence of a feed says nothing about its runs: those that it gave before stay.
nonisolated struct KnownDepartures: Codable {
    struct Run: Hashable, Codable {
        var departure: Departure
        /// When the answer that said this arrived.
        var seenAt: Date

        /// A minute after its time: some people run.
        func hasLeft(by now: Date) -> Bool {
            departure.time.best.instant <= now.addingTimeInterval(-60)
        }
    }

    /// In order of time, and always in the same order when the times are equal: a row must not move without a reason.
    private(set) var runs: [Run]
    /// Of the last answer, but for the departures.
    private(set) var alerts: [Alert]
    private(set) var silentFeeds: Set<String>
    private(set) var expiredFeeds: Set<String>
    private(set) var receivedAt: Date
    /// What was asked.
    private(set) var query: PlaceModel.Query

    @concurrent
    static func after(_ last: KnownDepartures?, _ board: DepartureBoard, query: PlaceModel.Query) async -> KnownDepartures {
        KnownDepartures(last, board, query: query)
    }

    private init(_ last: KnownDepartures?, _ board: DepartureBoard, query: PlaceModel.Query) {
        let now = board.receivedAt
        let silent = Set(board.silentFeeds)
        func keeps(_ run: Run) -> Bool {
            run.departure.state.isLive && Refresh.keeps(run.departure.time, seenAt: run.seenAt, now: now)
        }

        var older = Dictionary((last?.runs ?? []).map { ($0.departure.id, $0) }) { first, _ in first }
        let answered = board.departures.map { departure in
            let known = older.removeValue(forKey: departure.id)
            if departure.state == .timetable, let known, keeps(known) { return known }
            return Run(departure: departure, seenAt: now)
        }
        let missing = older.values.filter { run in
            !run.hasLeft(by: now) && (silent.contains(run.departure.stop.feed) || keeps(run))
        }
        runs = (answered + missing).sorted { $0.departure.order < $1.departure.order }

        let alerts = Set(board.alerts.map(\.id))
        self.alerts = board.alerts + (last?.alerts ?? []).filter { silent.contains($0.id.feed) && !alerts.contains($0.id) }
        silentFeeds = silent
        expiredFeeds = Set(board.expiredFeeds)
        receivedAt = now
        self.query = query
    }

    /// Whether the last answer is so new that a stop without runs has none. An old one can have lost them all since.
    func isRecent(at now: Date) -> Bool {
        now.timeIntervalSince(receivedAt) < Refresh.liveLimit
    }
}

nonisolated extension Departure {
    fileprivate var order: (Date, String, String, String, String) {
        (time.best.instant, line.label, run.feed, run.trip, stop.stop)
    }
}
