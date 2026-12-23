import Backend
import Domain
import Foundation
import Observation

/// The names of the feeds, to say which one does not answer. Asked once for the whole app, and only when one is needed.
@Observable
final class FeedNames {
    private var names: [String: String]?
    private let backend: BackendClient

    init(backend: BackendClient) {
        self.backend = backend
    }

    /// "Trenitalia e ATAC", `nil` while a name is not known: the ids are for the developers.
    func list(_ feeds: [String]) -> String? {
        let known = feeds.compactMap { names?[$0] }
        return known.count == feeds.count ? known.formatted(.list(type: .and)) : nil
    }

    func load() async {
        guard names == nil, let coverage = try? await backend.coverage() else { return }
        names = Dictionary(coverage.feeds.map { ($0.id, $0.shortName) }) { first, _ in first }
    }
}

extension Coverage.Feed {
    /// "Trenitalia" for "Trenitalia (national rail)": what follows the name is a note for the developers.
    fileprivate var shortName: String {
        name.prefix { $0 != "(" && $0 != "[" }.trimmingCharacters(in: .whitespaces)
    }
}
