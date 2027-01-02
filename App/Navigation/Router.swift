import Domain
import Foundation
import Observation

/// Where the traveller is: the open pages and the height of the panel. The app has one window.
@Observable
final class Router {
    var path: [Page] = [] {
        didSet { pathChanged(from: oldValue) }
    }
    var height = PanelHeight.half
    /// The panel has three heights. The one in the middle depends on the page.
    var middleHeight: PanelHeight { path.last?.middleHeight ?? .half }

    /// Whether the search has taken the place of the list of the home, also while a page is open over it.
    var isSearching: Bool {
        get { heightBeforeSearch != nil }
        set {
            guard newValue != isSearching else { return }
            let before = homeHeight
            homeHeight = heightBeforeSearch ?? .full
            heightBeforeSearch = newValue ? before : nil
        }
    }
    private var heightBeforeSearch: PanelHeight?

    /// A new number puts the cursor into the field in sight, also when the keyboard was closed.
    private(set) var searchNumber = 0

    /// From any page. It opens over it, and "back" finds it as it was: a journey, or the choice of its start. A page with a
    /// search field only gets the cursor there.
    func openSearch() {
        switch path.last {
        case nil: isSearching = true
        case .search: break
        // In the place of the map under the pin, for the same choice.
        case .pointPicker(let goal): openPage(of: goal)
        default: openPage(of: .destination)
        }
        searchNumber += 1

        func openPage(of goal: SearchGoal) {
            // One that is already open further down has a text, and with a text the keyboard stays closed.
            models[.search(goal)] = nil
            path.append(.search(goal))
        }
    }

    /// The page that the last "back" has closed, until its row asks for the focus of VoiceOver. See `getsFocusBack`.
    var closed: Page?

    private var homeHeight: PanelHeight {
        get { heightsBefore.first ?? height }
        set { if heightsBefore.isEmpty { height = newValue } else { heightsBefore[0] = newValue } }
    }

    /// For each open page, the height of the panel before it: going back finds the panel as it was.
    private var heightsBefore: [PanelHeight] = []
    @ObservationIgnored private var models: [Page: AnyObject] = [:]

    /// A tap on the map: the place replaces what is open, it does not pile up.
    func pick(_ place: Place) {
        if path == [.place(place)] {
            if height == .low { height = .half }
        } else {
            path = [.place(place)]
        }
    }

    /// A finger held on the map.
    func pick(_ point: Coordinate) {
        path = [.point(.point(point, near: nil))]
    }

    /// Something that moves, or that can be rented. It belongs to the map also when its page is one to read.
    func pick(_ item: LiveLayers.Item) {
        switch item {
        case .vehicle(let vehicle):
            guard let trip = TripReference(vehicle) else { return }
            path = [.trip(trip)]
        case .shared(let spot):
            path = [.shared(spot)]
        }
        if height != middleHeight { height = middleHeight }
    }

    /// What the traveller chose for a goal, on the search page or anywhere else.
    func choose(_ end: JourneyEnd, for goal: SearchGoal, saved: SavedPlacesModel) {
        saved.remember(end)
        switch goal {
        case .home:
            saved.change { $0.home = end }
            path = pathWithoutSearch
        case .work:
            saved.change { $0.work = end }
            path = pathWithoutSearch
        case .destination, .newOrigin, .newDestination:
            if let route = goal.route(with: .chosen(end)) { show(route) }
        }
    }

    private var pathWithoutSearch: [Page] {
        let kept = path.lastIndex { page in
            switch page {
            case .search, .pointPicker: false
            default: true
            }
        }
        return Array(path.prefix((kept ?? -1) + 1))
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
        var pages = pathWithoutSearch
        if pages.isEmpty { isSearching = false }
        if case .journeys = pages.last { pages.removeLast() }
        path = pages + [.journeys(route)]
    }

    /// "Back" leads to the journey that it was started from, else to the home.
    func showGuidance() {
        switch path.last {
        case .guidance: if height == .low { height = .half }
        case .journey: path = path.filter { $0 != .guidance } + [.guidance]
        default: path = [.guidance]
        }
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
        closed = kept == path.count ? old[kept] : nil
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
    static let savedLimit: TimeInterval = 3600

    private struct Saved: Codable {
        var date = Date.now
        var path: [Page]
        var height: PanelHeight
        var heightsBefore: [PanelHeight]

        var isOld: Bool { -date.timeIntervalSinceNow >= Router.savedLimit }

        /// Who has a journey open makes it: it is needed from an hour before it to an hour after it, however long it takes.
        var hasPresentJourney: Bool {
            path.contains { page in
                if case .journey(let open) = page { open.isCurrent(at: .now) } else { false }
            }
        }
    }

    /// At this launch the traveller has been away for so long.
    private(set) var isBackLate = false

    var saved: Data? {
        get {
            // A journey as it stands now: the traveller can have chosen another departure.
            let pages = path.map { (models[$0] as? JourneyModel)?.page ?? $0 }
            // The text of the search is not kept, nor is its height.
            var saved = Saved(path: pages, height: height, heightsBefore: heightsBefore)
            if let heightBeforeSearch {
                if path.isEmpty { saved.height = heightBeforeSearch } else { saved.heightsBefore[0] = heightBeforeSearch }
            }
            return try? JSONEncoder().encode(saved)
        }
        set {
            guard let newValue, let saved = try? JSONDecoder().decode(Saved.self, from: newValue) else { return }
            isBackLate = saved.isOld
            guard !saved.isOld || saved.hasPresentJourney else { return }
            path = saved.path
            // Each page with its own height, the home first. A version without the third has saved a trip at half height.
            var heights = zip([nil] + path, saved.heightsBefore + [saved.height]).map { page, height in
                [.third, .half].contains(height) ? page?.middleHeight ?? .half : height
            }
            height = heights.removeLast()
            heightsBefore = heights
        }
    }
}

extension OpenJourney {
    @MainActor func isCurrent(at now: Date) -> Bool {
        guard let end = journey.legs.last?.arrival.best.instant else { return false }
        let last = visit?.choices.first?.arrival?.instant ?? visit?.earliest.instant ?? end
        return journey.departure.instant - Router.savedLimit <= now && now < last + Router.savedLimit
    }
}
