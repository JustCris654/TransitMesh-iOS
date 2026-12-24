import Domain
import MapKit

/// Draws the lines of a trip or of a journey: under all of them their edges, then the colours, then the stops. And the place
/// where the own vehicle is left.
final class MapPaths {
    private let map: MKMapView
    private(set) var shown: [MapPath] = []
    private var overlays: [MKOverlay] = []
    private var parkings: [ParkingAnnotation] = []

    init(map: MKMapView) {
        self.map = map
    }

    func show(_ paths: [MapPath]) {
        guard paths != shown else { return }
        shown = paths
        redraw()
        map.removeAnnotations(parkings)
        parkings = paths.compactMap(\.parking).map { ParkingAnnotation(coordinate: $0.location) }
        map.addAnnotations(parkings)
    }

    func redraw() {
        let old = overlays
        let isDark = map.traitCollection.userInterfaceStyle == .dark
        let looks = shown.map { PathLook($0.style, isDark: isDark) }
        let drawn = zip(shown, looks).filter { $0.0.points.count > 1 }
        let lines =
            drawn.map { PathLine($0, color: $1.edge, width: $0.style.isRide ? 9 : 8) }
            + drawn.map { PathLine($0, color: $1.color, width: $0.style.isRide ? 6 : 5) }
        let stops = zip(shown, looks).filter { !$0.0.stops.isEmpty }.map { PathStops($0, look: $1) }
        map.addOverlays(lines, level: .aboveRoads)
        map.addOverlays(stops, level: .aboveLabels)
        // Without it a map that stands still goes on showing them, when no other lines take their place.
        for overlay in old { map.renderer(for: overlay)?.alpha = 0 }
        map.removeOverlays(old)
        overlays = lines + stops
    }

    static func renderer(for overlay: MKOverlay) -> MKOverlayRenderer? {
        if let stops = overlay as? PathStops { return PathStopsRenderer(stops) }
        guard let line = overlay as? PathLine else { return nil }
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.strokeColor = line.color
        renderer.lineWidth = line.width
        renderer.lineCap = .round
        renderer.lineJoin = .round
        renderer.lineDashPattern = line.dashes
        return renderer
    }

    /// `nil` for what is not the place of a vehicle.
    static func view(for annotation: MKAnnotation) -> MKAnnotationView? {
        guard annotation is ParkingAnnotation else { return nil }
        let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
        view.glyphImage = UIImage(systemName: "parkingsign")
        view.markerTintColor = .systemGray
        view.displayPriority = .required
        // The list says all of it, and there is nothing to open.
        view.isAccessibilityElement = false
        view.isEnabled = false
        return view
    }
}

private nonisolated final class ParkingAnnotation: MKPointAnnotation {}

nonisolated extension MapPath.Style {
    /// Of a vehicle that is not of the traveller: a whole line, thicker than the ways between.
    fileprivate var isRide: Bool { if case .ride = self { true } else { false } }
}

/// The colour of a path, and that of its edge: for a line darker on the light map and lighter on the dark one,
/// so that a yellow line does not vanish in the first and a black one in the second.
private struct PathLook {
    let color: UIColor
    let edge: UIColor

    init(_ style: MapPath.Style, isDark: Bool) {
        let ground = isDark ? LineColor(red: 40, green: 42, blue: 46) : LineColor(red: 245, green: 243, blue: 238)
        guard case .ride(let color) = style else {
            self.color = UIColor(isDark ? LineColor(red: 215, green: 220, blue: 230) : LineColor(red: 60, green: 70, blue: 85))
            edge = UIColor(ground)
            return
        }
        let line = color ?? (isDark ? LineColor(red: 150, green: 160, blue: 175) : LineColor(red: 95, green: 105, blue: 120))
        var part = 0.35
        var edge = line.mixed(with: isDark ? .white : .black, part: part)
        while edge.contrast(with: ground) < 3, part < 1 {
            part += 0.1
            edge = line.mixed(with: isDark ? .white : .black, part: part)
        }
        self.color = UIColor(line)
        self.edge = UIColor(edge)
    }
}

private nonisolated final class PathLine: MKPolyline {
    private(set) var color = UIColor.clear
    private(set) var width = 0.0
    /// The dots of a walk, the dashes of the own vehicle. The round ends make them longer by the width of the line.
    private(set) var dashes: [NSNumber]?

    convenience init(_ path: MapPath, color: UIColor, width: Double) {
        self.init(coordinates: path.points.map(\.location), count: path.points.count)
        self.color = color
        self.width = width
        dashes =
            switch path.style {
            case .walk: [0.1, 9]
            case .own: [9, 12]
            case .ride: nil
            }
    }
}

private nonisolated final class PathStops: NSObject, MKOverlay {
    let points: [MKMapPoint]
    let edge: CGColor
    let boundingMapRect = MKMapRect.world
    let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)

    @MainActor init(_ path: MapPath, look: PathLook) {
        points = path.stops.map { MKMapPoint($0.location) }
        edge = look.edge.cgColor
    }
}

private nonisolated final class PathStopsRenderer: MKOverlayRenderer {
    private let stops: PathStops

    init(_ stops: PathStops) {
        self.stops = stops
        super.init(overlay: stops)
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let point = 1 / Double(zoomScale)
        let radius = 4.5 * point
        let near = mapRect.insetBy(dx: -2 * radius, dy: -2 * radius)
        context.setLineWidth(2.5 * point)
        context.setStrokeColor(stops.edge)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        // From far away the rings would touch. The choice looks at all the stops, so that each tile makes the same.
        var last: MKMapPoint?
        for (index, stop) in stops.points.enumerated() {
            if let last, index < stops.points.count - 1, hypot(stop.x - last.x, stop.y - last.y) < 24 * point { continue }
            last = stop
            guard near.contains(stop) else { continue }
            let center = self.point(for: stop)
            let box = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
            context.addEllipse(in: box)
            context.drawPath(using: .fillStroke)
        }
    }
}

extension LineColor {
    fileprivate func mixed(with other: LineColor, part: Double) -> LineColor {
        func mix(_ one: UInt8, _ two: UInt8) -> UInt8 {
            UInt8((Double(one) + (Double(two) - Double(one)) * min(part, 1)).rounded())
        }
        return LineColor(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }
}

extension UIColor {
    convenience init(_ color: LineColor) {
        self.init(
            red: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255, alpha: 1)
    }
}
