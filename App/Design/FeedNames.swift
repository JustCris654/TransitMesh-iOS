import Backend
import Domain
import Foundation
import Observation

/// What the backend covers: the names of the feeds, to say which one does not answer, and the area. Asked once for the
/// whole app, and only when it is needed.
@Observable
final class FeedNames {
    private var names: [String: String]?
    /// Where a journey can start or end. `nil` while it is not known.
    private(set) var area: Area?
    private let backend: BackendClient

    init(backend: BackendClient) {
        self.backend = backend
    }

    /// "Trenitalia e ATAC", `nil` while a name is not known: the ids are for the developers.
    func list(_ feeds: [String]) -> String? {
        let known = feeds.compactMap { names?[$0] }
        return known.count == feeds.count ? known.formatted(.list(type: .and)) : nil
    }

    /// Why some departures can be missing, in words. A name that is not known yet does not make them wait.
    func text(_ gap: PlaceContent.Gap) -> String {
        switch gap {
        case .silent(let feeds, _):
            list(feeds).map { String(localized: "Gli orari di \($0) non rispondono") }
                ?? String(localized: "Alcuni orari non rispondono")
        case .expired(let feeds):
            list(feeds).map { String(localized: "Mancano gli orari di oggi di \($0)") }
                ?? String(localized: "Mancano alcuni orari di oggi")
        }
    }

    func load() async {
        guard names == nil, let coverage = try? await backend.coverage() else { return }
        area = coverage.area
        names = Dictionary(coverage.feeds.map { ($0.id, $0.shortName) }) { first, _ in first }
    }
}

extension Coverage.Feed {
    /// "Trenitalia" for "Trenitalia (national rail)": what follows the name is a note for the developers.
    fileprivate var shortName: String {
        name.prefix { $0 != "(" && $0 != "[" }.trimmingCharacters(in: .whitespaces)
    }
}
