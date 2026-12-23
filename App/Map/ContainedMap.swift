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

    /// The map never turns, so a box of the screen is a box of the map.
    func mapRect(of box: CGRect) -> MKMapRect {
        let start = MKMapPoint(convert(box.origin, toCoordinateFrom: self))
        let end = MKMapPoint(convert(CGPoint(x: box.maxX, y: box.maxY), toCoordinateFrom: self))
        return MKMapRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y)
    }

    var pointsOfMapPerScreenPoint: Double {
        mapRect(of: bounds).width / Double(bounds.width)
    }

    /// Of 512 px tiles.
    var zoom: Double {
        bounds.isEmpty ? 0 : log2(MKMapSize.world.width / (512 * pointsOfMapPerScreenPoint))
    }
}
