import MapKit

/// An `MKMapView` that tells when its size or its safe area change, and where it is.
///
/// `visibleMapRect` is only the part inside the layout margins: what is really on the screen comes from the corners.
final class ContainedMap: MKMapView {
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        onLayout?()
    }

    /// VoiceOver gets our markers and the link of Apple. The streets, the shops and the towns of the map are tens of
    /// elements before those of the panel, and when one goes away the focus falls somewhere into the list.
    override var accessibilityElements: [Any]? {
        get {
            let markers = annotations.filter { !($0 is MKUserLocation) }.compactMap(view).filter(\.isAccessibilityElement)
            let link = subviews.filter { $0.frame.size != frame.size }
            return markers.sorted { $0.frame.minY < $1.frame.minY } + link
        }
        set {}
    }

    /// The map never turns, so a box of the screen is a box of the map. Where the screen shows the edge of the world,
    /// the 180th meridian, the box goes on beyond `MKMapRect.world`.
    func mapRect(of box: CGRect) -> MKMapRect {
        let start = MKMapPoint(convert(box.origin, toCoordinateFrom: self))
        let scale = pointsOfMapPerScreenPoint
        return MKMapRect(x: start.x, y: start.y, width: box.width * scale, height: box.height * scale)
    }

    var pointsOfMapPerScreenPoint: Double {
        let left = MKMapPoint(convert(CGPoint(x: bounds.minX, y: bounds.midY), toCoordinateFrom: self))
        let right = MKMapPoint(convert(CGPoint(x: bounds.maxX, y: bounds.midY), toCoordinateFrom: self))
        // The map does not move so far away that the whole world is on the screen.
        let width = right.x < left.x ? right.x - left.x + MKMapSize.world.width : right.x - left.x
        return width / bounds.width
    }

    /// Of 512 px tiles.
    var zoom: Double {
        bounds.isEmpty ? 0 : MapZoom.zoom(of: pointsOfMapPerScreenPoint)
    }
}
