import Domain
import Foundation
import Guidance
import Observation

/// What the map shows of a guidance: in each phase what matters then, and the vehicle of the ride under way or of the next one.
@Observable
final class GuidanceMap {
    private(set) var focus: MapFocus?
    private(set) var vehicle: MapVehicle?

    /// What tells one view of the map from another. The guide changes each second, and most seconds change nothing here.
    private struct Scene: Equatable {
        var phase: Guide.Phase
        var leg: Int
        var isLost: Bool
        /// Of the ride under way.
        var stopsLeft: Int?
        /// Where the vehicle is that comes to the stop.
        var coming: Coordinate?

        func isSameStep(as other: Scene) -> Bool { (phase, leg, isLost) == (other.phase, other.leg, other.isLost) }
    }

    private struct Seen: Equatable {
        var ride: Ride.ID
        var vehicle: Vehicle?
        /// From then on it is on the line of the ride.
        var isGone: Bool
    }

    @ObservationIgnored private var scene: Scene?
    @ObservationIgnored private var seen: Seen?
    @ObservationIgnored private var following: Task<Void, Never>?

    func show(_ guide: Guide) {
        follow(guide.journey.legs[guide.leg...].first { $0.ride != nil })

        var new = Scene(
            phase: guide.phase, leg: guide.leg, isLost: guide.loss != nil, stopsLeft: guide.stopsAhead?.stops.count,
            coming: guide.vehicle?.coordinate)
        // Maybe on board, maybe not: the map waits too.
        if new.phase == .board { new.phase = .wait }
        guard new != scene, new.phase != .done else { return }
        let isSameStep = scene?.isSameStep(as: new) == true
        scene = new
        // On foot nothing comes nearer by itself, and a new way to the same place moves nothing.
        if isSameStep, new.phase == .walk || guide.journey.legs[guide.leg].mode == .walk { return }
        focus = MapFocus(number: (focus?.number ?? 0) + (isSameStep ? 0 : 1), sight: guide.sight)
    }

    private func follow(_ leg: Leg?) {
        let new = leg?.ride.map { Seen(ride: $0.id, vehicle: $0.refusal == nil ? $0.vehicle : nil, isGone: $0.isGone) }
        guard new != seen else { return }
        let isSameRide = new?.ride == seen?.ride
        seen = new
        // One answer after the other.
        following = Task { [following] in
            await following?.value
            guard let leg, let line = leg.ride?.line, new?.vehicle != nil else { return vehicle = nil }
            vehicle = await leg.motion(after: isSameRide ? vehicle?.motion : nil, at: .now).map {
                MapVehicle(line: line, motion: $0)
            }
        }
    }
}

extension Guide {
    /// Metres from corner to corner. All of it is seen without losing the names of the streets.
    private static let shortWay = 250.0
    /// Metres. From farther away only a line on a map of the region would be seen of the vehicle and the stop.
    private static let nearVehicle = 5000.0

    fileprivate var sight: MapFocus.Sight {
        (loss == nil ? areaInSight : nil).map(MapFocus.Sight.area) ?? .traveller(isOnFoot: !isAboard)
    }

    /// `nil`: the traveller is what counts.
    private var areaInSight: Area? {
        let leg = journey.legs[leg]
        let here = mark?.coordinate
        switch phase {
        case .ready where leg.mode == .walk: return Area(around: leg.path + [leg.to.coordinate])
        case .walk:
            // A short way is whole, with the stop where it ends. Back to a stop there is no path.
            let way = leg.mode == .walk ? leg.path + [leg.to.coordinate] : [leg.from.coordinate]
            return Area(around: way + [here].compactMap(\.self)).flatMap { $0.diagonal <= Self.shortWay ? $0 : nil }
        case .ready, .wait, .board:
            let stop = leg.from.coordinate
            let vehicle = vehicle.map(\.coordinate).flatMap { $0.distance(to: stop) <= Self.nearVehicle ? $0 : nil }
            return Area(around: [stop, vehicle].compactMap(\.self))
        case .ride, .off:
            var rest = leg.path[...]
            if let here, let nearest = rest.indices.min(by: { rest[$0].distance(to: here) < rest[$1].distance(to: here) }) {
                rest = rest[nearest...]
            }
            // Who is about to get off looks for the way from there.
            let next = phase == .off && self.leg + 1 < journey.legs.count ? journey.legs[self.leg + 1] : nil
            return Area(
                around: rest + (next?.mode == .walk ? next?.path ?? [] : []) + [here, leg.to.coordinate].compactMap(\.self))
        case .done: return nil
        }
    }
}
