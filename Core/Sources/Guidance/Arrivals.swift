import Domain
import Foundation

// When the traveller arrives: at the end of the journey, and where they get off the vehicle under way.

extension Guide {
    /// Another arrival than the one last told. Only one of the two is said: that of the journey, when it is another one too.
    mutating func followArrivals() {
        let isOnPlan = loss == nil && !isRestLost
        let end = isOnPlan ? journey.rides.last { $0 >= leg } : nil
        let exit = isAboard && loss == nil ? exitLeg : nil
        if !isAboard { toldExit = nil }
        let isNewEnd = isNews(end, against: \.toldEnd, .newEnd)
        let isNewExit = isNews(exit == end ? nil : exit, against: \.toldExit, .newExit)
        let isSaid = outbox.contains(where: \.isAboutTimes)
        guard isSaid || isNewEnd || isNewExit else { return }
        if let end { toldEnd = due(end) }
        if let exit { toldExit = due(exit) }
        if isSaid { return }
        let stop = isNewEnd ? nil : journey.legs[exitLeg].to
        say(.newArrival(arrival(at: stop), at: stop))
    }

    private mutating func isNews(_ ride: Int?, against told: WritableKeyPath<Guide, Date?>, _ condition: Condition) -> Bool {
        // About to get off, the stop is what counts, and who has just done it stands there as a late vehicle does.
        guard let ride, phase != .off else { return holds(condition, false, for: 0) }
        let time = due(ride)
        // The timetable alone is no news.
        let old = isMeasured(ride) || journey.legs[ride].ride?.state == .live ? self[keyPath: told] ?? time : time
        self[keyPath: told] = old
        return holds(condition, abs(time.timeIntervalSince(old)) >= Settings.delay, for: Settings.newArrivalTime)
    }

    /// The position of the traveller is that of the vehicle.
    private func isMeasured(_ ride: Int) -> Bool { isAboard && ride == leg }

    /// Not `arrival(of:)`, which counts a delay only from two minutes on: from there and back to it are no four.
    private func due(_ ride: Int) -> Date {
        journey.legs[ride].arrival.best.instant + (isMeasured(ride) ? progress.lag : 0)
    }
}

extension Message {
    /// Another arrival follows from it, or it says that nobody knows it any more.
    fileprivate var isAboutTimes: Bool {
        switch self {
        case .delay, .givenUp, .restored, .exitSkipped: true
        default: false
        }
    }
}
