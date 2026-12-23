import Backend
import Domain
import Foundation
import Observation

@Observable
final class TripModel {
    let reference: TripReference
    private(set) var trip: Trip?
    private(set) var content: TripContent?
    private(set) var paths: [MapPath] = []
    private(set) var failure: BackendError?
    private(set) var attempt = 0
    var scroll = ScrollMemory<Int>()

    private let backend: BackendClient
    /// When the times of `trip` arrived: they can be older than the rest of it.
    @ObservationIgnored private var predictedAt = Date.distantPast

    init(trip: TripReference, backend: BackendClient) {
        reference = trip
        self.backend = backend
    }

    func retry() {
        attempt += 1
    }

    func refresh() async -> Duration? {
        do {
            var trip = try await backend.trip(reference.run)
            try Task.checkCancellation()
            if trip.state == .timetable, let last = self.trip, last.state.isLive,
                Refresh.keeps(last.calls[0].departure, seenAt: predictedAt, now: trip.receivedAt)
            {
                // The run is not in the real-time data any more: see `KnownDepartures`.
                (trip.calls, trip.state) = (last.calls, last.state)
            } else {
                predictedAt = trip.receivedAt
            }
            let isFirst = self.trip == nil
            self.trip = trip
            failure = nil
            let path = MapPath(id: 0, points: trip.path, style: .ride(trip.line.color), stops: trip.calls.map(\.stop.coordinate))
            if paths != [path] { paths = [path] }
            show()
            if isFirst { scroll = ScrollMemory(opensAt: content?.opening) }
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
        }
        return Refresh.pause(after: failure)
    }

    func tick() -> Duration {
        show()
        return .seconds(5)
    }

    private func show() {
        guard let trip else { return }
        let new = TripContent(trip, predictedAt: predictedAt, boarding: reference.boarding, now: .now)
        if new != content { content = new }
    }
}
