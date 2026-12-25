import Domain
import Foundation

@testable import Guidance

// The sentences of the web app, made of the values of the guide: the proof that nothing is missing in them, and the same
// expectations as in the tests of the web. The app writes its own.

extension Message {
    var sentence: String {
        switch self {
        case .leaveNow(let ride): "Parti ora per il \(ride.vehicle) delle \(ride.clock)"
        case .lateRisk(let ride, let minutes, let metres):
            "Il \(ride.vehicle) passa tra \(duration(minutes)), ti mancano \(distance(metres))"
        case .givenUp(let ride, let reason, let next):
            "\(reason.sentence(for: ride)). " + (next.map { "Il prossimo passa alle \($0.clock)" } ?? "Cerco un altro percorso")
        case .restored(let ride): "Il \(ride.vehicle) delle \(ride.clock) passa, puoi prenderlo"
        case .rerouted(let isBehind): isBehind ? "Nuovo percorso: torna indietro" : "Nuovo percorso a piedi"
        case .turn(let turns):
            [
                turns.metres.map { "Tra \(distance($0)) \(turns.steps[0].text())" } ?? turns.steps[0].text().capitalizedFirst,
                turns.joined,
            ]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        case .atStop(let stop, let ride):
            "Sei alla \(stop.named). Aspetta il \(ride.vehicle)" + (ride.headsign.map { " per \($0)" } ?? "")
        case .arriving(let ride): "Il \(ride.vehicle) sta arrivando"
        case .delay(let ride): "Il \(ride.vehicle) ora passa alle \(ride.clock)"
        case .newArrival(let time, let stop): "Ora arrivi \(stop.map { "a \($0.name) " } ?? "")alle \(time.clock)"
        case .boarded(let ride, let exit):
            "Sei a bordo del \(ride.vehicle). Scendi a \(exit.stop.name), tra \(stopCount(exit.stopsLeft))"
        case .changeRisk(let time): "\(time.sentence): scendi pronto"
        case .stayOn(let stop): "Resta a bordo: il treno prosegue per \(stop.name)"
        case .nextOff(let exit, let isSure), .lastStop(let exit, let isSure):
            if isSure {
                "Scendi \(exit.stopsLeft > 1 ? "tra \(exit.stopsLeft) fermate" : "alla prossima"): \(exit.stop.name)"
            } else {
                "La tua fermata, \(exit.stop.name), dovrebbe essere "
                    + (exit.stopsLeft > 1 ? "tra \(exit.stopsLeft) fermate" : "la prossima") + ": controlla il nome"
            }
        case .offHere(let stop, let turns): "Scendi qui: \(stop.name)" + (turns.map { ". Poi \($0.afterRide)" } ?? "")
        case .passed(let next): "Hai passato la tua fermata. Scendi \(next.map { "a \($0)" } ?? "alla prossima")"
        case .exitSkipped(let stop, let instead):
            "La \(stop.named) è soppressa. \(instead.map { "Scendi a \($0)" } ?? "Cerco un altro percorso")"
        case .offRoute: "Non sei più sul percorso previsto"
        case .arrived: "Sei arrivato"
        }
    }

    /// The ids of the web app.
    var id: String {
        switch self {
        case .leaveNow: "leave_now"
        case .lateRisk: "late_risk"
        case .givenUp(_, .changeLost, _): "change_lost"
        case .givenUp(_, .overdue, _): "gone"
        case .givenUp(_, .startSkipped, _), .givenUp(_, .endSkipped, _): "canceled"
        case .givenUp(_, let reason, _): reason.rawValue
        case .restored: "restored"
        case .rerouted: "rerouted"
        case .turn: "turn"
        case .atStop: "at_stop"
        case .arriving: "arriving"
        case .delay: "delay"
        case .newArrival: "new_arrival"
        case .boarded: "boarded"
        case .changeRisk: "change_risk"
        case .stayOn: "stay_on"
        case .nextOff: "next_off"
        case .lastStop: "last_stop"
        case .offHere: "off_here"
        case .passed: "passed"
        case .exitSkipped: "exit_skipped"
        case .offRoute: "off_route"
        case .arrived: "arrived"
        }
    }
}

extension Message.GivingUp {
    fileprivate func sentence(for ride: NamedRide) -> String {
        let ride = "\(ride.vehicle) delle \(ride.clock)"
        return switch self {
        case .missed: "Non prendi il \(ride)"
        case .gone: "Il \(ride) risulta passato"
        case .overdue: "Il \(ride) doveva già passare"
        case .canceled: "Il \(ride) è soppresso"
        case .startSkipped: "Il \(ride) salta questa fermata"
        case .endSkipped: "Il \(ride) salta la fermata a cui scendi"
        case .changeLost: "Perdi il \(ride)"
        }
    }
}

/// A screen in words, as `describe` of the web app gives it.
struct Words: Equatable {
    var context: String?
    var title: String
    var figure: String?
    var details: [String] = []
    var arrow: WalkStep.Direction?
    var isAlert = false
    var answers: [String] = []

    var line: String { ([context, title, figure].compactMap(\.self) + details).joined(separator: " | ") }
}

extension Guide {
    var words: Words {
        let screen = screen
        var words = screen.instruction.words(at: now)
        words.isAlert = screen.isAlert
        words.answers = screen.answers.map(\.label)
        return words
    }

    var noteTexts: [String] {
        notes.map { note in
            switch note {
            case .coarsePosition: "Posizione troppo imprecisa per seguirti: attiva la posizione esatta per il browser."
            case .byClock: "Senza segnale: seguo l'orario."
            case .oldPosition: "Senza segnale: la mappa mostra l'ultima posizione."
            case .noPosition: "Cerco la tua posizione…"
            case .uncertainPosition: "Posizione incerta."
            case .oldTimes(let minutes): "Senza connessione: orari di \(duration(minutes)) fa."
            }
        }
    }

    func question(_ placement: Placement) -> String {
        switch whereabouts(placement) {
        case .aboard(let ride): "Sei a bordo del \(ride.vehicle)?"
        case .atStop(let stop): "Sei alla \(stop.named)?"
        case .notLeft: "Devi ancora partire?"
        case .onFoot(let goal): "Stai andando a piedi \(goal.stop == nil ? "verso la destinazione" : "verso la \(goal.named)")?"
        }
    }
}

extension Answer {
    var label: String {
        switch self {
        case .alreadyAboard: "Sono già a bordo"
        case .aboard: "Sono a bordo"
        case .stillAboard: "Sono ancora a bordo"
        case .atStop: "Sono alla fermata"
        case .stillAtStop: "Sono ancora alla fermata"
        case .waitingForNext: "Aspetto il prossimo"
        case .gotOff: "Sono sceso"
        case .search: "Cerca da qui"
        }
    }
}

extension Instruction {
    func words(at now: Date) -> Words {
        switch self {
        case .locating: Words(title: "Cerco dove sei…")
        case .arrived: Words(title: "Sei arrivato")
        case .leave(let leaving): leaving.words
        case .walk(let walking): walking.words
        case .goBack(let stop, let ride, let metres, let by):
            Words(
                title: by.map { "Torna entro le \($0.clock)" } ?? "Torna alla fermata", figure: distance(metres),
                details: ["\(stop.name) · il \(ride.vehicle) passa alle \(ride.clock)"])
        case .wait(let waiting): waiting.words(at: now)
        case .askAboard(let ride):
            Words(title: "Sei a bordo del \(ride.vehicle)?", details: ["Doveva passare alle \(ride.clock)."])
        case .ride(let riding):
            Words(
                context: "A bordo del \(riding.ride.vehicle)", title: "Scendi a \(riding.exit.stop.name)",
                figure: "tra \(stopCount(riding.exit.stopsLeft))",
                details: ["Arrivo alla fermata alle \(riding.arrival.clock)"] + (riding.change?.details ?? []))
        case .getOff(let gettingOff): gettingOff.words
        case .lost(let loss, let others):
            switch loss {
            case .passed(let next):
                Words(
                    context: "Hai passato la tua fermata", title: next == nil ? "Scendi alla prossima" : "Scendi a",
                    figure: next?.name, details: others.details)
            case .early: Words(title: "Sei sceso prima della tua fermata?", details: others.details)
            case .offRoute:
                Words(
                    title: "Non sei più sul percorso previsto",
                    details: others == nil ? ["Se il mezzo torna sul percorso, continuo da lì."] : others.details)
            case .missed: Words(title: "Serve un altro percorso", details: others.details)
            }
        }
    }
}

extension Instruction.OtherWays? {
    fileprivate var details: [String] {
        switch self {
        case .searching: ["Cerco un percorso…"]
        case .nothingFound: ["Nessun percorso trovato da qui."]
        case .found: ["Scegli come proseguire:"]
        case nil: []
        }
    }
}

extension Instruction.ChangeWarning {
    fileprivate var details: [String] {
        switch self {
        case .exitSkipped(let stop, let others): ["La \(stop.named) è soppressa."] + others.details
        case .tight(let time): ["\(time.sentence)."]
        case .canceled(let ride, let others): ["Il \(ride.vehicle) delle \(ride.clock) è soppresso."] + others.details
        case .lost(let ride, let others): ["Perdi il \(ride.vehicle) delle \(ride.clock)."] + others.details
        }
    }
}

extension Instruction.Leaving {
    fileprivate var words: Words {
        let walk = walking.map { ", la fermata è a \(duration($0)) a piedi" } ?? ""
        var details = ["Il \(ride.vehicle) passa alle \(ride.clock)\(walk)."]
        if let spare = spare.words { details.append("\(spare.capitalizedFirst).") }
        if let turn { details.append("\(Message.turn(turn).sentence).") }
        return Words(
            context: "Arrivo alle \(arrival.clock)", title: minutes == nil ? "Parti ora" : "Parti tra",
            figure: minutes.map(duration), details: details)
    }
}

extension Instruction.Spare {
    /// What to say of too little.
    fileprivate var words: String? {
        switch self {
        case .early: nil
        case .justInTime: "arrivi giusto in tempo"
        case .tooLate: "rischi di perderlo"
        }
    }
}

extension Instruction.Walking {
    fileprivate var words: Words {
        var (title, place, details): (String, String, [String])
        switch goal {
        case .destination(let arrival):
            (title, place, details) = ("Vai a destinazione", "Destinazione", ["Arrivo alle \(arrival.clock)"])
        case .stop(let stop, let ride, let minutes, let spare):
            let margin =
                if case .early(let minutes) = spare { "arrivi con \(duration(minutes)) di anticipo" } else { spare.words ?? "" }
            (title, place) = ("Vai alla \(stop.named)", stop.named.capitalizedFirst)
            let time = minutes.map(wait) ?? "alle \(ride.clock)"
            details = ["\(ride.vehicle.capitalizedFirst) \(time), \(margin)"] + ride.boards
        }
        if isQuiet { details.append("Ti seguo in silenzio.") }
        let context = change.map { "Cambio: hai \(duration($0))" }
        let toPlace = "\(place) a \(distance(metres))"
        switch way {
        case .back: return Words(context: context ?? "A piedi", title: "Torna indietro", details: [toPlace] + details)
        case .ahead(let side):
            let name =
                if case .stop(_, let ride, _, _) = goal { ride.line.mode == .rail ? "stazione" : "fermata" } else {
                    "destinazione"
                }
            let arrival = side.map { ["La \(name) è a \($0 == .left ? "sinistra" : "destra")"] } ?? []
            return Words(context: context ?? "A piedi", title: title, figure: distance(metres), details: arrival + details)
        case .turns(let turns):
            let street = street.map { $0.isAlongside ? "Lungo \($0.name)" : $0.name }
            return Words(
                context: context ?? street ?? "A piedi", title: turns.steps[0].text().capitalizedFirst,
                figure: turns.metres.map { "tra \(distance($0))" } ?? "ora",
                details: (turns.steps.count > 1 ? [turns.joined.capitalizedFirst] : []) + [toPlace] + details,
                arrow: turns.steps[0].direction)
        }
    }
}

extension Instruction.Waiting {
    fileprivate func words(at now: Date) -> Words {
        var details = ["Passa alle \(ride.clock)"]
        if let vehicle {
            let place = vehicle.stops == 0 ? "all'ultima fermata prima di questa" : "a \(stopCount(vehicle.stops)) da qui"
            let seconds = max(0, now.timeIntervalSince(vehicle.measuredAt).rounded())
            let age = seconds < 90 ? "\(Int(seconds)) s fa" : "\(duration(Guidance.minutes(seconds))) fa"
            details.append("È \(place) · posizione di \(age)")
        }
        details += ride.boards
        details.append("Scendi a \(exit.stop.name), alla \(exit.stopsLeft)ª fermata")
        if !later.isEmpty {
            let others = later.map { $0.departure.clock + ($0.otherLine.map { " (\($0.shortName ?? ""))" } ?? "") }
            details.append("Dopo: \(others.joined(separator: ", "))")
        }
        if let givenUp {
            let state = givenUp.wasSeen ? "risulta passato. Se lo vedi ancora, sali" : "doveva già passare. Se arriva, sali"
            details.append("Il \(givenUp.ride.vehicle) delle \(givenUp.ride.clock) \(state): ti seguo lo stesso.")
        }
        if otherWays != nil { details += ["Non trovo altre partenze in tempo."] + otherWays.details }
        details += change?.details ?? []
        return Words(
            context: stop.named.capitalizedFirst, title: "Aspetta", figure: minutes.map(wait) ?? "in arrivo",
            details: details)
    }
}

extension Instruction.GettingOff {
    fileprivate var words: Words {
        var words = Words(context: "A bordo del \(ride.vehicle)", title: "", figure: stop.name)
        switch moment {
        case .passed:
            words.title = "Hai passato la tua fermata?"
            words.details = ["Se sei ancora a bordo, scendi alla prossima."]
        case .now: words.title = "Scendi qui"
        case .after(let stops, isSure: true): words.title = "Scendi \(stops > 1 ? "tra \(stops) fermate" : "alla prossima")"
        case .after(let stops, isSure: false):
            words.title = "La tua fermata dovrebbe essere \(stops > 1 ? "tra \(stops) fermate" : "la prossima")"
            words.details = ["Controlla il nome della fermata."]
        }
        if let next {
            let after = [
                next.walk.map { "cammina \(distance($0))" }, next.ride.map { "prendi il \($0.vehicle) delle \($0.clock)" },
            ].compactMap(\.self).joined(separator: " e ")
            words.details.append(after.isEmpty ? "Poi sei arrivato." : "Poi \(after).")
            if let turns = next.turns { words.details.append("Dalla fermata \(turns.afterRide).") }
        }
        words.details += change?.details ?? []
        return words
    }
}

// MARK: Parts of sentences

extension NamedRide {
    /// "bus 4L", "treno RV 3632". An underground, that has no number, is a "treno della linea 3".
    fileprivate var vehicle: String {
        let noun = [.bus: "bus", .tram: "tram", .rail: "treno", .ferry: "battello"][line.mode] ?? ""
        let name = line.shortName ?? line.longName ?? noun
        let label = line.mode == .rail && trainNumber == nil ? "della linea \(name)" : name
        return [noun, name.lowercased() == noun ? nil : label, trainNumber].compactMap(\.self).joined(separator: " ")
    }

    fileprivate var clock: String { departure.clock }

    fileprivate var boards: [String] { hasPlatformOnBoards ? ["Il binario è sui tabelloni."] : [] }
}

extension LegEnd {
    /// The names of some feeds begin with the word.
    fileprivate var named: String {
        name.lowercased().hasPrefix("fermata ") ? "f\(name.dropFirst())" : "fermata \(name)"
    }
}

extension ChangeTime {
    fileprivate var sentence: String {
        "Al cambio hai \(duration(minutes))" + (walking.map { ", \(duration($0)) di cammino" } ?? "")
    }
}

extension Turns {
    /// What follows the first corner at once.
    fileprivate var joined: String {
        steps.dropFirst().enumerated().map { "poi \($0 == 0 ? "subito " : "")\($1.text(isShort: true))" }.joined(separator: ", ")
    }

    fileprivate var afterRide: String {
        let text = steps.enumerated().map { $1.text(isShort: $0 > 0) }.joined(separator: ", poi ")
        return metres.map { "dopo \(distance($0)) \(text)" } ?? text
    }
}

extension WalkStep {
    fileprivate func text(isShort: Bool = false) -> String {
        let turn =
            switch direction {
            case .straight, nil: "dritto"
            case .slightLeft: "leggermente a sinistra"
            case .left: "a sinistra"
            case .sharpLeft: "tutto a sinistra"
            case .slightRight: "leggermente a destra"
            case .right: "a destra"
            case .sharpRight: "tutto a destra"
            }
        let verb = turn == "dritto" ? "vai" : "gira"
        // A slight turn on the way into a crossing or a staircase is no turn.
        let side = [.left, .sharpLeft, .right, .sharpRight].contains(direction) ? " \(turn)" : ""
        let into =
            isShort
            ? "" : name.map { " \(isNameOfStreetAlongside ? "lungo" : $0.hasPrefix("Ponte ") ? "sul" : "in") \($0)" } ?? ""
        let turnAnd = side.isEmpty ? "" : "gira\(side) e "
        return switch action {
        case .cross:
            "\(turnAnd)attraversa \(isShort ? "la strada" : crossedStreet ?? "la strada")\(hasTrafficLights ? " al semaforo" : "")"
        case .roundabout: "alla rotonda \(verb) \(turn)\(into)"
        case .stairs: "prendi le scale\(side)"
        case .elevator: "prendi l'ascensore\(side)"
        case .bridge: "\(turnAnd)attraversa il \(!isShort && name?.hasPrefix("Ponte") == true ? name! : "ponte")"
        case .underpass: "prendi il sottopasso\(side)"
        case .turn, .depart, .carryOn, .arrive: isShort ? turn : "\(verb) \(turn)\(into)"
        }
    }
}

extension ServiceTime {
    var clock: String {
        let minutes = ((Int(instant.timeIntervalSince1970.rounded(.down)) + offset) / 60) % 1440
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

private func stopCount(_ count: Int) -> String { count == 1 ? "1 fermata" : "\(count) fermate" }

private func duration(_ minutes: Int) -> String {
    let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
    if hours == 0 { return "\(rest) min" }
    return rest == 0 ? "\(hours) h" : String(format: "%d h %02d min", hours, rest)
}

/// Until something happens.
private func wait(_ minutes: Int) -> String { minutes == 0 ? "ora" : "tra \(duration(minutes))" }

private func distance(_ metres: Int) -> String {
    if metres < 1000 { return "\(metres) m" }
    let (whole, tenth) = Int((Double(metres) / 100).rounded()).quotientAndRemainder(dividingBy: 10)
    return tenth == 0 ? "\(whole) km" : "\(whole),\(tenth) km"
}
