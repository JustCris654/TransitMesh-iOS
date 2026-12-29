import Domain
import SwiftUI

/// What a page shows on the map while it is the open one.
struct MapContent: Hashable {
    var place: Place?
    /// A pin.
    var point: Coordinate?
    /// The traveller moves the map under a pin.
    var isPicking = false
    var paths: [MapPath] = []
    /// They move by themselves, and the map does not follow them.
    var vehicles: [MapVehicle] = []
    /// `nil`: all of the paths, or the place, or the point.
    var focus: MapFocus?
}

/// What the map looks at, for a page that goes on by itself.
struct MapFocus: Hashable {
    enum Sight: Hashable {
        case area(Area)
        /// Wherever they go. On foot from so near that every corner can be told.
        case traveller(isOnFoot: Bool)
        /// The same from behind them, with the way to go up: degrees clockwise from north. `nil`: up stays what it is.
        case ahead(course: Double?)
    }

    /// Another number moves the map in any case. With the same one it moves only until the traveller moves it.
    var number: Int
    var sight: Sight
}

extension View {
    /// `page` `nil`: the first page of the panel. `content` `nil`: not known yet, the map stays as it is.
    func showsOnMap(_ content: MapContent? = MapContent(), page: Page?) -> some View {
        modifier(ShowsOnMap(content: content, page: page))
    }
}

/// Only the open page writes: the order in which SwiftUI removes the old page and shows the new one does not matter.
private struct ShowsOnMap: ViewModifier {
    let content: MapContent?
    let page: Page?
    @Environment(Router.self) private var router
    @Environment(MapModel.self) private var map

    func body(content view: Content) -> some View {
        view.onChange(of: router.path.last == page ? content : nil, initial: true) { _, content in
            guard let content else { return }
            if content.vehicles != map.vehicles { map.vehicles = content.vehicles }
            // Turning the phone makes the page again: the traveller may have moved the map since it was shown.
            let shown = MapContent(
                place: map.selectedPlace, point: map.pin, isPicking: map.isPicking, paths: map.paths, vehicles: content.vehicles,
                focus: map.focus)
            guard content != shown else { return }
            map.selectedPlace = content.place
            map.pin = content.point
            map.isPicking = content.isPicking
            map.paths = content.paths
            map.focus = content.focus
            if let focus = content.focus {
                guard focus.number != shown.focus?.number || (focus != shown.focus && map.isWhereAsked) else { return }
                if case .area(let area) = focus.sight { map.show(area) } else { map.isFollowing = true }
            } else if let area = Area(around: content.paths.flatMap(\.points)) {
                map.show(area)
            } else if let point = content.place?.coordinate ?? content.point,
                // After a path the map is as far away as its length.
                !shown.paths.isEmpty || map.visibleArea?.contains(point) != true
            {
                map.show(point)
            }
        }
    }
}
