import Backend
import Domain
import Foundation

/// What is known of the departures of a place: the last answer, and what older ones knew better.
///
/// Feeds lose the real-time data of a run for a while: without its last prediction the time of a late run would jump back
/// to the timetable, or its row would disappear, while the traveller waits for it. And the silence of a feed says nothing
/// about its runs: those that it gave before stay.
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

    /// `board`: the answer to `query` for `stops`.
    @concurrent
    static func after(
        _ last: KnownDepartures?, _ board: DepartureBoard, from stops: [StopID], query: PlaceModel.Query, backend: BackendClient
    ) async throws -> KnownDepartures {
        var board = board
        do {
            board.departures += try await lookUp(last?.runs ?? [], missingIn: board, from: stops, backend: backend)
        } catch is BackendError {
            // The answer that is here counts all the same, and the next one asks again.
        }
        return KnownDepartures(last, board, from: Set(stops), query: query)
    }

    /// The live runs that should still come, when an answer does not have them any more. Nearly all have left before their
    /// time, and the backend keeps the last prediction of a stop that was passed: it is among the departures of the past.
    /// The others come back with the timetable, or not at all.
    private static func lookUp(
        _ runs: [Run], missingIn board: DepartureBoard, from stops: [StopID], backend: BackendClient
    ) async throws -> [Departure] {
        let now = board.receivedAt
        let answered = Set(board.departures.map(\.id))
        let missing = runs.filter { run in
            run.departure.state.isLive && run.departure.time.best.instant > now && !answered.contains(run.departure.id)
                && stops.contains(run.departure.stop) && !board.silentFeeds.contains(run.departure.stop.feed)
        }
        // A late run that was canceled comes with the time of the timetable.
        guard let first = missing.map({ min($0.seenAt, $0.departure.time.scheduled?.instant ?? .distantFuture) }).min()
        else { return [] }
        // Some minutes before, because a feed can be late too, and at most a day, as the backend wants.
        let start = max(first - 600, now - 86_000)
        let past = try await backend.departures(
            from: Array(Set(missing.map(\.departure.stop))), start: start, window: .seconds(now.timeIntervalSince(start) + 60),
            perLine: nil)
        let ids = Set(missing.map(\.departure.id))
        return past.departures.filter { ids.contains($0.id) }
    }

    private init(_ last: KnownDepartures?, _ board: DepartureBoard, from stops: Set<StopID>, query: PlaceModel.Query) {
        let now = board.receivedAt
        let silent = Set(board.silentFeeds)
        func keeps(_ run: Run) -> Bool {
            run.departure.state.isLive && Refresh.keeps(run.departure.time, seenAt: run.seenAt, now: now)
        }
        /// No answer lists a canceled run after the time of the timetable.
        func isUnlisted(_ run: Run) -> Bool {
            let time = run.departure.time
            return run.departure.state == .canceled && (time.scheduled ?? time.best).instant <= now
        }

        // The place can have lost a platform since: nothing leaves there.
        let asked = (last?.runs ?? []).filter { stops.contains($0.departure.stop) }
        var older = Dictionary(asked.map { ($0.departure.id, $0) }) { first, _ in first }
        let answered = board.departures.map { departure in
            let known = older.removeValue(forKey: departure.id)
            if departure.state == .timetable, let known, keeps(known) { return known }
            var departure = departure
            if departure.state == .canceled, let known, known.departure.time.best > departure.time.best {
                // It was late, and who waits for it looks where it was.
                departure.time = known.departure.time
            }
            return Run(departure: departure, seenAt: now)
        }
        let missing = older.values.filter { run in
            !run.hasLeft(by: now) && (silent.contains(run.departure.stop.feed) || keeps(run) || isUnlisted(run))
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
