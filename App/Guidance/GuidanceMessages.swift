import Domain
import Foundation
import Guidance

/// What the guide says by itself, as it stands on the lock screen.
nonisolated struct MessageWords: Hashable {
    /// A whole instruction: it can be all that is read, and Siri says it first. The lock screen cuts it after some 35 letters,
    /// so what matters stands at its beginning, and the name of a stop in the body, which has several lines.
    var title: String
    var body: String?

    var whole: String { [title.asWholeSentence, body].compactMap(\.self).joined(separator: " ") }
}

nonisolated extension GuidanceTexts {
    /// `nil`: the instruction says it, or a line under it, for as long as it is true.
    func words(of message: Message) -> MessageWords? {
        switch message {
        case .leaveNow(let ride):
            .init(
                title: String(localized: "Parti ora per \(ride.vehicle.the)"),
                body: sentences([String(localized: "Passa \(at(ride.departure))")] + walkToLeave))
        case .arriving(let ride) where isKnown(ride):
            .init(title: String(localized: "\(ride.vehicle.the.asSentence) sta arrivando"), body: exitOfRide)
        case .arriving(let ride):
            .init(
                // The time first: the lock screen would cut it behind the name of a regional train.
                title: ride.vehicle.isFeminine
                    ? String(localized: "\(at(ride.departure).asSentence) è prevista \(ride.vehicle.the)")
                    : String(localized: "\(at(ride.departure).asSentence) è previsto \(ride.vehicle.the)"),
                body: sentences([String(localized: "Da orario: può essere in ritardo"), exitOfRide]))
        case .nextOff(let exit, isSure: true), .lastStop(let exit, isSure: true):
            .init(
                title: exit.stopsLeft > 1
                    ? String(localized: "Scendi tra \(exit.stopsLeft) fermate") : String(localized: "Scendi alla prossima"),
                body: sentences([name(exit.stop, isStation: isStation(at: guide.leg)).asSentence, afterRide]))
        case .nextOff(let exit, isSure: false), .lastStop(let exit, isSure: false):
            .init(
                title: String(localized: "Preparati a scendere"),
                body: exit.stopsLeft > 1
                    ? String(localized: "Dovrebbe essere tra \(exit.stopsLeft) fermate: \(exit.stop.name). Controlla il nome.")
                    : String(localized: "Dovrebbe essere la prossima: \(exit.stop.name). Controlla il nome."))
        case .passed(let next):
            .init(
                title: String(localized: "Hai passato la tua fermata"),
                body: next.map { String(localized: "Scendi a \($0).") } ?? String(localized: "Scendi alla prossima."))
        case .exitSkipped(let stop, let instead):
            .init(
                title: String(localized: "Il mezzo salta la tua fermata"),
                body: sentences([text(skipped: stop), instead.map { String(localized: "Scendi a \($0)") } ?? choice]))
        case .givenUp(let ride, let reason, let next) where reason == .startSkipped || reason == .endSkipped:
            .init(
                title: String(localized: "\(ride.vehicle.the.asSentence) salta la fermata"),
                body: sentences([text(ride, reason), next.map { text(next: $0, of: ride) } ?? choice]))
        case .givenUp(let ride, let reason, let next):
            .init(title: text(ride, reason), body: next.map { text(next: $0, of: ride) } ?? choice)
        case .restored(let ride):
            .init(
                title: String(localized: "Puoi prendere \(ride.vehicle.the)"),
                // Of one that was canceled, of one that left out a stop, and of one for which they were too late.
                body: String(localized: "Il problema di prima è risolto: passa \(at(ride.departure))."))
        case .offRoute:
            .init(
                title: String(localized: "Non sei più sul percorso previsto"),
                body: String(localized: "Apri la guida per cercare da qui."))
        case .delay(let ride):
            .init(title: String(localized: "\(ride.vehicle.the.asSentence) ora passa \(at(ride.departure))"))
        case .newArrival(let time, let stop?):
            .init(title: String(localized: "Ora arrivi a \(stop.name) \(at(time))"))
        case .newArrival(let time, nil):
            .init(title: String(localized: "Ora arrivi \(time.moment(from: now, isSpoken: isSpoken))"))
        case .stayOn(let stop): .init(title: String(localized: "Resta a bordo: il treno prosegue per \(stop.name)"))
        case .rerouted(let isBehind):
            .init(
                title: isBehind
                    ? String(localized: "Nuovo percorso: torna indietro") : String(localized: "Nuovo percorso a piedi"))
        case .lateRisk, .changeRisk, .turn, .atStop, .boarded, .offHere, .arrived: nil
        }
    }

    /// The same, with the time that the page has now: the guide tells another one only when it is some minutes later.
    func current(_ message: Message) -> Message {
        func departure(_ ride: NamedRide) -> ServiceTime { guide.journey.legs[ride.leg].departure.best }
        switch message {
        case .delay(var ride):
            ride.departure = departure(ride)
            return .delay(ride)
        case .restored(var ride):
            ride.departure = departure(ride)
            return .restored(ride)
        case .givenUp(let ride, let reason, .some): return .givenUp(ride, reason, next: departure(ride))
        case .newArrival(_, let stop): return .newArrival(guide.arrival(at: stop), at: stop)
        default: return message
        }
    }

    /// Whether the search still runs or is over.
    private var choice: String { String(localized: "Scegli un altro percorso nella guida.") }

    // What helps, from the instruction of this moment.

    private var walkToLeave: [String?] {
        guard case .leave(let leaving) = guide.screen.instruction else { return [] }
        let spare: String? = if case .early = leaving.spare { nil } else { words(leaving.spare)?.asSentence }
        return [walk(of: leaving), spare]
    }

    private var exitOfRide: String? {
        guard case .wait(let waiting) = guide.screen.instruction else { return nil }
        // For a ride of one stop it can be the only word in time.
        return text(waiting.exit).asWholeSentence
    }

    private var afterRide: String? {
        guard case .getOff(let gettingOff) = guide.screen.instruction else { return nil }
        return sentences([gettingOff.next.map(text)] + warning(gettingOff.change).map(\.text))
    }
}
