import Backend
import Domain
import Observation

/// A point of the map with the name of the address next to it.
@Observable
final class PointName {
    /// `nil` while the name is on its way, but not for long: the point is useful without it.
    private(set) var end: JourneyEnd?

    private let addresses: AddressClient

    init(addresses: AddressClient) {
        self.addresses = addresses
    }

    func find(at point: Coordinate) async {
        guard end?.coordinate != point else { return }
        end = nil
        let limit = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { end = .point(point, near: nil) }
        }
        defer { limit.cancel() }
        let address = try? await addresses.address(at: point)
        if !Task.isCancelled { end = .point(point, near: address) }
    }
}
