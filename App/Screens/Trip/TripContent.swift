import Domain
import Foundation

/// What the trip page shows of a run at a given moment.
nonisolated struct TripContent: Hashable {
    struct Row: Hashable, Identifiable {
        /// The position: a stop can come twice.
        var id: Int
        var stop: Stop
        var clock: String
        /// Predicted or measured, and not too long ago.
        var isLive: Bool
        /// Only where it changes, and at the own stop: the same delay on every row is noise.
        var delay: Delay?
        /// The vehicle has left it. By its time only when nobody knows where the vehicle is.
        var isBehind: Bool
        /// And has stopped there.
        var isPassed: Bool
        var isCanceled: Bool
        /// Where the traveller gets on.
        var isOwn: Bool
        /// Of the own stop, and where the vehicle stops first on a new day. `nil` for today.
        var day: String?
        var spoken: String
    }

    var rows: [Row]
    /// The row that the vehicle comes to, or stands at. `nil`: it is not on the line of its run, or not known.
    var next: Int?
    /// The id of its row, among those of the stops.
    var vehicleRow: Int { rows.count }
    var isCanceled: Bool
    /// Nobody follows this run: all its times are of the timetable.
    var isTimetable: Bool
    /// The row to open the page at: one stop before the own one, else the vehicle, else one stop before the next one. `nil`
    /// for the top.
    var opening: Int?

    /// `predictedAt`: when the answer with these times arrived.
    init(_ trip: Trip, predictedAt: Date, boarding: TripReference.Boarding?, next: Int?, now: Date) {
        let own = trip.passage(boarding)
        let next = next.flatMap { trip.calls.indices.contains($0) ? $0 : nil }
        self.next = next
        isCanceled = trip.state == .canceled
        isTimetable = trip.state == .timetable
        var lastDelay: Delay?
        var last: ServiceTime?
        rows = trip.calls.enumerated().map { index, call in
            // Someone who gets on wants the departure, someone who gets off the arrival.
            let isArrival = index == trip.calls.count - 1 || own.map { index > $0 } == true
            let time = isArrival ? call.arrival : call.departure
            let isCanceled = call.state == .canceled || trip.state == .canceled
            let isBehind = next.map { index < $0 } ?? (trip.state != .canceled && time.best.instant < now)
            let isPassed = isBehind && !isCanceled
            let delay = isCanceled ? nil : Delay(time, state: call.state, seenAt: predictedAt, now: now)

            let before = index == own ? nil : last
            let isSkipped = call.state == .canceled
            let day =
                isSkipped && index != own
                ? nil : before.map { time.best.day(from: now, after: $0) } ?? time.best.day(from: now)
            if !isSkipped { last = time.best }
            var spoken = [call.stop.name]
            if index == own { spoken.append(String(localized: "la tua fermata")) }
            spoken.append([day, time.best.spokenClock].compactMap(\.self).joined(separator: " "))
            if isCanceled {
                spoken.append(String(localized: "non ferma qui"))
            } else if isPassed {
                spoken.append(String(localized: "già passata"))
            } else {
                spoken.append(delay?.spoken ?? String(localized: "da orario"))
            }
            let showsDelay = !isPassed && (index == own || delay != lastDelay)
            if !isPassed, !isCanceled { lastDelay = delay }
            return Row(
                id: index, stop: call.stop, clock: time.best.clock, isLive: delay?.isOld == false,
                delay: showsDelay ? delay : nil, isBehind: isBehind, isPassed: isPassed, isCanceled: isCanceled,
                isOwn: index == own,
                day: day, spoken: spoken.joined(separator: ", "))
        }
        opening = (own ?? next ?? rows.firstIndex { !$0.isPassed }).flatMap { $0 > 1 ? $0 - 1 : nil }
        if own == nil, next != nil, opening != nil { opening = rows.count }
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
