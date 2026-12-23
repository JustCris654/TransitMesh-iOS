import Domain
import Foundation
import Observation

/// Where the traveller is: the open pages and the height of the panel. One for each scene.
@Observable
final class Router {
    var path: [Page] = [] {
        didSet { pathChanged(from: oldValue) }
    }
    var height = PanelHeight.half

    /// For each open page, the height of the panel before it: going back finds the panel as it was.
    private var heightsBefore: [PanelHeight] = []
    @ObservationIgnored private var models: [Page: AnyObject] = [:]

    func open(_ page: Page) {
        path.append(page)
    }

    /// A tap on the map: the place replaces what is open, it does not pile up.
    func pick(_ place: Place) {
        if path == [.place(place)] {
            if height == .low { height = .half }
        } else {
            path = [.place(place)]
        }
    }

    /// Opens the journeys. When one end was chosen on the search page, that page goes away, and the journeys before it
    /// are replaced: "back" never finds a choice that was already made.
    func show(_ route: Route) {
        if case .journeys = path.last {
            // Changed on its own page, as when the two ends change place: the panel stays where the traveller put it.
            let height = height
            path[path.count - 1] = .journeys(route)
            self.height = height
            return
        }
        var pages = path
        if case .search = pages.last { pages.removeLast() }
        if case .journeys = pages.last { pages.removeLast() }
        path = pages + [.journeys(route)]
    }

    /// The model of an open page. It lives here because turning the phone makes all the views of the panel again.
    func model<Model: AnyObject>(for page: Page, make: () -> Model) -> Model {
        if let model = models[page] as? Model { return model }
        let model = make()
        models[page] = model
        return model
    }

    private func pathChanged(from old: [Page]) {
        models = models.filter { path.contains($0.key) }
        let kept = zip(path, old).prefix { $0 == $1 }.count
        guard kept < max(path.count, old.count) else { return }
        // A page that goes away gives back the height that it found.
        if kept < heightsBefore.count {
            height = heightsBefore[kept]
            heightsBefore.removeSubrange(kept...)
        }
        for page in path[kept...] {
            heightsBefore.append(height)
            height = page.openingHeight
        }
    }

    // MARK: Restoration

    /// Later the traveller is somewhere else, and wants what is near.
    private static let savedLimit: TimeInterval = 3600

    private struct Saved: Codable {
        var date = Date.now
        var path: [Page]
        var height: PanelHeight
        var heightsBefore: [PanelHeight]
    }

    var saved: Data? {
        get { try? JSONEncoder().encode(Saved(path: path, height: height, heightsBefore: heightsBefore)) }
        set {
            guard let newValue, let saved = try? JSONDecoder().decode(Saved.self, from: newValue),
                Date.now.timeIntervalSince(saved.date) < Self.savedLimit
            else { return }
            path = saved.path
            (height, heightsBefore) = (saved.height, saved.heightsBefore)
        }
    }
}
