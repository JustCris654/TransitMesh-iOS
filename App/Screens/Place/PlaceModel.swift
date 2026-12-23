import Backend
import Domain
import Foundation
import Observation
import SwiftUI

@Observable
final class PlaceModel {
    /// What is asked to the backend. A new value asks at once.
    struct Query: Hashable {
        var window = Duration.seconds(2 * 3600)
        /// By line three runs are enough, by time all of them are needed.
        var perLine: Int?
        var attempt = 0
    }

    private(set) var place: Place?
    private(set) var content: PlaceContent?
    private(set) var alerts: [Domain.Alert] = []
    /// Why some departures can be missing, in words.
    private(set) var gaps: [String] = []
    private(set) var receivedAt: Date?
    private(set) var failure: BackendError?
    private(set) var now = Date.now
    private(set) var query = Query()
    /// The window of what is on the screen: smaller than the one of `query` while more is coming.
    private(set) var shownWindow: Duration?
    private(set) var order = DepartureOrder.line
    private(set) var chosen: Set<LineKey> = []
    var scroll = ScrollMemory<PlaceContent.Row.ID>()

    private let stop: Stop
    private let backend: BackendClient
    private var board: DepartureBoard?
    @ObservationIgnored private var memory = LiveMemory()
    private var feedNames: [String: String] = [:]

    init(place: Place, backend: BackendClient) {
        stop = place.stops[0]
        self.backend = backend
        found(place)
    }

    /// The place that holds the stop is asked first.
    init(stop: Stop, backend: BackendClient) {
        self.stop = stop
        self.backend = backend
    }

    var name: String { place?.name ?? stop.name }

    // MARK: Choices

    /// Remembered apart for large stations and for the other stops.
    func choose(_ order: DepartureOrder) {
        UserDefaults.standard.set(order.rawValue, forKey: orderKey)
        setOrder(order)
        show()
    }

    func toggle(_ line: LineKey) {
        chosen.formSymmetricDifference([line])
        show()
    }

    func showAllLines() {
        chosen = []
        show()
    }

    /// `nil` when the board already reaches the longest window of the backend.
    var nextWindow: Duration? {
        [.seconds(6 * 3600), .seconds(24 * 3600)].first { $0 > query.window }
    }

    func showMore() {
        if let nextWindow { query.window = nextWindow }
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
            try Task.checkCancellation()
            self.board = memory.complete(board)
            (receivedAt, shownWindow, failure) = (board.receivedAt, query.window, nil)
            alerts = board.alerts
            show()
            await describeGaps(of: board)
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
            show()
        }
        return Refresh.pause(after: failure)
    }

    /// Minutes go by also without an answer.
    func tick() -> Duration {
        show()
        return .seconds(5)
    }

    private func show() {
        now = .now
        guard let board else { return }
        var new = PlaceContent(board, order: order, chosen: chosen, now: now)
        let gone = chosen.subtracting(new.lines.map(LineKey.init))
        if !gone.isEmpty {
            chosen.subtract(gone)
            new = PlaceContent(board, order: order, chosen: chosen, now: now)
        }
        if new != content { content = new }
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

    private func describeGaps(of board: DepartureBoard) async {
        let missing = Set(board.silentFeeds + board.expiredFeeds)
        if missing.contains(where: { feedNames[$0] == nil }), let coverage = try? await backend.coverage() {
            feedNames = Dictionary(coverage.feeds.map { ($0.id, $0.shortName) }) { first, _ in first }
        }
        guard !Task.isCancelled else { return }
        func names(_ feeds: [String]) -> String { feeds.map { feedNames[$0] ?? $0 }.formatted(.list(type: .and)) }
        gaps = []
        if !board.silentFeeds.isEmpty {
            gaps.append(String(localized: "Gli orari di \(names(board.silentFeeds)) non rispondono"))
        }
        if !board.expiredFeeds.isEmpty {
            gaps.append(String(localized: "Mancano gli orari di oggi di \(names(board.expiredFeeds))"))
        }
    }
}

nonisolated extension Coverage.Feed {
    /// "Trenitalia" for "Trenitalia (national rail)": what follows the name is a note for the developers.
    var shortName: String {
        String(name.prefix { $0 != "(" && $0 != "[" }).trimmingCharacters(in: .whitespaces)
    }
}
