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
    /// Of the vehicle that runs the trip. `nil`: its feed does not say where it is, or has not for minutes.
    private(set) var motion: VehicleMotion?
    private(set) var failure: BackendError?
    private(set) var attempt = 0
    var scroll = ScrollMemory<Int>()

    private let backend: BackendClient
    /// When the times of `trip` arrived: they can be older than the rest of it.
    @ObservationIgnored private var predictedAt = Date.distantPast
    @ObservationIgnored private var track: Track?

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
            var predictedAt = trip.receivedAt
            if trip.state == .timetable, let last = self.trip, last.state.isLive,
                Refresh.keeps(last.calls[0].departure, seenAt: self.predictedAt, now: trip.receivedAt)
            {
                // The run is not in the real-time data any more: see `KnownDepartures`.
                (trip.calls, trip.state, predictedAt) = (last.calls, last.state, self.predictedAt)
            }
            let stops = trip.calls.map(\.stop)
            let isKnownLine = trip.path == self.trip?.path && stops == self.trip?.calls.map(\.stop)
            let line = isKnownLine ? track : await Track.made(of: trip.path, stops: stops)
            // After the last wait, and before anything is written: a newer answer can be on the page by now.
            try Task.checkCancellation()
            self.predictedAt = predictedAt
            if !isKnownLine {
                track = line
                motion = motion.map { VehicleMotion($0.vehicle, of: trip, track: track) }
            }
            let isFirst = self.trip == nil
            if isFirst, let vehicle = reference.vehicle { motion = VehicleMotion(vehicle, of: trip, track: track) }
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

    /// The stops by their position, and the vehicle between two of them.
    var rows: [Int] {
        guard let content else { return [] }
        var rows = Array(content.rows.indices)
        if let next = content.next { rows.insert(content.vehicleRow, at: next) }
        return rows
    }

    // MARK: The vehicle

    var vehicles: [MapVehicle] {
        if let trip, let motion { [MapVehicle(line: trip.line, motion: motion)] } else { [] }
    }

    /// The trip does not wait for it, and shows by itself when nothing answers.
    func follow() async -> Duration? {
        guard let line = trip?.line.id, trip.map(isUnderWay) == true else { return .seconds(15) }
        let ofRun = (try? await backend.vehicles(of: line))?.filter { $0.run == reference.run } ?? []
        // As it is now: it can have other stops than before the question.
        guard !Task.isCancelled, let trip else { return nil }
        // A feed can give two vehicles to one run: the first that was seen stays, as long as it has new positions.
        let known = ofRun.first { $0.id == motion?.vehicle.id && $0.measuredAt > .now - Vehicle.doubtAge }
        if let vehicle = known ?? ofRun.max(by: { $0.measuredAt < $1.measuredAt }) {
            if motion == nil {
                motion = VehicleMotion(vehicle, of: trip, track: track)
            } else {
                motion?.take(vehicle, at: .now)
            }
            show()
        }
        // The feeds have a new position every 30 to 60 seconds: so it is known soon after.
        return .seconds(15)
    }

    /// Or about to leave, or late.
    private func isUnderWay(_ trip: Trip) -> Bool {
        let (start, end) = (trip.calls[0].departure.best.instant, trip.calls[trip.calls.count - 1].arrival.best.instant)
        return trip.state != .canceled && (start - 900...max(start, end) + 1800).contains(.now)
    }

    private func show() {
        if motion?.isLost(at: .now) == true { motion = nil }
        guard let trip else { return }
        var next = motion?.nextStop(at: .now)
        // It waits at its terminal: a little beyond the stop, or where a line that goes round comes back.
        if next != nil, trip.calls[0].departure.best.instant > .now { next = 0 }
        let new = TripContent(trip, predictedAt: predictedAt, boarding: reference.boarding, next: next, now: .now)
        if new != content { content = new }
    }
}
