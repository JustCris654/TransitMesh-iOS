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
            var markers = annotations.filter { !($0 is MKUserLocation) }.compactMap(view).filter(\.isAccessibilityElement)
            if camera.pitch > 0 {
                // The box of the map in which they are chosen is larger there: it has some that the panel covers.
                var seen = bounds.inset(by: layoutMargins)
                (seen.origin.y, seen.size.height) = (safeAreaInsets.top, seen.maxY - safeAreaInsets.top)
                markers.removeAll { !seen.contains(convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), from: $0)) }
            }
            let link = subviews.filter { $0.frame.size != frame.size }
            return markers.sorted { $0.frame.minY < $1.frame.minY } + link
        }
        set {}
    }

    /// The box of the map around a box of the screen, which is larger where the map is turned or tilted. Where the screen
    /// shows the edge of the world, the 180th meridian, it goes on beyond `MKMapRect.world`.
    func mapRect(of box: CGRect) -> MKMapRect {
        let middle = mapPoint(at: CGPoint(x: box.midX, y: box.midY))
        let corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.minX, y: box.maxY),
            CGPoint(x: box.maxX, y: box.maxY),
        ].map { mapPoint(at: $0, near: middle) }
        return corners.reduce(.null) { $0.union(MKMapRect(origin: $1, size: MKMapSize())) }
    }

    /// At mid height: on a tilted map less of the world is below it, and more above it.
    var pointsOfMapPerScreenPoint: Double {
        let middle = mapPoint(at: CGPoint(x: bounds.midX, y: bounds.midY))
        let left = mapPoint(at: CGPoint(x: bounds.minX, y: bounds.midY), near: middle)
        let right = mapPoint(at: CGPoint(x: bounds.maxX, y: bounds.midY), near: middle)
        return hypot(right.x - left.x, right.y - left.y) / bounds.width
    }

    private func mapPoint(at point: CGPoint) -> MKMapPoint {
        MKMapPoint(convert(point, toCoordinateFrom: self))
    }

    /// On the same side of the 180th meridian as the middle. The map does not move so far away that the whole world is on
    /// the screen.
    private func mapPoint(at point: CGPoint, near middle: MKMapPoint) -> MKMapPoint {
        var place = mapPoint(at: point)
        place.x -= ((place.x - middle.x) / MKMapSize.world.width).rounded() * MKMapSize.world.width
        return place
    }

    /// Of 512 px tiles.
    var zoom: Double {
        bounds.isEmpty ? 0 : MapZoom.zoom(of: pointsOfMapPerScreenPoint)
    }
}
