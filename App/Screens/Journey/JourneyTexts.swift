import Domain
import Foundation

/// What nobody who follows a journey may miss. At the top of the page, and said by VoiceOver once.
nonisolated struct JourneyWarning: Hashable {
    enum Kind: Hashable {
        /// `ride`: its position in the journey.
        case broken(ride: Int)
        case newPlatform
    }

    /// The same news while its times change.
    struct Topic: Hashable {
        var run: RunID
        var title: String
    }

    var kind: Kind
    var topic: Topic
    var detail: String

    var spoken: String { "\(topic.title). \(detail)" }
}

nonisolated extension Journey {
    func warnings(at now: Date) -> [JourneyWarning] {
        var warnings: [JourneyWarning] = []
        if let obstacle, let text = obstacleText(), let ride = legs[obstacle.ride].ride {
            let leg = legs[obstacle.ride]
            let stop = obstacle.reason == .endSkipped ? leg.to : leg.from
            warnings.append(
                JourneyWarning(
                    kind: .broken(ride: obstacle.ride), topic: .init(run: ride.run, title: text),
                    detail: String(localized: "Il viaggio si interrompe a \(stop.name).")))
        }
        for leg in legs where leg.departure.best.instant > now {
            guard let ride = leg.ride, let platform = leg.from.newPlatform else { continue }
            warnings.append(
                JourneyWarning(
                    kind: .newPlatform, topic: .init(run: ride.run, title: platform.text(of: ride.line)),
                    detail: String(localized: "\(ride.line.spokenName) delle \(leg.departure.best.clock)")))
        }
        return warnings
    }

    /// Without the position of the traveller, who sends it to somebody.
    func text(of route: Route, knownAt: Date?) -> String {
        let (start, end) = (route.origin?.nameInText ?? "", route.destination?.nameInText ?? "")
        let day = departure.instant.formatted(
            Date.FormatStyle(timeZone: departure.timeZone).weekday(.wide).day().month(.wide))
        var lines = [String(localized: "Viaggio per \(end)"), day]
        if let text = obstacleText() { lines.append(text) }
        lines += ["", "\(departure.clock) \(start)"]
        for leg in legs {
            let vehicle: String
            switch leg.kind {
            case .walk:
                if leg.minutes > 0 {
                    lines.append(String(localized: "\(Texts.duration(.seconds(leg.minutes * 60))) a piedi"))
                }
                continue
            case .ride(let ride): vehicle = ride.name
            case .shared(let rental): vehicle = "\(rental.mode.sharedName), \(rental.systemName)"
            }
            lines += ["\(leg.departure.best.clock) \(leg.from.name)", vehicle]
            if !leg.endsAtDestination { lines.append("\(leg.arrival.best.clock) \(leg.to.name)") }
        }
        if let arrival { lines.append("\(arrival.clock) \(end)") }
        if let knownAt {
            // A clock and not an age: it is read later.
            lines += ["", String(localized: "Orari delle \(ServiceTime(instant: knownAt, offset: departure.offset).clock)")]
        }
        return lines.joined(separator: "\n")
    }
}

nonisolated extension Leg {
    /// Of the journey: a shared vehicle can be left there. Its name is the one of the route, the backend has none.
    var endsAtDestination: Bool { to.kind == .requested }
}

nonisolated extension Route.End {
    /// Inside a sentence: "per la mia posizione". The own position is never an address.
    var nameInText: String {
        switch self {
        case .ownPosition: String(localized: "la mia posizione")
        case .chosen(.point(_, let address?)): String(localized: "un punto vicino a \(address.name)")
        case .chosen(let end): end.name ?? String(localized: "un punto sulla mappa")
        }
    }
}

nonisolated extension Ride {
    /// "verso Venezia".
    var direction: String? { headsign.map { String(localized: "verso \($0)") } }

    /// "Treno RV 3571 verso Venezia".
    var name: String { [line.spokenName, trainNumber, direction].compactMap(\.self).joined(separator: " ") }
}

nonisolated extension Ride.Alternative {
    var direction: String? { headsign.map { String(localized: "verso \($0)") } }
    var name: String { [line.spokenName, trainNumber, direction].compactMap(\.self).joined(separator: " ") }
}

nonisolated extension LegEnd.Platform {
    /// "Nuovo binario: 4". Without a code the name tells it.
    func text(of line: Line) -> String {
        let name = code.map { line.mode == .rail ? $0 : "\(name) \($0)" } ?? name
        return line.mode == .rail ? String(localized: "Nuovo binario: \(name)") : String(localized: "Nuova fermata: \(name)")
    }
}
