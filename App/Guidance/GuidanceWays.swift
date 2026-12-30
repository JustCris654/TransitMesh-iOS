import Domain
import Foundation
import Guidance

/// The other journeys that the guide offers, as the page shows them.
nonisolated struct GuidanceWays: Equatable {
    struct Way: Equatable, Identifiable {
        /// For the choice.
        var journey: Journey
        var summary: JourneySummary
        /// Before anything else: nobody may get off for it.
        var staysAboard: String?
        /// The whole row in one sentence.
        var spoken: String
        /// What the page asks before it changes the journey.
        var question: String

        var id: Journey.ID { journey.id }
    }

    /// Without one of them the journey does not go on. Else they are only faster.
    var areNeeded: Bool
    var ways: [Way]
    /// When the server knew their times.
    var knownAt: Date?
    var isOld: Bool

    var title: String {
        areNeeded ? String(localized: "Scegli come proseguire:") : String(localized: "Arrivi prima così:")
    }

    /// For who does not see them come.
    var announcement: String { "\(title) \(String(localized: "\(ways.count) viaggi"))" }
}

nonisolated extension GuidanceTexts {
    /// `nil` when there is none.
    var ways: GuidanceWays? {
        guard !guide.isOver, let journeys = guide.proposals, !journeys.isEmpty else { return nil }
        let knownAt = journeys.flatMap(\.legs).compactMap(\.ride?.knownAt).min()
        return GuidanceWays(
            areNeeded: guide.isWayNeeded, ways: journeys.map(way), knownAt: knownAt,
            isOld: knownAt.map { now.timeIntervalSince($0) > Refresh.liveLimit } == true)
    }

    /// For the instruction: the rows stand far below it.
    var fasterWay: String? {
        guide.proposals?.compactMap(minutesSaved).max().map {
            String(localized: "Puoi arrivare \(duration($0)) prima con un altro viaggio.")
        }
    }

    /// `nil` when any journey will do.
    private func minutesSaved(by journey: Journey) -> Int? {
        guide.isWayNeeded ? nil : journey.leaving(at: now).arrival.map { guide.arrival(at: nil).minutes(from: $0) }
    }

    private func way(_ journey: Journey) -> GuidanceWays.Way {
        let shown = journey.leaving(at: now)
        var summary = JourneySummary(shown, label: nil, hasLeft: false, now: now)
        let earlier = minutesSaved(by: journey)
        summary.label = earlier.map { String(localized: "\(Texts.duration(.seconds($0 * 60))) prima") }
        let spokenEarlier = earlier.map { String(localized: "Arrivi \(Texts.spokenDuration(minutes: $0)) prima") }
        let stay = guide.exit(for: journey).map { String(localized: "Resta a bordo e scendi a \($0.name)") }
        let arrival = shown.arrival.map { String(localized: "arrivi \($0.moment(from: now))").asSentence }
        return .init(
            journey: journey, summary: summary, staysAboard: stay,
            spoken: [spokenEarlier, stay, summary.spoken].compactMap(\.self).joined(separator: ". "),
            question: sentences([
                stay ?? start(of: shown), [arrival, summary.label].compactMap(\.self).joined(separator: ", "),
            ]) ?? "")
    }

    /// "Linea 4L verso Venezia alle 17:05, da Corso del Popolo".
    private func start(of journey: Journey) -> String {
        guard let leg = journey.legs.first(where: { $0.ride != nil }), let ride = leg.ride else {
            return String(localized: "Tutto a piedi")
        }
        return String(localized: "\(ride.name) \(at(leg.departure.best)), da \(leg.from.name)")
    }
}

nonisolated extension Journey {
    /// For who sets out now: the answer of the server can be some minutes old.
    fileprivate func leaving(at now: Date) -> Journey {
        if let moved = moved(to: now) { return moved }
        var journey = self
        let start = journey.legs[0].departure.best.instant
        journey.legs[0].departure.best.instant = max(start, min(now, journey.legs[0].arrival.best.instant))
        return journey
    }
}
