import Domain
import Observation
import SwiftUI

/// What the map shows and what the traveller does on it. The rest of the app talks to this, never to MapKit.
@Observable
final class MapModel {
    // MARK: Set by the open page

    /// The place whose page is open: its marker stands out.
    var selectedPlace: Place?
    /// The lines of a trip or of a journey. While there are some, the other places fade.
    var paths: [MapPath] = []
    /// The part of the map that the panel covers.
    var margins = EdgeInsets()

    // MARK: Told by the map

    /// What the traveller sees, without the part under the panel. `nil` until the map is on the screen.
    private(set) var visibleArea: Area?

    var onPickPlace: ((Place) -> Void)?
    /// A long press.
    var onPickPoint: ((Coordinate) -> Void)?

    // MARK: Camera

    /// Moves the camera so that all the area is visible above the panel.
    func show(_ area: Area) {}

    /// Moves the camera to a point, close enough to tell the stops around it apart.
    func show(_ point: Coordinate) {}
}

/// A line on the map.
struct MapPath: Hashable, Identifiable {
    enum Style: Hashable {
        case ride(LineColor?)
        case walk
    }

    var id: Int
    var points: [Coordinate]
    var style: Style
    /// Drawn as small rings on the line.
    var stops: [Coordinate] = []
}
