import CoreLocation
import Domain
import Observation
import UIKit

/// Where the traveller is. The only code that touches Core Location.
@Observable
final class LocationService: NSObject {
    enum Permission {
        case notAsked, denied, approximate, precise

        var isGranted: Bool { self == .approximate || self == .precise }
    }

    struct Position: Hashable, Sendable {
        var coordinate: Coordinate
        /// Metres: the traveller is somewhere in this radius.
        var accuracy: Double
        var measuredAt: Date
    }

    private(set) var permission = Permission.notAsked
    /// The last known one: look at its age.
    private(set) var position: Position?
    /// Nobody listened for a while and there is no new position yet: the traveller can be somewhere else than `position`.
    private(set) var isPositionOld = false {
        // The first one after a start can be an old one of the system, and who stands still would get no other.
        didSet { manager.distanceFilter = isPositionOld ? kCLDistanceFilterNone : 10 }
    }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var listeners = 0
    @ObservationIgnored private var isActive = false
    @ObservationIgnored private var stoppedAt: Date?

    override init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 10
        manager.delegate = self
        readPermission()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(
            self, selector: #selector(resignsActive), name: UIApplication.willResignActiveNotification, object: nil)
    }

    /// Asks for the permission. Only after a tap that explains why.
    func request() {
        manager.requestWhenInUseAuthorization()
    }

    /// Asks for the exact position, until the app is closed. Only after a tap.
    func requestExact() {
        manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Nearby")
    }

    /// Asks for what a guidance needs, the exact position, and waits for the answer. Only after a tap that explains why.
    @discardableResult func requestForGuidance() async -> Permission {
        if permission == .notAsked { request() }
        while permission == .notAsked, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        if permission == .approximate {
            try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Guidance")
            readPermission()
        }
        return permission
    }

    /// Metres from the traveller. `nil` also when it could be wrong by kilometres: only a rough position is allowed, or it
    /// is an old one.
    func distance(to point: Coordinate) -> Double? {
        permission == .precise && !isPositionOld ? position?.coordinate.distance(to: point) : nil
    }

    /// Keeps `position` up to date as long as the calling task lives: made for `.task`.
    func keepUpdating() async {
        listeners += 1
        startOrStop()
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
        listeners -= 1
        startOrStop()
    }

    /// Where the traveller is now, for a search. When nothing new comes in five seconds, the last one of ten minutes:
    /// indoors it is better than none, but say its age. `nil`: not found in ten seconds, or not allowed.
    ///
    /// An approximate one is measured a few times in an hour, so the last one serves for longer, and without the wait.
    func current() async -> Position? {
        let start = Date.now
        func known(for age: TimeInterval) -> Position? {
            position.flatMap { start.timeIntervalSince($0.measuredAt) < age ? $0 : nil }
        }
        if let fresh = known(for: 30) { return fresh }
        // For someone who listens already and stands still nothing new comes: a new start measures again.
        manager.stopUpdatingLocation()
        listeners += 1
        startOrStop()
        defer {
            listeners -= 1
            startOrStop()
        }
        while !Task.isCancelled, permission.isGranted {
            let (waited, isApproximate) = (-start.timeIntervalSinceNow, permission == .approximate)
            // The first position can be a rough one.
            if let fresh = known(for: 30), fresh.accuracy <= 100 || isApproximate || waited > 2 { return fresh }
            // Looked at only now: after a launch it is the one that the system has just given.
            if waited > (isApproximate ? 1 : 5), let last = known(for: isApproximate ? 1800 : 600) { return last }
            if waited > 10 { return nil }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }

    private func startOrStop() {
        if listeners > 0, isActive, permission.isGranted {
            // Not for a rough one, which is measured a few times in an hour.
            if position != nil, permission == .precise, let stoppedAt, stoppedAt.timeIntervalSinceNow < -60 {
                isPositionOld = true
            }
            stoppedAt = nil
            manager.startUpdatingLocation()
        } else {
            stoppedAt = stoppedAt ?? .now
            manager.stopUpdatingLocation()
        }
    }

    private func readPermission() {
        permission =
            switch manager.authorizationStatus {
            case .notDetermined: .notAsked
            case .authorizedWhenInUse, .authorizedAlways:
                manager.accuracyAuthorization == .fullAccuracy ? .precise : .approximate
            default: .denied
            }
        if !permission.isGranted { (position, isPositionOld) = (nil, false) }
    }

    @objc private func becameActive() {
        isActive = true
        startOrStop()
    }

    @objc private func resignsActive() {
        isActive = false
        startOrStop()
    }
}

extension LocationService: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        readPermission()
        startOrStop()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last, last.horizontalAccuracy >= 0 else { return }
        position = Position(
            coordinate: Coordinate(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude),
            accuracy: last.horizontalAccuracy, measuredAt: last.timestamp)
        if isPositionOld, last.timestamp.timeIntervalSinceNow > -60 { isPositionOld = false }
    }
}
