import Domain
import Foundation

/// The places whose departures the home lists, in their order.
nonisolated struct HomePlaces: Hashable, Codable {
    enum Subject: Hashable, Codable {
        /// Near the traveller, wherever they are at the moment of each question.
        case around
        case area(Area)
        case favorites([SavedStop])
    }

    struct Item: Hashable, Codable {
        var place: Place
        /// `false`: it came into the list while the server did not answer, and nobody knows what leaves there.
        var isAnswered = true
        /// The timetables do not have the stop now.
        var isGone = false
    }

    var subject: Subject
    var items: [Item] = []
    var hasMore = false
    /// Nothing is near: these are the first ones further away.
    var isFar = false
    /// `false`: the server ran without the stops of some operators, and one of them could be nearer.
    var isWhole = true
    /// Where the list was made.
    var center: Coordinate?
}

/// What the home shows of the departures at a given moment.
nonisolated struct HomeContent: Hashable {
    /// A large station has tens of directions: the others are on its page.
    private static let rowsPerPlace = 6

    struct Group: Hashable, Identifiable {
        var item: HomePlaces.Item
        var rows: [PlaceContent.Row]
        /// More than the rows.
        var hasMore = false
        /// Why nobody knows whether something leaves, when there are no rows.
        var gap: PlaceContent.Gap?

        var id: StopID { item.place.id }
    }

    /// Of the list: the name of a place, or one of its rows.
    struct RowID: Hashable {
        var place: StopID
        var row: PlaceContent.Row.ID?
    }

    var groups: [Group]
    var gaps: [PlaceContent.Gap]
    /// `nil` until the first answer about these places.
    var receivedAt: Date?
    /// Whether a place without rows has no departures. See `KnownDepartures`.
    var isRecent = false

    var hasDepartures: Bool { groups.contains { !$0.rows.isEmpty } }

    var rowIDs: [RowID] {
        groups.flatMap { group in
            [RowID(place: group.id)] + group.rows.map { RowID(place: group.id, row: $0.id) }
        }
    }

    /// Only the names of the places.
    init(_ places: HomePlaces) {
        groups = places.items.map { Group(item: $0, rows: []) }
        gaps = []
    }

    /// `nil` when the content is the same as `old`.
    @concurrent
    static func made(of places: HomePlaces, _ known: KnownDepartures, now: Date, unless old: HomeContent?) async -> HomeContent? {
        let new = HomeContent(places, known, now: now)
        return new == old ? nil : new
    }

    private init(_ places: HomePlaces, _ known: KnownDepartures, now: Date) {
        let isByDistance = if case .favorites = places.subject { false } else { true }
        var listed: Set<PlaceContent.Row.ID> = []
        groups = places.items.compactMap { item in
            let stops = Set(item.place.stops.map(\.id))
            let all = PlaceContent.directions(of: known.runs.filter { stops.contains($0.departure.stop) }, now: now)
            // A line that stops also at a nearer place is taken there.
            let new = isByDistance ? all.filter { !listed.contains($0.id) } : all
            if new.isEmpty, !all.isEmpty { return nil }
            let rows = Self.first(of: new)
            // Only what can be seen: the others may stop also at the next place.
            listed.formUnion(rows.map(\.id))
            let gaps = rows.isEmpty ? PlaceContent.gaps(of: known, among: [], in: Set(stops.map(\.feed))) : []
            return Group(item: item, rows: rows, hasMore: new.count > rows.count, gap: gaps.first)
        }
        gaps = PlaceContent.gaps(of: known, among: known.runs.filter { !$0.hasLeft(by: now) })
        isRecent = known.isRecent(at: now)
        // Old rows that have all left say nothing any more: it is as before the first answer.
        receivedAt = isRecent || hasDepartures ? known.receivedAt : nil
        // The nearest place says that it has no departures: the traveller sees it. The others would only take room.
        if isByDistance, hasDepartures {
            groups = groups.prefix(1) + groups.dropFirst().filter { !$0.rows.isEmpty || !$0.item.isAnswered }
        }
    }

    /// Those that leave first, in the order that they had.
    private static func first(of rows: [PlaceContent.Row]) -> [PlaceContent.Row] {
        guard rows.count > rowsPerPlace else { return rows }
        let times = rows.map { ($0.next.first ?? $0.canceled[0]).departure.time.best }
        let first = Set(times.indices.sorted { (times[$0], $0) < (times[$1], $1) }.prefix(rowsPerPlace))
        return rows.indices.filter(first.contains).map { rows[$0] }
    }
}
