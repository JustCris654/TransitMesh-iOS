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

    /// Whether the map opens where the traveller left it.
    let isRestored: Bool

    init(map: ContainedMap) {
        self.map = map
        let saved = UserDefaults.standard.data(forKey: Self.savedKey).flatMap { try? JSONDecoder().decode(Area.self, from: $0) }
        isRestored = saved != nil
        target = .area((saved ?? Self.italy).mapRect)
    }

    /// The part of the map that nothing covers. `nil` when the panel leaves too little to look at.
    var freeRect: MKMapRect? {
        let free = map.bounds.inset(by: map.layoutMargins)
        return free.width >= 120 && free.height >= 120 ? map.mapRect(of: free) : nil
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

    /// Brings the map to the traveller, close enough to read the names around, and lets it follow. From far away the
    /// first call only comes near: to be called again at the end of that move.
    func follow(_ position: Coordinate) {
        guard map.zoom > Self.streetZoom - 0.01 else {
            show(.point(position))
            return
        }
        farthest = map.camera.centerCoordinateDistance
        map.setUserTrackingMode(.follow, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    /// MapKit follows at a zoom of its own, about 14, until two fingers choose another one. This keeps it from moving away.
    private var farthest: CLLocationDistance? {
        didSet { map.cameraZoomRange = farthest.flatMap { MKMapView.CameraZoomRange(maxCenterCoordinateDistance: $0) } }
    }

    /// The traveller chooses the zoom, or the map no longer follows.
    func freeZoom() {
        if farthest != nil { farthest = nil }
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

    private func move(to new: Target) {
        target = new
        isAsked = true
        isTargetOld = false
        freeZoom()
        moveToTarget(animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func containerChanged() {
        guard map.bounds.size != size else { return }
        // At the same zoom a lower map is seen from less far.
        if let farthest { self.farthest = farthest * map.bounds.height / size.height }
        size = map.bounds.size
        resizedAt = .now
        isTargetOld = false
        if map.userTrackingMode == .none { moveToTarget(animated: false) }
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
    private var isResizing: Bool {
        map.bounds.size != size || resizedAt.duration(to: .now) < .seconds(1)
    }

    /// To be called when MapKit starts a move. `true` when it comes from the traveller, or follows them: neither we nor
    /// a new size asked for it.
    func moveStarts() -> Bool {
        guard !isMoving, !isResizing else { return false }
        isTargetOld = true
        isAsked = false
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
        if isTargetOld, let freeRect { target = .area(freeRect) }
    }

    /// For the next launch.
    func save(_ rect: MKMapRect) {
        if let area = try? JSONEncoder().encode(Area(rect)) { UserDefaults.standard.set(area, forKey: Self.savedKey) }
    }

    private func moveToTarget(animated: Bool) {
        let free = map.bounds.inset(by: map.layoutMargins)
        guard free.width >= 120, free.height >= 120 else { return }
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
