import Domain
import MapKit

/// The places as views: those in sight at street level, and at every zoom the one that is open.
/// A view exists only while it is needed, and moving the map changes only the difference.
final class PlaceMarkers {
    private let map: ContainedMap
    private var near: [StopID: PlaceAnnotation] = [:]
    private var highlighted: PlaceAnnotation?

    /// The scale for which the names were placed; `nil` when they must be placed again.
    private var namesScale: Double?
    private var nameSizes: [String: CGSize] = [:]

    /// Where other markers lie: no name goes under them.
    var occupied: [(point: MKMapPoint, size: CGSize)] = [] {
        didSet { namesScale = nil }
    }

    /// While a path is shown the places step back.
    var isFaded = false {
        didSet {
            guard isFaded != oldValue else { return }
            near.values.forEach { applyFade(to: $0) }
            namesScale = nil
        }
    }

    /// VoiceOver gets the places in this area: the views around it, and those under the panel, would be in the way.
    var reach = MKMapRect.null {
        didSet { near.values.forEach { map.view(for: $0)?.isAccessibilityElement = reach.contains($0.place.point) } }
    }

    init(map: ContainedMap) {
        self.map = map
        map.register(PlaceMarkerView.self, forAnnotationViewWithReuseIdentifier: PlaceMarkerView.identifier)
    }

    func highlight(_ place: Place?) {
        guard place != highlighted?.place.place else { return }
        let old = highlighted
        highlighted = place.map { PlaceAnnotation(MapPlace($0), isHighlighted: true) }
        if let highlighted { map.addAnnotation(highlighted) }
        if let old { map.removeAnnotation(old) }
        namesScale = nil
    }

    func refresh(_ index: PlaceIndex, zoom: Double) {
        var needed: [StopID: MapPlace] = [:]
        if zoom >= MapZoom.near {
            index.forEach(in: map.mapRect(of: map.bounds).grown(by: 0.5), zoom: zoom) { needed[$0.place.id] = $0 }
        }
        if let highlighted { needed[highlighted.place.place.id] = nil }

        let gone = near.filter { id, annotation in
            guard let place = needed[id] else { return true }
            return place !== annotation.place && place.place != annotation.place.place
        }
        for id in gone.keys { near[id] = nil }
        let new = needed.filter { near[$0.key] == nil }.mapValues { PlaceAnnotation($0, isHighlighted: false) }
        near.merge(new) { $1 }
        if !gone.isEmpty { map.removeAnnotations(Array(gone.values)) }
        if !new.isEmpty { map.addAnnotations(Array(new.values)) }

        let scale = 1 / map.pointsOfMapPerScreenPoint
        let isSameScale = namesScale.map { abs(scale / $0 - 1) < 0.01 } ?? false
        if !isSameScale || !gone.isEmpty || !new.isEmpty { placeNames(scale: scale) }
    }

    /// After a change of the colours or of the text size.
    func redraw() {
        nameSizes = [:]
        namesScale = nil
        let all = Array(near.values) + (highlighted.map { [$0] } ?? [])
        map.removeAnnotations(all)
        map.addAnnotations(all)
    }

    func view(for annotation: PlaceAnnotation, onOpen: @escaping (Place) -> Void) -> PlaceMarkerView? {
        let view = map.dequeueReusableAnnotationView(withIdentifier: PlaceMarkerView.identifier, for: annotation)
        guard let view = view as? PlaceMarkerView else { return nil }
        view.show(annotation, traits: map.traitCollection)
        view.onOpen = onOpen
        view.isAccessibilityElement = annotation.isHighlighted || reach.contains(annotation.place.point)
        applyFade(to: annotation, view: view)
        return view
    }

    /// The place whose icon or name is under the finger: of several the nearest.
    func place(at point: CGPoint) -> Place? {
        let all = Array(near.values) + (highlighted.map { [$0] } ?? [])
        let hits = all.compactMap { annotation -> (place: Place, distance: Double)? in
            guard let view = map.view(for: annotation) as? PlaceMarkerView,
                let distance = view.distance(from: map.convert(point, to: view))
            else { return nil }
            return (annotation.place.place, distance)
        }
        return hits.min { $0.distance < $1.distance }?.place
    }

    private func applyFade(to annotation: PlaceAnnotation, view: MKAnnotationView? = nil) {
        (view ?? map.view(for: annotation))?.alpha = isFaded && !annotation.isHighlighted ? 0.4 : 1
    }

    // MARK: Names

    /// Gives a name to the most important places first, under the icon or beside it, where it covers no icon and no name.
    private func placeNames(scale: Double) {
        namesScale = scale
        let important = near.values.sorted { one, two in
            let (left, right) = (one.place, two.place)
            if (left.mode == .rail) != (right.mode == .rail) { return left.mode == .rail }
            if left.place.lineCount != right.place.lineCount { return left.place.lineCount > right.place.lineCount }
            return (left.place.id.feed, left.place.id.stop) < (right.place.id.feed, right.place.id.stop)
        }
        let all = (highlighted.map { [$0] } ?? []) + important
        var taken = all.map { annotation in
            let side = PlaceMarkerView.side(annotation, traits: map.traitCollection)
            let point = annotation.place.point
            return CGRect(x: point.x * scale - side / 2, y: point.y * scale - side / 2, width: side, height: side)
        }
        taken += occupied.map { point, size in
            CGRect(
                x: point.x * scale - size.width / 2, y: point.y * scale - size.height / 2, width: size.width, height: size.height)
        }
        for (position, annotation) in all.enumerated() {
            let icon = taken[position]
            let size = nameSize(annotation.place.place.name)
            let free = PlaceMarkerView.NameSide.allCases.first { side in
                let frame = side.frame(of: size, beside: icon)
                return !taken.contains { $0.intersects(frame) }
            }
            let side = annotation.isHighlighted ? free ?? .below : isFaded ? nil : free
            if let side { taken.append(side.frame(of: size, beside: icon)) }
            guard annotation.nameSide != side else { continue }
            annotation.nameSide = side
            (map.view(for: annotation) as? PlaceMarkerView)?.showName(of: annotation, traits: map.traitCollection)
        }
    }

    private func nameSize(_ name: String) -> CGSize {
        if let known = nameSizes[name] { return known }
        let size = NameLabel.size(of: name, traits: map.traitCollection)
        nameSizes[name] = size
        return size
    }
}

final class PlaceAnnotation: NSObject, MKAnnotation {
    let place: MapPlace
    let isHighlighted: Bool
    let coordinate: CLLocationCoordinate2D
    var nameSide: PlaceMarkerView.NameSide?

    init(_ place: MapPlace, isHighlighted: Bool) {
        self.place = place
        self.isHighlighted = isHighlighted
        coordinate = place.place.coordinate.location
    }
}
