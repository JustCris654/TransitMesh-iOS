import Domain
import Foundation

/// The places whose departures the home lists, in their order.
nonisolated struct HomePlaces: Hashable {
    enum Subject: Hashable {
        enum Kind {
            case around, area, favorites
        }

        /// Near the traveller, wherever they are at the moment of each question.
        case around
        case area(Area)
        case favorites([SavedStop])

        var kind: Kind {
            switch self {
            case .around: .around
            case .area: .area
            case .favorites: .favorites
            }
        }
    }

    struct Item: Hashable {
        var place: Place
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

/// The last answer about a list.
nonisolated struct HomeAnswer: Codable {
    /// Those that were asked.
    var places: [Place]
    var known: KnownDepartures
}

/// What the home shows of the departures at a given moment.
nonisolated struct HomeContent: Hashable {
    /// A large station has tens of directions: the others are on its page.
    private static let rowsPerPlace = 6

    struct Group: Hashable, Identifiable {
        var item: HomePlaces.Item
        var rows: [PlaceContent.Row]
        /// More than the rows.
        var hasMore: Bool
        /// Whether the last answer is also about this place. Else nobody knows what leaves there.
        var isAnswered: Bool
        /// Why nobody knows whether something leaves, when there are no rows.
        var gap: PlaceContent.Gap?

        var id: StopID { item.place.id }
    }

    /// Of the list: the name of a place, or one of its rows.
    struct RowID: Hashable {
        var place: StopID
        var row: PlaceContent.Row.ID?
    }

    var places: HomePlaces
    var groups: [Group]
    var gaps: [PlaceContent.Gap]
    /// `nil` until the first answer about these places.
    var receivedAt: Date?
    /// Whether an answered place without rows has no departures. See `KnownDepartures`.
    var isRecent: Bool

    var hasDepartures: Bool { groups.contains { !$0.rows.isEmpty } }

    var rowIDs: [RowID] {
        groups.flatMap { group in
            [RowID(place: group.id)] + group.rows.map { RowID(place: group.id, row: $0.id) }
        }
    }

    /// `answer` can be about other places too, or only about some of these. `nil` when the content is the same as `old`.
    @concurrent
    static func made(of places: HomePlaces, _ answer: HomeAnswer?, now: Date, unless old: HomeContent?) async -> HomeContent? {
        let new = HomeContent(places, answer, now: now)
        return new == old ? nil : new
    }

    private init(_ places: HomePlaces, _ answer: HomeAnswer?, now: Date) {
        self.places = places
        let isByDistance = places.subject.kind != .favorites
        let answered = Set((answer?.places ?? []).flatMap(\.stops).map(\.id))
        let listedStops = Set(places.items.flatMap(\.place.stops).map(\.id))
        let coming = (answer?.known.runs ?? []).filter { listedStops.contains($0.departure.stop) && !$0.hasLeft(by: now) }
        func gaps(of stops: Set<StopID>, among coming: [KnownDepartures.Run]) -> [PlaceContent.Gap] {
            answer.map { PlaceContent.gaps(of: $0.known, among: coming, in: Set(stops.map(\.feed))) } ?? []
        }

        var listed: Set<PlaceContent.Row.ID> = []
        groups = places.items.compactMap { item in
            let stops = Set(item.place.stops.map(\.id))
            let all = PlaceContent.directions(
                of: coming.filter { stops.contains($0.departure.stop) }, silent: answer?.known.silentFeeds ?? [], now: now)
            // A line that stops also at a nearer place is taken there.
            let new = isByDistance ? all.filter { !listed.contains($0.id) } : all
            if new.isEmpty, !all.isEmpty { return nil }
            let rows = Self.first(of: new)
            // Only what can be seen: the others may stop also at the next place.
            listed.formUnion(rows.map(\.id))
            return Group(
                item: item, rows: rows, hasMore: new.count > rows.count, isAnswered: answered.isSuperset(of: stops),
                gap: rows.isEmpty ? gaps(of: stops, among: []).first : nil)
        }
        self.gaps = gaps(of: listedStops, among: coming)
        isRecent = answer?.known.isRecent(at: now) ?? false
        // Old rows that have all left say nothing any more: it is as before the first answer.
        if hasDepartures || isRecent && groups.contains(where: \.isAnswered) { receivedAt = answer?.known.receivedAt }
        // The nearest place says that it has no departures: the traveller sees it. The others would only take room.
        if isByDistance, hasDepartures {
            groups = groups.prefix(1) + groups.dropFirst().filter { !$0.rows.isEmpty || !$0.isAnswered }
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
