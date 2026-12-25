import Backend
import Domain
import Foundation
import Observation

/// What can be rented at one point of the map, as it stands now.
@Observable
final class SharedModel {
    /// As the map had it.
    private let opened: SharedSpot
    private(set) var spot: SharedSpot
    /// By their id. Empty until the first answer.
    private(set) var systems: [String: SharingSystem] = [:]
    private(set) var failure: BackendError?
    private(set) var attempt = 0
    let address: PointName

    private let backend: BackendClient

    init(spot: SharedSpot, services: AppServices) {
        opened = spot
        self.spot = spot
        backend = services.backend
        address = PointName(addresses: services.addresses)
    }

    /// Somebody has taken it, or the operator has.
    var isGone: Bool { spot.count == 0 }

    /// Of the oldest data that the page shows. The operators update them on their own, long before we ask.
    var updatedAt: Date {
        let ids = spot.stations.map(\.id.system) + spot.vehicles.map(\.rental.systemID)
        return ids.compactMap { systems[$0]?.updatedAt }.min() ?? spot.receivedAt
    }

    func retry() { attempt += 1 }

    func refresh() async -> Duration? {
        do {
            async let systems = backend.sharingSystems()
            var new = SharedSpot(receivedAt: .now)
            for station in opened.stations {
                if let station = try await backend.sharingStation(station.id, at: station.coordinate) {
                    new.stations.append(station)
                }
            }
            if let area = Area(around: opened.vehicles.map(\.coordinate)) {
                let near = try await backend.sharedVehicles(
                    in: Area(around: area.center, reach: area.diagonal / 2 + 100), modes: Set(Mode.shared))
                // Operators give a vehicle another id after each ride.
                let ids = Set(opened.vehicles.map(\.rental.vehicleID))
                new.vehicles = near.filter { ids.contains($0.rental.vehicleID) }
            }
            let known = try await systems
            try Task.checkCancellation()
            self.systems = Dictionary(known.map { ($0.id, $0) }) { first, _ in first }
            spot = new
            failure = nil
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
        }
        // The operators update their data every minute or two.
        return failure == nil ? .seconds(60) : Refresh.pause(after: failure)
    }
}
