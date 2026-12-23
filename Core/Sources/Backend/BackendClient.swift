import Domain
import Foundation

/// The questions that the app asks to the backend, in the types of `Domain`.
///
/// The only part of the app that knows the wire format. Every function throws a
/// `BackendError`, or a `CancellationError` when its task is cancelled.
public struct BackendClient: Sendable {
    public let server: URL
    let session: URLSession

    public init(server: URL, session: URLSession = .shared) {
        self.server = server
        self.session = session
    }

    /// What the server covers, and the sources of its data.
    public func coverage() async throws -> Coverage {
        throw BackendError.unsupported
    }

    /// The most important places of an area: those with rail first, then those with more lines.
    /// `limit` `nil`: all of them.
    public func places(in area: Area, limit: Int?) async throws -> [Place] {
        throw BackendError.unsupported
    }

    /// For each stop the place that holds it now, `nil` when the stop is gone. In the order of the request.
    public func places(holding stops: [StopID]) async throws -> [Place?] {
        throw BackendError.unsupported
    }

    /// Places by name or town, the best ones first.
    public func places(named text: String, near: Coordinate?, limit: Int) async throws -> [Place] {
        throw BackendError.unsupported
    }

    /// The next departures of a group of stops, from any feed. `start` `nil`: now.
    /// `perLine`: only the first ones for each stop, line and direction.
    public func departures(from stops: [StopID], start: Date?, window: Duration, perLine: Int?) async throws -> DepartureBoard {
        throw BackendError.unsupported
    }

    public func trip(_ run: RunID) async throws -> Trip {
        throw BackendError.unsupported
    }

    public func journeys(_ request: JourneyRequest) async throws -> JourneyPlan {
        throw BackendError.unsupported
    }

    public func vehicles(in area: Area) async throws -> [Vehicle] {
        throw BackendError.unsupported
    }

    public func vehicles(of line: LineID) async throws -> [Vehicle] {
        throw BackendError.unsupported
    }

    public func sharingSystems() async throws -> [SharingSystem] {
        throw BackendError.unsupported
    }

    public func sharedVehicles(in area: Area, modes: Set<Mode>) async throws -> [SharedVehicle] {
        throw BackendError.unsupported
    }

    public func sharingStations(in area: Area, modes: Set<Mode>) async throws -> [SharingStation] {
        throw BackendError.unsupported
    }
}
