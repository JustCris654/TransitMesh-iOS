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
        /// Where somebody on foot goes, from behind them. The only one that is not flat with north up.
        case ahead(MKMapCamera)
    }

    /// Close enough to tell the stops around a point apart.
    private static let streetZoom = 15.5
    /// Close enough to read the name of an alley, for who has to find it.
    private static let cornerZoom = 17.0
    /// Metres. The next corners are in sight, and the houses do not hide the streets.
    private static let walkingDistance = 330.0
    private static let walkingPitch = 45.0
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
    /// What the panel and the edges of the screen take. Those of the map are larger while it looks ahead.
    private var margins = UIEdgeInsets.zero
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
        let free = map.bounds.inset(by: margins)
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
        guard map.zoom > near - 0.5, !isTilted else {
            map.userTrackingMode = .none
            move(to: .point(MKMapPoint(position.coordinate), zoom: max(near, min(map.zoom, whole))), isComing: true)
            return
        }
        isComing = false
        farthest = max(farthest ?? 0, map.camera.centerCoordinateDistance * exp2(max(0, map.zoom - whole)))
        if map.userTrackingMode == .none {
            map.setUserTrackingMode(.follow, animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    // MARK: The walking view

    var isTilted: Bool { if case .ahead = target { true } else { false } }
    /// The traveller has the map in their hands: it waits.
    private var isHeld = false
    private var heldAt = walkingDistance
    /// Nobody sees the map.
    var isAsleep = false
    private var distance = walkingDistance
    /// Moves the map a little with each frame. An animation of MapKit goes on under a finger and hides what it does, and
    /// whatever stops it ends the gesture too.
    private var walk: UIUpdateLink?
    /// On the way from one position to the next.
    var isWalking: Bool { walk != nil }

    /// Goes with somebody on foot. To be called with each position and each new course.
    ///
    /// Not with the following of MapKit: it turns with the compass, and has a zoom of its own.
    func look(from position: CLLocation, course: Double?, animated: Bool) {
        guard free != nil, !isHeld, !isAsleep else { return }
        if map.userTrackingMode != .none { map.userTrackingMode = .none }
        var heading = 0.0
        if case .ahead(let shown) = target { heading = shown.heading } else { distance = Self.walkingDistance }
        let camera = MKMapCamera(
            lookingAtCenter: position.coordinate, fromDistance: distance, pitch: Self.walkingPitch, heading: course ?? heading)
        // MapKit tells the same position again and again.
        if case .ahead(let shown) = target, !isTargetOld, shown.isEqual(to: camera) { return }
        (target, isAsked, isTargetOld, isComing) = (.ahead(camera), true, false, false)
        freeZoom()
        moveToTarget(animated: animated)
    }

    /// A finger comes down: the map stops where it is.
    func hold() {
        guard !isHeld else { return }
        (isHeld, heldAt) = (true, map.camera.centerCoordinateDistance)
        guard isWalking else { return }
        stop()
        isTargetOld = true
    }

    /// The distance that the traveller chose, with whatever gesture, counts until the map is flat again.
    func release(keepsDistance: Bool) {
        let now = map.camera.centerCoordinateDistance
        if keepsDistance, abs(now / heldAt - 1) > 0.01 { distance = now }
        isHeld = false
    }

    /// The traveller has moved the map.
    func letGo() {
        (isAsked, isTargetOld) = (false, true)
    }

    /// Flat, with north up, where the map is.
    func level() {
        guard isTilted, let free else { return }
        let middle = map.convert(CGPoint(x: free.midX, y: free.midY), toCoordinateFrom: map)
        move(to: .point(MKMapPoint(middle), zoom: map.zoom))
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
        let free = map.bounds.inset(by: margins).insetBy(dx: 24, dy: 24)
        return free.contains(map.convert(point.coordinate, toPointTo: map))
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

    func setMargins(_ new: UIEdgeInsets) {
        guard margins != new else { return }
        margins = new
        applyMargins()
        guard isAsked || isResizing else {
            isTargetOld = true
            return
        }
        if map.userTrackingMode == .none { moveToTarget(animated: false) }
    }

    private func applyMargins() {
        var new = margins
        new.top = marginTop
        if map.layoutMargins != new { map.layoutMargins = new }
    }

    /// Where the map looks ahead, the traveller is at three quarters of the height that is free.
    private var marginTop: Double { margins.top + (isTilted ? (free?.height ?? 0) / 2 : 0) }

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
        if isTilted { return target = .ahead(map.camera.copied) }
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
        stop()
        if !isTilted { applyMargins() }
        switch target {
        case .area(let rect):
            map.setVisibleMapRect(rect, animated: animated)
        case .point(let point, let zoom):
            let scale = MapZoom.pointsOfMap(perScreenPoint: zoom)
            let size = MKMapSize(width: free.width * scale, height: free.height * scale)
            map.setVisibleMapRect(MKMapRect(center: point, size: size), animated: animated)
        case .ahead(let camera):
            if animated { walk(to: camera) } else { place(camera, marginTop: marginTop) }
        }
    }

    private func stop() {
        walk?.isEnabled = false
        walk = nil
    }

    private func walk(to end: MKMapCamera) {
        let start = map.camera.copied
        let (from, to) = (MKMapPoint(start.centerCoordinate), MKMapPoint(end.centerCoordinate))
        let turn = remainder(end.heading - start.heading, 360)
        let startTop = map.layoutMargins.top
        let startedAt = ContinuousClock.now
        let link = UIUpdateLink(view: map) { [weak self] _, _ in
            guard let self else { return }
            // As long as until the next position in most cases, so that the map does not stop between two.
            let part = min(1, startedAt.duration(to: .now) / .seconds(1))
            // Before the last step, which then counts as the end of the move.
            if part == 1 { stop() }
            func between(_ start: Double, _ end: Double) -> Double { start + (end - start) * part }
            let center = MKMapPoint(x: between(from.x, to.x), y: between(from.y, to.y)).coordinate
            place(
                MKMapCamera(
                    lookingAtCenter: center, fromDistance: between(start.centerCoordinateDistance, end.centerCoordinateDistance),
                    pitch: between(start.pitch, end.pitch), heading: start.heading + turn * part),
                marginTop: between(startTop, marginTop))
        }
        link.requiresContinuousUpdates = true
        link.isEnabled = true
        walk = link
    }

    private func place(_ camera: MKMapCamera, marginTop: Double) {
        isMoving = true
        defer { isMoving = false }
        var margins = margins
        margins.top = marginTop
        if map.layoutMargins != margins { map.layoutMargins = margins }
        map.camera = camera
    }
}

extension MKMapCamera {
    /// The camera of a map changes with the map.
    fileprivate var copied: MKMapCamera { copy() as! MKMapCamera }

    fileprivate func isEqual(to other: MKMapCamera) -> Bool {
        let (here, there) = (centerCoordinate, other.centerCoordinate)
        return (here.latitude, here.longitude) == (there.latitude, there.longitude)
            && (heading, centerCoordinateDistance) == (other.heading, other.centerCoordinateDistance)
    }
}
