import Domain
import Foundation

/// What to ask the backend, and how often. It changes only when something else is needed, not with the clock.
public struct Needs: Hashable, Sendable {
    /// The rides whose news are wanted, as positions in the legs of `Guide.journey`: the one under way first. Empty: nothing
    /// more to ask.
    public var rides: [Int]
    /// Whether their other departures are wanted too: they are on the screen at the stop, and needed when a change is lost.
    public var asksAlternatives: Bool
    /// Seconds from one question to the next.
    public var interval: TimeInterval
    /// Of the rides, those whose whole line is not known yet: one trip to ask for each.
    public var lines: [RunID]
    /// Nothing comes back for one that the backend does not answer: after a minute the guide asks for it anew, from where the
    /// traveller is then.
    public var search: JourneyRequest?
}

extension Guide {
    public var needs: Needs {
        let rides = isOver ? [] : journey.rides.filter { $0 >= leg }
        let next = isAboard ? arrival(of: leg) : rides.first.map { departure(of: $0) } ?? .distantFuture
        let toNext = seconds(until: next)
        let isChangeInDoubt = change.map { $0.kind != .tight } ?? false
        let interval =
            if toNext > Settings.far || loss == .missed {
                Settings.refreshFar
            } else {
                !isAboard && toNext < Settings.soon ? Settings.refreshWaiting : Settings.refresh
            }
        return Needs(
            rides: rides, asksAlternatives: isWaiting || isChangeInDoubt, interval: interval,
            lines: rides.filter { !tracks[$0].isWhole }.compactMap { journey.legs[$0].ride?.run }
                .filter { !otherVersions.contains($0) },
            search: search?.request)
    }

    /// When the traveller can be, or was, at the stop of the first of `Needs.rides`, for that question. `nil`: on board of it.
    /// No position is sent.
    public var readyAt: Date? {
        if isAboard { return nil }
        // Who waits was there since then: with the present time a late bus would be lost.
        return isWaiting ? atStopSince ?? now : now + walkLeft / pace
    }

    private var isWaiting: Bool { phase == .wait || phase == .board }
}
