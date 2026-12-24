import Foundation

/// Why a question to the backend has no answer. A cancelled question is a `CancellationError` instead.
public enum BackendError: Error, Hashable, Sendable {
    public enum End: Hashable, Sendable { case origin, destination }

    /// The phone has no network.
    case offline
    /// The server cannot be reached, stopped answering, or fails for now.
    case unreachable
    /// The server is loading its data: try again in a few seconds.
    case starting
    /// The timetables do not answer.
    case timetablesUnavailable
    /// Too far from any street that the server knows.
    case outsideCoverage(End?)
    /// No timetable for the chosen day. With the first day and the last one that have one, `YYYY-MM-DD`, when the server
    /// says them.
    case dateOutOfRange(ClosedRange<String>?)
    case notFound
    /// This server does not have this function.
    case unsupported
    /// The app asked something wrong, or got an answer that it does not understand. The text is for the logs.
    case broken(String)

    /// Whether the same question can succeed later.
    public var isTemporary: Bool {
        switch self {
        case .offline, .unreachable, .starting, .timetablesUnavailable: true
        case .outsideCoverage, .dateOutOfRange, .notFound, .unsupported, .broken: false
        }
    }
}
