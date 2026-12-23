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

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var listeners = 0
    @ObservationIgnored private var isActive = false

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

    /// Metres from the traveller. `nil` also when only a rough position is allowed: it is wrong by kilometres.
    func distance(to point: Coordinate) -> Double? {
        permission == .precise ? position?.coordinate.distance(to: point) : nil
    }

    /// Keeps `position` up to date as long as the calling task lives: made for `.task`.
    func keepUpdating() async {
        listeners += 1
        startOrStop()
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
        listeners -= 1
        startOrStop()
    }

    private func startOrStop() {
        if listeners > 0, isActive, permission.isGranted {
            manager.startUpdatingLocation()
        } else {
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
        if !permission.isGranted { position = nil }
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
    }
}
