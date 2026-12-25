import Domain
import MapKit

/// What the map must keep in sight, in the part that the panel leaves free.
///
/// MapKit fits its region again whenever its container changes. So we remember what the traveller looked at,
/// and put it back after a rotation or when the panel moves, until the traveller moves the map.
final class MapCamera {
    private enum Target {
        case area(MKMapRect)
        case point(MKMapPoint, zoom: Double)
    }

    /// Close enough to tell the stops around a point apart.
    private static let streetZoom = 15.5
    /// Close enough to read the name of an alley, for who has to find it.
    private static let cornerZoom = 17.0
    private static let savedKey = "mapArea"
    private static let italy = Area(south: 36.4, west: 6.6, north: 47.1, east: 18.6)

    private let map: ContainedMap
    private var target: Target
    /// A page asked for the target and nobody has moved the map since: the panel may not cover it.
    private var isAsked = false
    /// We are moving the map.
    private var isMoving = false
    /// The traveller has moved the map or the panel since the target was shown: what they see now is the new one.
    private var isTargetOld = false
    private var size = CGSize.zero
    private var resizedAt = ContinuousClock.now

    /// Where the traveller left the map. `nil` at the first launch.
    static var saved: Area? {
        AppServices.settings.data(forKey: savedKey).flatMap { try? JSONDecoder().decode(Area.self, from: $0) }
            .flatMap { hasSize($0) ? $0 : nil }
    }

    init(map: ContainedMap) {
        self.map = map
        target = .area((Self.saved ?? Self.italy).mapRect)
    }

    /// The part of the map that nothing covers. `nil` when the panel leaves too little to look at.
    var freeRect: MKMapRect? { free.map(map.mapRect) }

    private var free: CGRect? {
        let free = map.bounds.inset(by: map.layoutMargins)
        return free.width >= 120 && free.height >= 120 ? free : nil
    }

    func show(_ request: MapModel.Target) {
        switch request {
        case .area(let area):
            // An area can be a single point: it is never shown closer than a few streets.
            let rect = area.mapRect.grown(by: 0.2)
            let least = 400 * MKMapPointsPerMeterAtLatitude(area.center.latitude)
            move(to: .area(rect.union(MKMapRect(center: rect.center, size: MKMapSize(width: least, height: least)))))
        case .point(let point):
            move(to: .point(MKMapPoint(point.location), zoom: max(map.zoom, Self.streetZoom)))
        }
    }

    /// Brings the map to the traveller, close enough to read the names around, and lets it follow. From far away a call
    /// only comes near: to be called again at the end of that move, and then with each new position while `isLimited`.
    ///
    /// MapKit follows at a zoom of its own, about 14, until two fingers choose another one, and a limit keeps it from
    /// moving away. The circle of a rough position must fit into it: MapKit shows all of the circle also from beyond the
    /// limit, and a camera that is there breaks at the next touch. The map goes black, or to a pole.
    func follow(_ position: CLLocation, isOnFoot: Bool) {
        guard let free else { return }
        // The closest zoom at which the circle fits. MapKit leaves a border of a third around it.
        let circle = 2 * position.horizontalAccuracy * MKMapPointsPerMeterAtLatitude(position.coordinate.latitude)
        let whole = MapZoom.zoom(of: 1.4 * circle / min(free.width, free.height))
        let near = min(isOnFoot ? Self.cornerZoom : Self.streetZoom, whole)
        // MapKit stays far away also when a rough position becomes a good one.
        guard map.zoom > near - 0.5 else {
            map.userTrackingMode = .none
            move(to: .point(MKMapPoint(position.coordinate), zoom: near), isComing: true)
            return
        }
        isComing = false
        farthest = max(farthest ?? 0, map.camera.centerCoordinateDistance * exp2(max(0, map.zoom - whole)))
        if map.userTrackingMode == .none {
            map.setUserTrackingMode(.follow, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    /// Whether the map moves to the traveller, to follow them from there.
    private(set) var isComing = false
    var isLimited: Bool { farthest != nil }

    private var farthest: CLLocationDistance? {
        didSet {
            guard farthest != oldValue else { return }
            // At the closest zoom the limit itself moves the map.
            isMoving = true
            defer { isMoving = false }
            map.cameraZoomRange = farthest.flatMap { MKMapView.CameraZoomRange(maxCenterCoordinateDistance: $0) }
        }
    }

    /// The traveller chooses the zoom, or the map no longer follows.
    func freeZoom() {
        farthest = nil
    }

    /// Moves the map, at the same zoom, when the point is covered. This ends the following of the traveller.
    func uncover(_ point: MKMapPoint) {
        guard !isFree(point), freeRect != nil else { return }
        move(to: .point(point, zoom: map.zoom))
    }

    func isFree(_ point: MKMapPoint) -> Bool {
        let free = map.bounds.inset(by: map.layoutMargins).insetBy(dx: 24, dy: 24)
        return free.width > 0 && free.height > 0 && map.mapRect(of: free).contains(point)
    }

    private func move(to new: Target, isComing: Bool = false) {
        self.isComing = isComing
        target = new
        isAsked = true
        isTargetOld = false
        freeZoom()
        moveToTarget(animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// A map that follows stops for the time of the change. MapKit still counts with the distance of the old size: under
    /// the limit of the new one it comes too close, stops by itself, and never lets the map go further away again.
    /// `true` for another size: `follow` is to be called when `isResizing` ends.
    func containerChanged() -> Bool {
        guard map.bounds.size != size else { return false }
        if map.userTrackingMode != .none {
            isComing = true
            map.userTrackingMode = .none
        }
        freeZoom()
        size = map.bounds.size
        resizedAt = .now
        isTargetOld = false
        moveToTarget(animated: false)
        return true
    }

    /// To be called when `isResizing` ends. In the layout MapKit still counts with the margins of before, and it does not
    /// always come back to them: the column of an iPad covered half of a journey when a narrow window became the whole screen.
    func fitAgain() {
        if !isTargetOld, map.userTrackingMode == .none { moveToTarget(animated: !UIAccessibility.isReduceMotionEnabled) }
    }

    func setMargins(_ margins: UIEdgeInsets) {
        guard map.layoutMargins != margins else { return }
        map.layoutMargins = margins
        guard isAsked || isResizing else {
            isTargetOld = true
            return
        }
        if map.userTrackingMode == .none { moveToTarget(animated: false) }
    }

    /// MapKit fits its region to a new size by itself: once before the layout, and once more after it.
    var isResizing: Bool {
        map.bounds.size != size || resizedAt.duration(to: .now) < Self.resizing
    }
    static let resizing = Duration.seconds(1)

    /// To be called when MapKit starts a move. `true` when it comes from the traveller, or follows them: neither we nor
    /// a new size asked for it.
    func moveStarts() -> Bool {
        guard !isMoving, !isResizing else { return false }
        isTargetOld = true
        isAsked = false
        isComing = false
        return true
    }

    func moveEnded() {
        guard map.bounds.size == size else { return }
        if isTargetOld {
            rested()
        } else if !isMoving, isResizing, map.userTrackingMode == .none {
            moveToTarget(animated: false)
        }
    }

    /// To be called when the map and the panel rest.
    func rested() {
        guard isTargetOld, let freeRect else { return }
        // An area fits whole into the shape of a turned phone: a map that follows would be further away after each turn.
        target = map.userTrackingMode == .none ? .area(freeRect) : .point(freeRect.center, zoom: map.zoom)
    }

    /// For the next launch.
    func save(_ rect: MKMapRect) {
        let area = Area(rect)
        guard Self.hasSize(area) else { return }
        AppServices.settings.set(try? JSONEncoder().encode(area), forKey: Self.savedKey)
    }

    /// The area of a broken camera has none, and the next launch would open on it.
    private static func hasSize(_ area: Area) -> Bool {
        area.south < area.north && area.west < area.east
    }

    private func moveToTarget(animated: Bool) {
        guard let free else { return }
        isMoving = true
        defer { isMoving = false }
        switch target {
        case .area(let rect):
            map.setVisibleMapRect(rect, animated: animated)
        case .point(let point, let zoom):
            let scale = MapZoom.pointsOfMap(perScreenPoint: zoom)
            let size = MKMapSize(width: free.width * scale, height: free.height * scale)
            map.setVisibleMapRect(MKMapRect(center: point, size: size), animated: animated)
        }
    }
}
