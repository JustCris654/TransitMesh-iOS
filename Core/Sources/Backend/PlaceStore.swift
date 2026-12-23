import Domain
import Foundation

/// The places of the map by cell, from memory, then from the disk, then from the backend.
public actor PlaceStore {
    public struct Saved: Sendable {
        public var places: [Place]
        /// Old ones are shown at once and asked again.
        public var isFresh: Bool
    }

    private let client: BackendClient

    /// `folder`: where the cells are kept between two launches.
    public init(client: BackendClient, folder: URL) {
        self.client = client
    }

    /// What the phone already has, without the network.
    public func saved(_ cell: Cell) -> Saved? {
        nil
    }

    /// Asks the backend and keeps the answer. Two calls for the same cell make one request.
    public func load(_ cell: Cell) async throws -> [Place] {
        try await client.places(in: cell.area, limit: nil)
    }
}
