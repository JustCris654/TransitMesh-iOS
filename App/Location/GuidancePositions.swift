import CoreLocation
import Domain
import Guidance

/// Every position that the phone measures, as exact as it can, for a guidance. `LocationService` has the last one, and only
/// after ten metres, for lists.
///
/// While the app is in front: iOS stops the positions with it, and gives them again when it comes back.
final class GuidancePositions: NSObject {
    private let manager = CLLocationManager()
    private let take: (Position) -> Void

    init(_ take: @escaping (Position) -> Void) {
        self.take = take
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
        manager.delegate = self
    }

    func stop() {
        manager.delegate = nil
        manager.stopUpdatingLocation()
    }
}

extension GuidancePositions: CLLocationManagerDelegate {
    /// Also at the start, and when the traveller allows again what they had taken away.
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        manager.startUpdatingLocation()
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
