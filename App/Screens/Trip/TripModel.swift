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
    private(set) var now = Date.now
    private(set) var attempt = 0
    var scrolled: Int?

    private let backend: BackendClient
    private var liveAt: Date?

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
            if trip.state.isLive {
                liveAt = trip.receivedAt
            } else if trip.state == .timetable, let last = self.trip, last.state.isLive, let liveAt,
                trip.receivedAt.timeIntervalSince(liveAt) < Refresh.liveLimit
            {
                // Around a departure the operators take the run out of their real-time data: see `LiveMemory`.
                trip = last
            }
            let isFirst = self.trip == nil
            self.trip = trip
            failure = nil
            let path = MapPath(id: 0, points: trip.path, style: .ride(trip.line.color), stops: trip.calls.map(\.stop.coordinate))
            if paths != [path] { paths = [path] }
            if isFirst { scrolled = TripContent(trip, boarding: reference.boarding, now: .now).opening }
            show()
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
        now = .now
        guard let trip else { return }
        let new = TripContent(trip, boarding: reference.boarding, now: now)
        if new != content { content = new }
    }
}
