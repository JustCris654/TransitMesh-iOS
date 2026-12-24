import Domain
import Foundation

/// What to ask the backend, and how often.
public struct Needs: Hashable, Sendable {
    /// The rides whose news are wanted, as positions in the legs of `Guide.journey`: the one under way first. Empty: nothing
    /// more to ask.
    public var rides: [Int]
    /// When the traveller can be, or was, at the stop of the first one. `nil`: on board of it. No position is sent.
    public var readyAt: Date?
    /// Whether their other departures are wanted too: they are on the screen at the stop, and needed when a change is lost.
    public var asksAlternatives: Bool
    /// Seconds from one question to the next.
    public var interval: TimeInterval
    /// Of the rides, those whose whole line is not known yet: one trip to ask for each.
    public var lines: [RunID]
    public var search: JourneyRequest?
}

extension Guide {
    public var needs: Needs {
        let rides = phase == .done || isForgotten ? [] : journey.rides.filter { $0 >= leg }
        let next = isAboard ? arrival(of: leg) : rides.first.map { departure(of: $0) } ?? .distantFuture
        let toNext = seconds(until: next)
        let isWaiting = phase == .wait || phase == .board
        let isChangeInDoubt = change.map { $0.kind != .tight } ?? false
        let interval =
            if toNext > Settings.far || loss == .missed {
                Settings.refreshFar
            } else {
                !isAboard && toNext < Settings.soon ? Settings.refreshWaiting : Settings.refresh
            }
        let readyAt: Date? =
            if isAboard {
                nil
            } else if isWaiting {
                // Who waits was there since then: with the present time a late bus would be lost.
                atStopSince ?? now
            } else {
                now + walkLeft / pace
            }
        return Needs(
            rides: rides, readyAt: readyAt, asksAlternatives: isWaiting || isChangeInDoubt, interval: interval,
            lines: rides.filter { !tracks[$0].isWhole }.compactMap { journey.legs[$0].ride?.run }
                .filter { !otherVersions.contains($0) },
            search: search?.request)
    }
}
