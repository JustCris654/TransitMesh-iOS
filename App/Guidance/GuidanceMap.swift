import Domain
import Foundation
import Guidance
import Observation
import UIKit

/// What the map shows of a guidance: in each phase what matters then, and the vehicle of the ride under way or of the next one.
@Observable
final class GuidanceMap {
    private(set) var focus: MapFocus?
    private(set) var vehicle: MapVehicle?

    /// What tells one view of the map from another. The guide changes each second, and most seconds change nothing here.
    private struct Scene: Equatable {
        var phase: Guide.Phase
        /// On board the one of the exit: where a train goes on as another ride nothing changes for the traveller.
        var leg: Int
        var isLost: Bool
        /// The map looks where a walk goes.
        var looksAhead: Bool
        /// Of the ride under way.
        var stopsLeft: Int?
        /// Where the vehicle is that comes to the stop.
        var coming: Coordinate?

        func isSameStep(as other: Scene) -> Bool {
            (phase, leg, isLost, looksAhead) == (other.phase, other.leg, other.isLost, other.looksAhead)
        }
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

    /// Another journey can be at the same step of its own.
    func beginAnew() { scene = nil }

    func show(_ guide: Guide) {
        follow(guide.journey.legs[guide.leg...].first { $0.ride != nil })

        var new = Scene(
            phase: guide.phase, leg: guide.exitLeg, isLost: guide.isLost,
            looksAhead: guide.phase == .walk && !guide.isLost && !UIAccessibility.isReduceMotionEnabled,
            stopsLeft: guide.stopsAhead?.stops.count, coming: guide.vehicle?.coordinate)
        // Maybe on board, maybe not: the map waits too.
        if new.phase == .board { new.phase = .wait }
        if new.phase == .done {
            // The map stays where it is, but there is no way ahead any more.
            if case .ahead = focus?.sight { focus?.sight = .traveller(isOnFoot: true) }
            return
        }
        let isSameStep = scene?.isSameStep(as: new) == true
        let ahead = MapFocus.Sight.ahead(course: guide.courseAhead?.rounded())
        if isSameStep, new.looksAhead {
            if focus?.sight != ahead { focus?.sight = ahead }
            return
        }
        if isSameStep, new.phase == .walk {
            // A new way to the same place moves nothing, until it or the traveller leaves what is shown.
            if case .area(let shown) = focus?.sight, !guide.isWayOnFoot(in: shown) {
                focus?.sight = .traveller(isOnFoot: true)
            }
            return
        }
        guard new != scene else { return }
        scene = new
        // Before leaving on foot nothing comes nearer by itself.
        if isSameStep, guide.journey.legs[guide.leg].mode == .walk { return }
        focus = MapFocus(number: (focus?.number ?? 0) + (isSameStep ? 0 : 1), sight: new.looksAhead ? ahead : guide.sight)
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
    /// Metres from the middle of an area. The map shows at least 200, and a dot at its edge is found by nobody.
    private static let inSight = 175.0
    /// Metres. From farther away only a line on a map of the region would be seen of the vehicle and the stop.
    private static let nearVehicle = 5000.0

    fileprivate var sight: MapFocus.Sight {
        (isLost ? nil : areaInSight).map(MapFocus.Sight.area) ?? .traveller(isOnFoot: !isAboard)
    }

    /// Back to a stop there is no path.
    private var wayOnFoot: [Coordinate] {
        let leg = journey.legs[leg]
        let way = leg.mode == .walk ? leg.path + [leg.to.coordinate] : [leg.from.coordinate]
        return way + [mark?.coordinate].compactMap(\.self)
    }

    fileprivate func isWayOnFoot(in shown: Area) -> Bool {
        wayOnFoot.allSatisfy { $0.distance(to: shown.center) <= Self.inSight }
    }

    /// `nil`: the traveller is what counts.
    private var areaInSight: Area? {
        let leg = journey.legs[leg]
        let here = mark?.coordinate
        switch phase {
        case .ready where leg.mode == .walk: return Area(around: leg.path + [leg.to.coordinate])
        case .walk:
            // A short way is whole, with the stop where it ends.
            return Area(around: wayOnFoot).flatMap { $0.diagonal <= Self.shortWay ? $0 : nil }
        case .ready, .wait, .board:
            let stop = leg.from.coordinate
            let vehicle = vehicle.map(\.coordinate).flatMap { $0.distance(to: stop) <= Self.nearVehicle ? $0 : nil }
            return Area(around: [stop, vehicle].compactMap(\.self))
        case .ride, .off:
            var rest = journey.legs[self.leg...exitLeg].flatMap(\.path)[...]
            if let here, let nearest = rest.indices.min(by: { rest[$0].distance(to: here) < rest[$1].distance(to: here) }) {
                rest = rest[nearest...]
            }
            // Who is about to get off looks for the way from there.
            let next = phase == .off && exitLeg + 1 < journey.legs.count ? journey.legs[exitLeg + 1] : nil
            let ends = [here, journey.legs[exitLeg].to.coordinate].compactMap(\.self)
            return Area(around: rest + (next?.mode == .walk ? next?.path ?? [] : []) + ends)
        case .done: return nil
        }
    }
}
