import Domain
import MapKit

/// A vehicle of the public transport.
nonisolated struct MapVehicle: Hashable {
    var line: Line
    var motion: VehicleMotion

    var id: Vehicle.ID { motion.vehicle.id }
    /// Now.
    @MainActor var point: MKMapPoint { MKMapPoint(motion.place.coordinate.location) }
}

/// Moves the vehicles in sight, ten times a second: with one long animation instead they would be up to 31 points from
/// their place after a move of the map. A view exists only while it is needed.
final class VehicleMarkers {
    private let map: ContainedMap
    private var shown: [Vehicle.ID: VehicleAnnotation] = [:]
    private var clock: CADisplayLink?

    /// Those of the open page.
    var open: [MapVehicle] = [] {
        didSet { if open != oldValue { changed() } }
    }
    /// All the others that the map knows. None while the layer is off.
    var others: [MapVehicle] = [] {
        didSet { changed() }
    }
    /// Both, for the steps. Those of the page first: they are among the others too, and one can run two rides of a journey.
    private var all: [(vehicle: MapVehicle, isOpen: Bool)] = []
    /// The lines of a trip or of a journey say something else.
    var isFaded = false
    /// Touched, while a second tap could still make it a zoom.
    var touched: Vehicle.ID? {
        didSet { if touched != oldValue { step() } }
    }
    /// Nobody can see the map.
    var isHidden = false {
        didSet { clock?.isPaused = isHidden }
    }
    /// VoiceOver gets the vehicles in this area, from the zoom where they have a name.
    var reach = MKMapRect.null

    init(map: ContainedMap) {
        self.map = map
        map.register(VehicleMarkerView.self, forAnnotationViewWithReuseIdentifier: VehicleMarkerView.identifier)
    }

    func stop() {
        clock?.invalidate()
        clock = nil
    }

    private func changed() {
        all = open.map { ($0, true) } + others.map { ($0, false) }
        for (vehicle, _) in all.reversed() where !vehicle.motion.isLost(at: .now) { shown[vehicle.id]?.vehicle = vehicle }
        if all.isEmpty {
            stop()
        } else if clock == nil {
            let clock = CADisplayLink(target: self, selector: #selector(step))
            clock.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 10, preferred: 10)
            clock.isPaused = isHidden
            // Also while a finger moves the map.
            clock.add(to: .main, forMode: .common)
            self.clock = clock
        }
        step()
    }

    /// After a change of the colours or of the text size.
    func redraw() {
        map.removeAnnotations(Array(shown.values))
        shown = [:]
        step()
    }

    func view(for annotation: VehicleAnnotation, onOpen: @escaping (MapVehicle) -> Void) -> VehicleMarkerView? {
        let view = map.dequeueReusableAnnotationView(withIdentifier: VehicleMarkerView.identifier, for: annotation)
        guard let view = view as? VehicleMarkerView else { return nil }
        view.onOpen = onOpen
        view.show(annotation, traits: map.traitCollection)
        return view
    }

    /// Not those of the open page.
    func hit(by finger: CGPoint) -> (vehicle: MapVehicle, hit: MarkerHit)? {
        shown.values.filter { $0.look?.isOpen == false }
            .compactMap { annotation in map.hit(annotation, by: finger).map { (annotation.vehicle, $0) } }.min { $0.1 < $1.1 }
    }

    @objc private func step() {
        let now = Date.now
        let scale = map.pointsOfMapPerScreenPoint
        let zoom = MapZoom.zoom(of: scale)
        let sight = map.mapRect(of: map.bounds).grown(by: 0.5)
        let turn = map.camera.heading
        let traits = map.traitCollection
        let jumps = UIAccessibility.isReduceMotionEnabled

        var new: [VehicleAnnotation] = []
        var unnamed: [VehicleAnnotation] = []
        var badges = Badges(map: map, traits: traits)
        for (vehicle, isOpen) in all where !vehicle.motion.isLost(at: now) {
            let place = vehicle.motion.place(at: now, jumps: jumps)
            let point = MKMapPoint(place.coordinate.location)
            guard isOpen || sight.contains(point) else { continue }
            var look = VehicleAnnotation.Look()
            look.isOpen = isOpen
            look.isTouched = touched == vehicle.id
            let isDoubtful = now.timeIntervalSince(vehicle.motion.vehicle.measuredAt) > Vehicle.doubtAge
            look.opacity = (isFaded && !isOpen ? 0.25 : 1) * (isDoubtful ? 0.5 : 1)
            look.heading = place.heading.map { ($0 - turn + 360).rounded().truncatingRemainder(dividingBy: 360) }
            look.isInReach = !isOpen && zoom >= MapZoom.namedVehicles && reach.contains(point)

            let annotation: VehicleAnnotation
            if let known = shown[vehicle.id] {
                // Once each.
                guard known.steppedAt != now else { continue }
                annotation = known
                // Of the two of a vehicle that of the page can get lost first: a tap and VoiceOver then mean the other one.
                if known.vehicle.motion.isLost(at: now) { known.vehicle = vehicle }
                // Less cannot be seen.
                if hypot(point.x - known.point.x, point.y - known.point.y) > 0.3 * scale { known.move(to: point) }
            } else {
                // Hundreds of views at once would stop the map: the others come with the next steps.
                guard new.count < 40 else { continue }
                annotation = VehicleAnnotation(vehicle, at: point)
                shown[vehicle.id] = annotation
                new.append(annotation)
            }
            annotation.steppedAt = now
            // Who has a badge keeps it, as long as there is room.
            if zoom >= MapZoom.namedVehicles {
                let isFirst = isOpen || annotation.look?.isNamed == true
                look.isNamed = isFirst && badges.add(annotation)
                if !look.isNamed { unnamed.append(annotation) }
            }
            if isOpen { look.isNamed = true }
            annotation.nextLook = look
        }
        for annotation in unnamed where badges.add(annotation) { annotation.nextLook.isNamed = true }

        let gone = shown.filter { $0.value.steppedAt != now }
        for id in gone.keys { shown[id] = nil }
        for annotation in shown.values where annotation.look != annotation.nextLook {
            annotation.look = annotation.nextLook
            (map.view(for: annotation) as? VehicleMarkerView)?.show(annotation, traits: traits)
        }
        if !gone.isEmpty { map.removeAnnotations(Array(gone.values)) }
        if !new.isEmpty { map.addAnnotations(new) }
    }
}

/// Where the badges are. At a terminal there are twenty vehicles at one point: those without room are small arrows.
private struct Badges {
    let map: ContainedMap
    let traits: UITraitCollection
    private var taken: [CGRect] = []

    init(map: ContainedMap, traits: UITraitCollection) {
        (self.map, self.traits) = (map, traits)
    }

    /// `false`: there is no room.
    mutating func add(_ annotation: VehicleAnnotation) -> Bool {
        let size = annotation.badgeSize ?? VehicleMarkerView.badgeSize(of: annotation.vehicle.line, traits: traits)
        annotation.badgeSize = size
        let middle = map.convert(annotation.coordinate, toPointTo: map)
        let box = CGRect(
            x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        guard !taken.contains(where: box.intersects) else { return false }
        taken.append(box)
        return true
    }
}

final class VehicleAnnotation: NSObject, MKAnnotation {
    struct Look: Hashable {
        /// Of the page that is open.
        var isOpen = false
        /// A badge with its means and its line, else a small arrow.
        var isNamed = false
        var isTouched = false
        var isInReach = false
        var opacity = 1.0
        /// Degrees clockwise from the top of the screen.
        var heading: Double?
    }

    var vehicle: MapVehicle {
        didSet { if vehicle.line != oldValue.line { (look, badgeSize) = (nil, nil) } }
    }
    /// `nil` before the first one.
    var look: Look?
    var nextLook = Look()
    /// The last step that had this vehicle.
    var steppedAt = Date.distantPast
    /// Once it was measured. With the size of the texts all annotations change.
    var badgeSize: CGSize?
    private(set) var point: MKMapPoint
    @objc private(set) var coordinate: CLLocationCoordinate2D

    init(_ vehicle: MapVehicle, at point: MKMapPoint) {
        self.vehicle = vehicle
        self.point = point
        coordinate = point.coordinate
    }

    func move(to point: MKMapPoint) {
        self.point = point
        willChangeValue(forKey: "coordinate")
        coordinate = point.coordinate
        didChangeValue(forKey: "coordinate")
    }

    /// MapKit observes the coordinate, and asks for the old one each time. By itself Foundation makes an `NSInvocation` for the
    /// change of a struct, and another one to read it: more than half of what a move costs outside of MapKit.
    nonisolated override func value(forKey key: String) -> Any? {
        guard key == "coordinate" else { return super.value(forKey: key) }
        return NSValue(mkCoordinate: MainActor.assumeIsolated { coordinate })
    }
}

/// How well a finger means a marker: that it is on it counts more than how near its middle is.
struct MarkerHit: Comparable {
    var isBeside: Bool
    var distance: Double

    static func < (left: MarkerHit, right: MarkerHit) -> Bool {
        left.isBeside == right.isBeside ? left.distance < right.distance : right.isBeside
    }
}

extension MKMapView {
    /// `nil`: too far, or without a view. A marker takes at least 44 points.
    func hit(_ annotation: MKAnnotation, by finger: CGPoint) -> MarkerHit? {
        guard let view = view(for: annotation) else { return nil }
        let point = convert(finger, to: view)
        let distance = hypot(point.x - view.bounds.midX, point.y - view.bounds.midY)
        let isBeside = !view.bounds.contains(point)
        return isBeside && distance > 22 ? nil : MarkerHit(isBeside: isBeside, distance: distance)
    }
}
