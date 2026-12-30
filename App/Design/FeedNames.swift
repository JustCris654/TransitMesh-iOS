import Backend
import Domain
import Foundation
import Observation

/// What the backend covers: the names of the feeds, to say which one does not answer, and the area. Asked once for the
/// whole app, and only when it is needed.
@Observable
final class FeedNames {
    private var feeds: [String: Coverage.Feed]?
    /// Where a journey can start or end. `nil` while it is not known.
    private(set) var area: Area?
    /// What a search can do with an own vehicle. `nil` while it is not known.
    private(set) var ownVehicles: [Mode: Set<OwnVehicle.Use>]?
    private let backend: BackendClient

    init(backend: BackendClient) {
        self.backend = backend
    }

    /// For feeds that did not answer.
    func silence(of feeds: [String]) -> String {
        few(feeds).map { String(localized: "Gli orari di \($0) non rispondono") }
            ?? String(localized: "Alcuni orari non rispondono")
    }

    /// For feeds without a timetable for the day of a journey.
    func absence(of feeds: [String]) -> String {
        few(feeds).map { String(localized: "Mancano gli orari di \($0) per questo giorno") }
            ?? String(localized: "Mancano alcuni orari per questo giorno")
    }

    /// Why there is no journey: without the timetables of someone "no journey" would not be true.
    func nothing(in plan: JourneyPlan) -> String {
        if !plan.silentFeeds.isEmpty { return silence(of: plan.silentFeeds) }
        if !plan.expiredFeeds.isEmpty { return absence(of: plan.expiredFeeds) }
        return String(localized: "Nessun viaggio trovato")
    }

    /// A long journey can miss ten of them: their names would take the place of the journeys.
    private func few(_ feeds: [String]) -> String? {
        feeds.count > 3 ? String(localized: "\(feeds.count) operatori") : list(feeds)
    }

    /// "Trenitalia e ATAC", `nil` while a name is not known: the ids are for the developers.
    func list(_ feeds: [String]) -> String? {
        let known = feeds.compactMap { self.feeds?[$0]?.shortName }
        return known.count == feeds.count ? known.formatted(.list(type: .and)) : nil
    }

    /// Why some departures can be missing, in words. A name that is not known yet does not make them wait.
    func text(_ gap: PlaceContent.Gap) -> String {
        switch gap {
        case .silent(let feeds, _): silence(of: feeds)
        case .expired(let feeds):
            list(feeds).map { String(localized: "Mancano gli orari di oggi di \($0)") }
                ?? String(localized: "Mancano alcuni orari di oggi")
        }
    }

    /// Those that have a timetable today and stops around one of the points. One that nobody has renewed is missing on every
    /// day, and between Milan and Rome there are fifteen that nobody would take.
    func current(of ids: [String], near points: [Coordinate]) -> [String] {
        let today = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .italy).year().month().day())
        return ids.filter { id in
            guard let feed = feeds?[id], let area = feed.area else { return false }
            return feed.validFrom <= today && today <= feed.validTo && points.contains(where: area.contains)
        }
    }

    /// From the first to the last day with a timetable of all these feeds.
    func days(of ids: [String]) -> ClosedRange<String>? {
        let known = ids.compactMap { feeds?[$0] }
        guard let first = known.map(\.validFrom).max(), let last = known.map(\.validTo).min() else { return nil }
        return first...last
    }

    /// Without the own vehicle where the server does not know it.
    func possible(_ options: JourneyOptions) -> JourneyOptions {
        guard let own = options.own, let ownVehicles else { return options }
        let uses = own.uses.intersection(ownVehicles[own.mode] ?? [])
        var options = options
        if uses.isEmpty { options.own = nil } else { options.own?.uses = uses }
        return options
    }

    func directSources(in area: Area?) -> [URL] {
        guard let feeds else { return [] }
        let urls = feeds.values.compactMap { feed -> URL? in
            if let area, let bounds = feed.area, !area.intersects(bounds) { return nil }
            return feed.licence?.directSource
        }
        return Set(urls).sorted { $0.absoluteString < $1.absoluteString }
    }

    func load() async {
        guard feeds == nil, let coverage = try? await backend.coverage() else { return }
        (area, ownVehicles) = (coverage.area, coverage.ownVehicles)
        feeds = Dictionary(coverage.feeds.map { ($0.id, $0) }) { first, _ in first }
    }
}

extension Coverage.Feed {
    /// "Trenitalia" for "Trenitalia (national rail)": what follows the name is a note for the developers.
    fileprivate var shortName: String {
        name.prefix { $0 != "(" && $0 != "[" }.trimmingCharacters(in: .whitespaces)
    }
}
