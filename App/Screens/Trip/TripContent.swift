import Domain
import Foundation

/// What the trip page shows of a run at a given moment.
nonisolated struct TripContent: Hashable {
    struct Row: Hashable, Identifiable {
        /// The position: a stop can come twice.
        var id: Int
        var stop: Stop
        var clock: String
        /// Only where it changes, and at the own stop: the same delay on every row is noise.
        var delay: DepartureTime.Delay?
        var isPassed: Bool
        var isCanceled: Bool
        /// Where the traveller gets on.
        var isOwn: Bool
        var spoken: String
    }

    var rows: [Row]
    var isCanceled: Bool
    /// The row to open the page at: one stop before the own one, or before the next one. `nil` for the top.
    var opening: Int?

    init(_ trip: Trip, boarding: TripReference.Boarding?, now: Date) {
        let isOld = now.timeIntervalSince(trip.receivedAt) > Refresh.liveLimit
        let own = trip.passage(boarding)
        isCanceled = trip.state == .canceled
        var lastDelay: DepartureTime.Delay?
        rows = trip.calls.enumerated().map { index, call in
            // Someone who gets on wants the departure, someone who gets off the arrival.
            let isArrival = index == trip.calls.count - 1 || own.map { index > $0 } == true
            let (time, state) = call.state.shown(isArrival ? call.arrival : call.departure, isOld: isOld)
            let isCanceled = call.state == .canceled || trip.state == .canceled
            let isPassed = !isCanceled && time.best.instant < now
            let delay = state.isLive && !isCanceled ? DepartureTime.Delay(minutes: time.delayMinutes) : nil

            var spoken = [call.stop.name]
            if index == own { spoken.append(String(localized: "la tua fermata")) }
            spoken.append(time.best.spokenClock)
            if isCanceled {
                spoken.append(String(localized: "non ferma qui"))
            } else if isPassed {
                spoken.append(String(localized: "già passata"))
            } else if let delay {
                spoken.append(delay.spoken)
            }
            let showsDelay = !isPassed && (index == own || delay != lastDelay)
            if !isPassed, !isCanceled { lastDelay = delay }
            return Row(
                id: index, stop: call.stop, clock: time.best.clock, delay: showsDelay ? delay : nil, isPassed: isPassed,
                isCanceled: isCanceled,
                isOwn: index == own, spoken: spoken.joined(separator: ", "))
        }
        opening = (own ?? rows.firstIndex { !$0.isPassed }).flatMap { $0 > 1 ? $0 - 1 : nil }
    }
}

nonisolated extension Trip {
    /// The call where the traveller gets on: of the passages at that stop the one nearest to that time.
    fileprivate func passage(_ boarding: TripReference.Boarding?) -> Int? {
        guard let boarding else { return nil }
        func distance(_ call: Call) -> TimeInterval {
            abs((call.departure.scheduled ?? call.departure.best).instant.timeIntervalSince(boarding.time))
        }
        return calls.indices.filter { calls[$0].stop.id == boarding.stop }.min { distance(calls[$0]) < distance(calls[$1]) }
    }
}
