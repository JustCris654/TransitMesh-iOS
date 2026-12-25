import CoreLocation
import Domain
import Guidance

/// Every position that the phone measures, as exact as it can, for a guidance, also with the screen locked.
/// `LocationService` has the last one, and only after ten metres, for lists.
///
/// The location manager keeps the app awake, also while no position comes. Only `liveUpdates` brings it back after the system
/// has stopped it, and the session makes both sure: see `docs/research/live-guidance-ios.md`.
final class GuidancePositions: NSObject {
    private let manager = CLLocationManager()
    private let take: (Position) -> Void
    /// While the position is allowed.
    private var background: (session: CLBackgroundActivitySession, revival: Task<Void, any Error>)?

    init(_ take: @escaping (Position) -> Void) {
        self.take = take
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyBest
        // With a filter iOS may suspend the app.
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
        // A pause would last until the next launch.
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.delegate = self
        // Not with the first call of the delegate: after a start by the system what is not taken up at once ends.
        startOrStop()
    }

    func stop() {
        manager.delegate = nil
        rest()
    }

    private func startOrStop() {
        guard [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return rest() }
        guard background == nil else { return }
        // Its positions are not used.
        let revival = Task { for try await _ in CLLocationUpdate.liveUpdates(.otherNavigation) {} }
        background = (CLBackgroundActivitySession(), revival)
        manager.startUpdatingLocation()
    }

    private func rest() {
        manager.stopUpdatingLocation()
        background?.revival.cancel()
        background?.session.invalidate()
        background = nil
    }
}

extension GuidancePositions: CLLocationManagerDelegate {
    /// Also at the start, and when the traveller allows again what they had taken away.
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        startOrStop()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations where location.horizontalAccuracy >= 0 {
            take(
                Position(
                    coordinate: Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude),
                    accuracy: location.horizontalAccuracy, measuredAt: location.timestamp))
        }
    }
}
