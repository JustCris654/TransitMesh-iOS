import Domain
import Observation
import SwiftUI

/// What the map shows and what the traveller does on it. The rest of the app talks to this, never to MapKit.
@Observable
final class MapModel {
    // MARK: Set by the open page

    /// The place whose page is open: its marker stands out, and a panel that would cover it moves the map.
    var selectedPlace: Place?
    /// An address or a point whose page is open.
    var pin: Coordinate?
    /// The traveller chooses a point: a pin stays in the middle of what they see, and the map moves under it.
    var isPicking = false
    /// The lines of a trip or of a journey. While there are some, the other places fade.
    var paths: [MapPath] = []
    /// Those that run the trip or the rides of the journey.
    var vehicles: [MapVehicle] = []
    /// What the open page wants to be seen of all this, when it goes on by itself.
    var focus: MapFocus?
    /// The part of the map that the panel covers, from the edges of the screen. The map adds the safe area by itself.
    var margins = EdgeInsets()
    /// The panel hides all of the map: `margins` stay those of before.
    var isCovered = false

    // MARK: Set by the traveller

    var layers = MapLayers.saved {
        didSet { MapLayers.saved = layers }
    }

    // MARK: Told by the map

    /// What the traveller sees, without the part under the panel. `nil` until the map is on the screen.
    /// It changes when the map stops, and stays as it is while the panel covers everything.
    private(set) var visibleArea: Area?
    /// The map is on its way: `visibleArea` is not yet the one where it stops.
    private(set) var isMoving = false
    /// Why places of the visible area are missing. The map asks again by itself.
    private(set) var failure: BackendError?
    /// Places of the visible area are missing, and can still come.
    private(set) var isLoading = false
    /// Why layers that are on do not show what is there, one for each. One that has failed is the first.
    private(set) var layerNotices: [LayerNotice] = []

    var onPickPlace: ((Place) -> Void)?
    var onPickLive: ((LiveLayers.Item) -> Void)?
    /// A long press.
    var onPickPoint: ((Coordinate) -> Void)?

    /// Set by the map: asks now what failed.
    var onRetry: (() -> Void)?

    // MARK: Camera

    /// The map goes where the traveller goes, as soon as there is a position. Ends when the map is moved.
    var isFollowing = false {
        didSet { if isFollowing { isWhereAsked = false } }
    }
    /// The map is still where the last request sent it: the traveller has neither moved it nor let it follow them.
    private(set) var isWhereAsked = false

    enum Target {
        case area(Area)
        case point(Coordinate)
    }

    /// The last request to move the camera; the number tells two equal requests apart.
    private(set) var request: (number: Int, target: Target)?

    /// Moves the camera so that all the area is visible above the panel.
    func show(_ area: Area) {
        ask(for: .area(area))
    }

    /// Moves the camera to a point, close enough to tell the stops around it apart. It never moves away from the ground.
    func show(_ point: Coordinate) {
        ask(for: .point(point))
    }

    private func ask(for target: Target) {
        isFollowing = false
        isWhereAsked = true
        request = ((request?.number ?? 0) + 1, target)
    }

    func mapStarts(byHand isByHand: Bool) {
        if !isMoving { isMoving = true }
        if isByHand, isWhereAsked { isWhereAsked = false }
    }

    /// `isMoving`: what it shows on its way.
    func mapShows(_ area: Area?, isMoving: Bool, failure: BackendError?, isLoading: Bool, layerNotices: [LayerNotice]) {
        if let area, area != visibleArea { visibleArea = area }
        if isMoving != self.isMoving { self.isMoving = isMoving }
        if failure != self.failure { self.failure = failure }
        if isLoading != self.isLoading { self.isLoading = isLoading }
        if layerNotices != self.layerNotices { self.layerNotices = layerNotices }
    }
}

/// A line on the map.
nonisolated struct MapPath: Hashable, Identifiable {
    nonisolated enum Style: Hashable {
        case ride(LineColor?)
        case walk
        /// On the own vehicle.
        case own
    }

    var id: Int
    var points: [Coordinate]
    var style: Style
    /// Drawn as small rings on the line.
    var stops: [Coordinate] = []
    /// Where the own vehicle is left, or was.
    var parking: Coordinate?
}
