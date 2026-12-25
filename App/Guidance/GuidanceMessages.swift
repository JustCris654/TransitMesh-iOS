import Domain
import Foundation
import Guidance

/// What the guide says by itself, as it stands on the lock screen.
nonisolated struct MessageWords: Hashable {
    /// A whole instruction: it can be all that is read, and Siri says it first. The lock screen cuts it after some 35 letters,
    /// so what matters stands at its beginning.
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
                title: ride.vehicle.isFeminine
                    ? String(localized: "\(ride.vehicle.name.asSentence) prevista \(at(ride.departure))")
                    : String(localized: "\(ride.vehicle.name.asSentence) previsto \(at(ride.departure))"),
                body: sentences([String(localized: "Da orario: può essere in ritardo"), exitOfRide]))
        case .nextOff(let exit, isSure: true), .lastStop(let exit, isSure: true):
            .init(
                title: exit.stopsLeft > 1
                    ? String(localized: "Scendi tra \(exit.stopsLeft) fermate: \(exit.stop.name)")
                    : String(localized: "Scendi alla prossima: \(exit.stop.name)"),
                body: afterRide)
        case .nextOff(let exit, isSure: false), .lastStop(let exit, isSure: false):
            .init(
                title: String(localized: "Preparati a scendere: \(exit.stop.name)"),
                body: exit.stopsLeft > 1
                    ? String(localized: "Dovrebbe essere tra \(exit.stopsLeft) fermate. Controlla il nome.")
                    : String(localized: "Dovrebbe essere la prossima fermata. Controlla il nome."))
        case .passed(let next):
            .init(
                title: String(localized: "Hai passato la tua fermata"),
                body: next.map { String(localized: "Scendi a \($0).") } ?? String(localized: "Scendi alla prossima."))
        case .exitSkipped(let stop, let instead):
            .init(title: text(skipped: stop), body: instead.map { String(localized: "Scendi a \($0).") } ?? searching)
        case .givenUp(let ride, let reason, let next):
            .init(title: text(ride, reason), body: next.map { text(next: $0, of: ride) } ?? searching)
        case .restored(let ride):
            .init(
                title: String(localized: "Puoi prendere \(ride.vehicle.the)"),
                // Of one that was canceled, and of one that left out a stop.
                body: String(localized: "Il problema di prima è risolto: passa \(at(ride.departure))."))
        case .offRoute:
            .init(
                title: String(localized: "Non sei più sul percorso previsto"),
                body: String(localized: "Apri la guida per cercare da qui."))
        case .delay(let ride):
            .init(title: String(localized: "\(ride.vehicle.the.asSentence) ora passa \(at(ride.departure))"))
        case .stayOn(let stop): .init(title: String(localized: "Resta a bordo: il treno prosegue per \(stop.name)"))
        case .rerouted(let isBehind):
            .init(
                title: isBehind
                    ? String(localized: "Nuovo percorso: torna indietro") : String(localized: "Nuovo percorso a piedi"))
        case .lateRisk, .changeRisk, .turn, .atStop, .boarded, .offHere, .arrived: nil
        }
    }

    private var searching: String { String(localized: "Cerco un altro percorso.") }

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
