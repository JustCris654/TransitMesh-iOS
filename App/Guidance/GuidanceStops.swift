import Domain
import Foundation
import Guidance

/// The stops of the ride under way that are left, as the page shows them.
nonisolated struct GuidanceStops: Equatable {
    struct Row: Equatable, Identifiable {
        /// Counted from the last one: the first ones go away.
        var id: Int
        var name: String
        var clock: String
        /// Only where they get off: on every row the same would be noise.
        var delay: Delay?
        var isLive: Bool
        var isPassed: Bool
        var isCanceled: Bool
        var isExit: Bool
        var line: Line
        var spoken: String
    }

    /// The first one is the one that the vehicle has left, the last one where they get off.
    var rows: [Row]
    /// The signal says where the vehicle is, and not the clock.
    var isSeen: Bool

    /// Those that are left out until the traveller wants them all: of a long ride only the next ones matter now. At least
    /// three, because what opens them is a row too.
    var hidden: Range<Int> { rows.count > 7 ? 4..<(rows.count - 1) : 0..<0 }
}

nonisolated extension GuidanceTexts {
    /// `nil` before and after a ride, and when they cannot get off where they wanted to.
    var stops: GuidanceStops? {
        guard !guide.isOver, guide.loss == nil, let stops = guide.stopsAhead?.stops else { return nil }
        return GuidanceStops(
            rows: stops.indices.compactMap { row(stops[$0], left: stops.count - 1 - $0) }, isSeen: guide.hasSignal)
    }

    private func row(_ stop: StopsAhead.Stop, left: Int) -> GuidanceStops.Row? {
        let leg = guide.journey.legs[stop.leg]
        guard let ride = leg.ride else { return nil }
        let isExit = left == 0
        // How late the vehicle is can be measured here, and is in the time.
        let time = RunTime(best: stop.time, scheduled: isExit ? leg.arrival.scheduled : nil)
        let delay = ride.delay(of: time, seenAt: ride.arrivalKnownAt, now: now)
        let isLive = delay?.isOld == false
        let state =
            stop.isSkipped
            ? String(localized: "non ferma qui")
            : stop.isPassed
                ? String(localized: "già passata")
                : isExit
                    ? delay?.spoken ?? String(localized: "da orario")
                    : isLive ? String(localized: "in tempo reale") : String(localized: "da orario")
        return .init(
            id: left, name: stop.name, clock: stop.time.clock, delay: isExit && !stop.isSkipped ? delay : nil,
            isLive: isLive, isPassed: stop.isPassed, isCanceled: stop.isSkipped, isExit: isExit, line: ride.line,
            spoken: [stop.name, isExit ? String(localized: "la tua fermata") : nil, stop.time.spokenClock, state]
                .compactMap(\.self).joined(separator: ", "))
    }
}
