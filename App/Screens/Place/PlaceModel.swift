import Backend
import Domain
import Foundation
import Observation

@Observable
final class PlaceModel {
    /// What is asked to the backend. A new value asks at once.
    nonisolated struct Query: Hashable {
        var window = Duration.seconds(2 * 3600)
        /// By line three runs are enough, by time all of them are needed.
        var perLine: Int?
        var attempt = 0
    }

    private(set) var place: Place?
    private(set) var content: PlaceContent?
    private(set) var failure: BackendError?
    /// For the minutes left. Only the rows read it: it changes more often than the rest of the page.
    private(set) var now = Date.now
    private(set) var query = Query()
    private(set) var order = DepartureOrder.line
    private(set) var chosen: Set<LineKey> = []
    var scroll = ScrollMemory<PlaceContent.Row.ID>()

    private let stop: Stop
    private let backend: BackendClient
    private let feedNames: FeedNames
    @ObservationIgnored private var known: KnownDepartures?
    /// Counts the contents that were asked: only the last one is shown.
    @ObservationIgnored private var lastContent = 0

    init(place: Place, backend: BackendClient, feedNames: FeedNames) {
        stop = place.stops[0]
        self.backend = backend
        self.feedNames = feedNames
        found(place)
    }

    /// The place that holds the stop is asked first.
    init(stop: Stop, backend: BackendClient, feedNames: FeedNames) {
        self.stop = stop
        self.backend = backend
        self.feedNames = feedNames
    }

    var name: String { place?.name ?? stop.name }

    // MARK: Choices

    /// Remembered apart for large stations and for the other stops.
    func choose(_ order: DepartureOrder) {
        UserDefaults.standard.set(order.rawValue, forKey: orderKey)
        setOrder(order)
        Task { await show() }
    }

    func toggle(_ line: LineKey) {
        chosen.formSymmetricDifference([line])
        Task { await show() }
    }

    func showAllLines() {
        chosen = []
        Task { await show() }
    }

    /// Whether later departures were asked and are not here yet.
    var isMoreComing: Bool { content.map { $0.window != query.window } ?? false }

    /// `false` when the departures already reach the longest window of the backend.
    var canShowMore: Bool { isMoreComing || nextWindow != nil }

    func showMore() {
        if !isMoreComing, let nextWindow { query.window = nextWindow } else { retry() }
    }

    private var nextWindow: Duration? {
        [.seconds(6 * 3600), .seconds(24 * 3600)].first { $0 > query.window }
    }

    func retry() {
        query.attempt += 1
    }

    // MARK: Refresh

    func refresh() async -> Duration? {
        let query = query
        do {
            let place = try await findPlace()
            let board = try await backend.departures(
                from: place.stops.map(\.id), start: nil, window: query.window, perLine: query.perLine)
            let known = await KnownDepartures.after(self.known, board, query: query)
            try Task.checkCancellation()
            self.known = known
            await show()
            failure = nil
            if !known.silentFeeds.isEmpty || !known.expiredFeeds.isEmpty { await feedNames.load() }
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
        }
        return Refresh.pause(after: failure)
    }

    /// Minutes go by also without an answer.
    func tick() async -> Duration {
        await show()
        return .seconds(5)
    }

    /// A large station has thousands of departures: they are sorted and compared away from the main thread.
    private func show() async {
        guard let known else { return }
        lastContent += 1
        let number = lastContent
        let now = Date.now
        let new = await PlaceContent.made(of: known, order: order, chosen: chosen, now: now, unless: content)
        guard number == lastContent else { return }
        self.now = now
        if let new { content = new }
    }

    private func findPlace() async throws -> Place {
        if let place { return place }
        let place =
            try await backend.places(holding: [stop.id]).first.flatMap(\.self)
            ?? Place(name: stop.name, coordinate: stop.coordinate, modes: [], stops: [stop], lineCount: 0)
        try Task.checkCancellation()
        found(place)
        return place
    }

    private func found(_ place: Place) {
        self.place = place
        setOrder(UserDefaults.standard.string(forKey: orderKey).flatMap(DepartureOrder.init) ?? (isLarge ? .time : .line))
    }

    private func setOrder(_ order: DepartureOrder) {
        self.order = order
        query.perLine = order == .line ? 3 : nil
    }

    /// More than about 12 pairs of line and direction: known before the first answer, so that one request is enough.
    private var isLarge: Bool { (place?.lineCount ?? 0) > 6 }
    private var orderKey: String { isLarge ? "departures.order.large" : "departures.order.small" }

    // MARK: Gaps

    /// Why some departures can be missing, in words. A name that is not known yet does not make them wait.
    func text(_ gap: PlaceContent.Gap) -> String {
        switch gap {
        case .silent(let feeds, _):
            feedNames.list(feeds).map { String(localized: "Gli orari di \($0) non rispondono") }
                ?? String(localized: "Alcuni orari non rispondono")
        case .expired(let feeds):
            feedNames.list(feeds).map { String(localized: "Mancano gli orari di oggi di \($0)") }
                ?? String(localized: "Mancano alcuni orari di oggi")
        }
    }
}
