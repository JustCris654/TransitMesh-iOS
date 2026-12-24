import Backend
import Domain
import Foundation
import Observation

@Observable
final class PlaceModel {
    /// What is asked to the backend. A new value asks at once.
    nonisolated struct Query: Hashable, Codable {
        var window = Duration.seconds(2 * 3600)
        /// By line three runs are enough, by time all of them are needed.
        var perLine: Int?
        var attempt = 0
    }

    private(set) var place: Place?
    private(set) var content: PlaceContent?
    private(set) var failure: BackendError?
    /// The timetables do not have the stop any more. "No departures" would sound as if there were some later.
    private(set) var isGone = false
    /// For the minutes left. Only the rows read it: it changes more often than the rest of the page.
    private(set) var now = Date.now
    private(set) var query = Query()
    private(set) var order = DepartureOrder.line
    private(set) var chosen: Set<LineKey> = []
    var scroll = ScrollMemory<PlaceContent.Row.ID>()

    private let stop: Stop
    private let backend: BackendClient
    let feedNames: FeedNames
    /// Whether the backend has a place with the stop. Without one its feed can also be missing now, and `place` is what the
    /// phone knew. `nil`: not asked yet.
    @ObservationIgnored private var hasPlace: Bool?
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
        AppServices.settings.set(order.rawValue, forKey: orderKey)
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
            var place = if let place, hasPlace != false { place } else { try await findPlace() }
            var board = try await departures(from: place, query)
            // The phone keeps its places for a week: a new timetable can have taken this one away.
            if board.isEmpty, hasPlace == nil, case let found = try await findPlace(), found != place {
                place = found
                board = try await departures(from: place, query)
            }
            let known = try await KnownDepartures.after(
                self.known, board, from: place.stops.map(\.id), query: query, backend: backend)
            try Task.checkCancellation()
            self.known = known
            isGone = hasPlace == false && board.isEmpty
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

    private func departures(from place: Place, _ query: Query) async throws -> DepartureBoard {
        try await backend.departures(from: place.stops.map(\.id), start: nil, window: query.window, perLine: query.perLine)
    }

    /// As for a favourite: with a new timetable the stop can have another id.
    private func findPlace() async throws -> Place {
        let last = place ?? Place(name: stop.name, coordinate: stop.coordinate, modes: [], stops: [stop], lineCount: 0)
        let found = try await backend.places(of: [SavedStop(last)]).places.first.flatMap(\.self)
        try Task.checkCancellation()
        hasPlace = found != nil
        let place = found ?? last
        if place != self.place { self.found(place) }
        return place
    }

    private func found(_ place: Place) {
        self.place = place
        setOrder(AppServices.settings.string(forKey: orderKey).flatMap(DepartureOrder.init) ?? (isLarge ? .time : .line))
    }

    private func setOrder(_ order: DepartureOrder) {
        self.order = order
        query.perLine = order == .line ? 3 : nil
    }

    /// More than about 12 pairs of line and direction: known before the first answer, so that one request is enough.
    private var isLarge: Bool { (place?.lineCount ?? 0) > 6 }
    private var orderKey: String { isLarge ? "departures.order.large" : "departures.order.small" }
}

nonisolated extension DepartureBoard {
    /// Nothing leaves, and no feed is missing that could say something else.
    fileprivate var isEmpty: Bool { departures.isEmpty && silentFeeds.isEmpty && expiredFeeds.isEmpty }
}
