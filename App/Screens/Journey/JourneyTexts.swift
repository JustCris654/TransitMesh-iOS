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
        var ride: Ride.ID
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
                    kind: .broken(ride: obstacle.ride), topic: .init(ride: ride.id, title: text),
                    detail: String(localized: "Il viaggio si interrompe a \(stop.name).")))
        }
        for leg in legs where leg.departure.best.instant > now {
            guard let ride = leg.ride, let platform = leg.from.newPlatform else { continue }
            warnings.append(
                JourneyWarning(
                    kind: .newPlatform, topic: .init(ride: ride.id, title: platform.text(of: ride.line)),
                    detail: String(localized: "\(ride.line.spokenName) delle \(leg.departure.best.clock)")))
        }
        return warnings
    }

    /// Without the position of the traveller, who sends it to somebody.
    func text(of route: Route, knownAt: Date?) -> String {
        let (start, end) = (route.origin?.nameInText ?? "", route.destination?.nameInText ?? "")
        var lines = [String(localized: "Viaggio per \(end)")]
        if let text = obstacleText() { lines.append(text) }
        lines.append("")
        var day: String?
        /// Under its day, when the time before it is of another one.
        func add(_ time: ServiceTime, _ place: String) {
            let own = time.instant.formatted(Date.FormatStyle(timeZone: time.timeZone).weekday(.wide).day().month(.wide))
            if own != day { lines.append(own) }
            day = own
            lines.append("\(time.clock) \(place)")
        }
        if !startsAtStop { add(departure, start) }
        for (index, leg) in legs.enumerated() {
            let vehicle: String
            switch leg.kind {
            case .walk:
                if leg.minutes > 0 {
                    let walk = String(localized: "\(Texts.duration(.seconds(leg.minutes * 60))) a piedi")
                    lines.append([walk, self.start(ofWalk: index)].compactMap(\.self).joined(separator: " "))
                }
                continue
            case .own(let ride):
                if let place = leg.from.isVehiclePlace ? leg.from.placeName : nil { add(leg.departure.best, place) }
                let way = String(localized: "\(Texts.duration(.seconds(leg.minutes * 60))) con \(ride.mode.nameInText)")
                lines.append(ride.mode == .car ? String(localized: "\(way), senza traffico") : way)
                if let place = leg.to.isVehiclePlace ? leg.to.placeName : nil { add(leg.arrival.best, place) }
                continue
            case .ride(let ride): vehicle = ride.name
            case .shared(let rental): vehicle = "\(rental.mode.sharedName), \(rental.systemName)"
            }
            add(leg.departure.best, leg.from.placeName ?? vehicle)
            if leg.from.placeName != nil { lines.append(vehicle) }
            if !leg.endsAtDestination { add(leg.arrival.best, leg.to.placeName ?? String(localized: "Lascia il mezzo")) }
        }
        if let arrival, !endsAtStop { add(arrival, end) }
        if let knownAt {
            // A clock and not an age: it is read later.
            lines += ["", String(localized: "Orari delle \(ServiceTime(instant: knownAt, offset: departure.offset).clock)")]
        }
        return lines.joined(separator: "\n")
    }

    /// "da Ferrovia "E"", for a walk that follows another one: nothing else names the stop between the two.
    func start(ofWalk index: Int) -> String? {
        index > 0 && legs[index - 1].mode == .walk ? String(localized: "da \(legs[index].from.name)") : nil
    }
}

nonisolated extension Leg {
    var isOnOwnVehicle: Bool { if case .own = kind { true } else { false } }

    /// Of the journey: a shared vehicle can be left there. Its name is the one of the route, the backend has none.
    var endsAtDestination: Bool { to.kind == .requested }
}

nonisolated extension LegEnd {
    /// `nil` in the street, where a shared vehicle is taken or left: only the vehicle is there. And where an own one is left
    /// without a parking place.
    var placeName: String? {
        switch kind {
        case .street: nil
        case .parking(let parking): name.isEmpty ? isWithoutParking ? nil : parking.kindText : name
        case .requested, .stop, .station: name
        }
    }

    /// Of an own vehicle at a stop where no parking place is known.
    var isWithoutParking: Bool { if case .parking(let parking) = kind { parking.kind == .noneKnown } else { false } }

    /// Where the own vehicle stands, or is left.
    var isVehiclePlace: Bool {
        switch kind {
        case .street, .parking: true
        case .requested, .stop, .station: false
        }
    }
}

nonisolated extension Mode {
    /// Of the traveller who writes: "la mia bici".
    fileprivate var nameInText: String {
        switch self {
        case .bicycle: String(localized: "la mia bici")
        case .scooter: String(localized: "il mio monopattino")
        default: String(localized: "la mia auto")
        }
    }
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

    /// "da Ferrovia "E"", when it does not leave from the stop of `leg`. For a train that is only another platform.
    func start(insteadOf leg: Leg) -> String? {
        if from.kind == leg.from.kind { return nil }
        if from.name != leg.from.name { return String(localized: "da \(from.name)") }
        return line.mode == .rail ? nil : String(localized: "da un'altra fermata")
    }
}

nonisolated extension LegEnd.Platform {
    /// "Nuovo binario: 4". Without a code the name tells it.
    func text(of line: Line) -> String {
        let name = code.map { line.mode == .rail ? $0 : "\(name) \($0)" } ?? name
        return line.mode == .rail ? String(localized: "Nuovo binario: \(name)") : String(localized: "Nuova fermata: \(name)")
    }
}
