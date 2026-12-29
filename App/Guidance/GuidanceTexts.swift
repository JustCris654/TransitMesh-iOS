import Domain
import Foundation
import Guidance

/// An instruction as people read it and hear it.
nonisolated struct GuidanceWords: Hashable {
    enum Alert: Hashable {
        case leave, getOff
        /// They have gone past their stop.
        case goOn
    }

    struct Detail: Hashable {
        var text: String
        /// Of the time in it. `nil`: from the timetable, or there is none.
        var delay: Delay?
    }

    /// Small, over the title.
    var context: String?
    /// Before the title, as on the front of the vehicle.
    var line: Line?
    var trainNumber: String?
    var title: String
    /// How far it is, or the name to look for.
    var figure: String?
    var details: [Detail] = []
    var symbol: String
    /// The title where there is room for a few words. `nil`: the same.
    var short: String?
    /// What the traveller has to do at once.
    var alert: Alert?
    var isAlert: Bool { alert != nil }

    /// Under `short`, all that a low panel says.
    var subtitle: String? { figure ?? details.first?.text }
    /// On a button: "Scendi a Rialto tra 2 fermate".
    var brief: String { [short ?? title, figure].compactMap(\.self).joined(separator: " ") }
    /// The instruction alone, and with all that stands under it.
    var headline: String { [line?.spokenName, trainNumber, title, figure].compactMap(\.self).joined(separator: " ") }
    var whole: String {
        let details = details.map { [$0.text, $0.delay?.spoken].compactMap(\.self).joined(separator: ", ") }
        return ([context, headline].compactMap(\.self) + details).map(\.asWholeSentence).joined(separator: " ")
    }
}

/// Writes the guidance. A ride that only the timetable knows is never said to come, nor to have passed.
nonisolated struct GuidanceTexts {
    let guide: Guide
    let now: Date
    /// For VoiceOver, which would read the letters of "2 h".
    var isSpoken = false

    var words: GuidanceWords {
        let screen = guide.screen
        if guide.isOver, screen.instruction != .arrived {
            return GuidanceWords(
                title: String(localized: "La guida è finita"),
                details: lines(String(localized: "È passata mezz'ora dall'arrivo previsto.")), symbol: "flag.checkered")
        }
        var words = words(of: screen.instruction)
        if screen.isAlert {
            words.alert =
                switch screen.instruction {
                case .leave: .leave
                case .getOff: .getOff
                default: .goOn
                }
        }
        if screen.isAlert { words.symbol = "bell.fill" }
        // Who has to get off now needs nothing else. Who has to leave for the next bus wants to know why.
        if !screen.isAlert || guide.phase == .ready, let lostRide, !words.details.contains(where: { $0.text == lostRide }) {
            // First when it is all that there is to say.
            words.details.insert(.init(text: lostRide), at: guide.isLost ? 0 : words.details.endIndex)
        }
        if !screen.isAlert { words.details += lines(fasterWay) }
        return words
    }

    private func words(of instruction: Instruction) -> GuidanceWords {
        switch instruction {
        case .locating: GuidanceWords(title: String(localized: "Cerco dove sei…"), symbol: "location")
        case .arrived: GuidanceWords(title: String(localized: "Sei arrivato"), symbol: "flag.checkered")
        case .leave(let leaving): words(leaving)
        case .walk(let walking): words(walking)
        case .goBack(let stop, let ride, let metres, let by):
            GuidanceWords(
                title: by.map { String(localized: "Torna entro le \($0.clock)") } ?? String(localized: "Torna alla fermata"),
                figure: distance(metres),
                details: lines(name(stop, of: ride).asSentence) + [passes(ride)],
                symbol: "arrow.uturn.backward", short: String(localized: "Torna alla fermata"))
        case .wait(let waiting): words(waiting)
        case .askAboard(let ride):
            GuidanceWords(
                title: String(localized: "Sei a bordo \(ride.vehicle.of)?"), details: lines(wasDue(ride)),
                symbol: "questionmark.circle", short: String(localized: "Sei a bordo?"))
        case .ride(let riding):
            GuidanceWords(
                context: String(localized: "A bordo \(riding.ride.vehicle.of)"),
                title: String(localized: "Scendi a \(riding.exit.stop.name)"),
                figure: String(localized: "tra \(riding.exit.stopsLeft) fermate"),
                details: lines(String(localized: "Arrivo alla fermata \(at(riding.arrival))")) + warning(riding.change),
                symbol: riding.ride.line.symbol)
        case .getOff(let gettingOff): words(gettingOff)
        case .lost(let loss, let others): words(loss, others)
        }
    }

    /// The line that the traveller is on, as far as the instruction is sure of it.
    var lineAboard: Line? {
        if guide.isOver { return nil }
        return switch guide.screen.instruction {
        case .ride(let riding): riding.ride.line
        case .getOff(let gettingOff): gettingOff.ride.line
        case .lost(.passed, _): guide.journey.legs[guide.leg].ride?.line
        default: nil
        }
    }

    // MARK: On foot

    private func words(_ leaving: Instruction.Leaving) -> GuidanceWords {
        GuidanceWords(
            title: leaving.minutes == nil ? String(localized: "Parti ora") : String(localized: "Parti"),
            figure: leaving.minutes.map(until),
            details: [passes(leaving.ride)]
                + lines(
                    walk(of: leaving), words(leaving.spare)?.asSentence, leaving.turn.map(text),
                    arrival(leaving.arrival)),
            symbol: "figure.walk")
    }

    func walk(of leaving: Instruction.Leaving) -> String? {
        leaving.walking.map(duration).map {
            isStation(at: leaving.ride.leg)
                ? String(localized: "La stazione è a \($0) a piedi") : String(localized: "La fermata è a \($0) a piedi")
        }
    }

    func words(_ walking: Instruction.Walking) -> GuidanceWords {
        let (title, short, place, details): (String, String, String, [GuidanceWords.Detail])
        switch walking.goal {
        case .destination(let arrival):
            title = String(localized: "Vai a destinazione")
            (short, place) = (title, String(localized: "Destinazione"))
            details = lines(self.arrival(arrival))
        case .stop(let stop, let ride, let minutes, let spare):
            let name = name(stop, of: ride)
            title = String(localized: "Vai alla \(name)")
            (short, place) = (String(localized: "Vai alla fermata"), name.asSentence)
            let time = minutes.map { "\(ride.vehicle.name) \(until($0))".asSentence }
            details =
                [time.map { .init(text: $0, delay: delay(of: ride)) } ?? passes(ride)]
                + lines(words(spare)?.asSentence) + platform(of: ride)
        }
        var words = GuidanceWords(
            context: walking.change.map { String(localized: "Cambio: hai \(duration($0))") } ?? walking.street.map(text),
            title: title, figure: distance(walking.metres), details: details, symbol: "figure.walk", short: short)
        let toPlace = String(localized: "\(place) a \(distance(walking.metres))")
        switch walking.way {
        case .back:
            words.title = String(localized: "Torna indietro")
            (words.short, words.figure, words.symbol) = (nil, nil, "arrow.uturn.backward")
            words.details = lines(toPlace) + details
        case .ahead(let side):
            let text = side.map {
                $0 == .left
                    ? String(localized: "\(place): è a sinistra") : String(localized: "\(place): è a destra")
            }
            words.details = lines(text) + details
        case .turns(let turns):
            let first = turns.steps[0]
            (words.title, words.symbol) = (first.text().asSentence, first.symbol)
            words.short = first.text(isShort: true).asSentence
            words.figure = turns.metres.map { String(localized: "tra \(distance($0))") } ?? String(localized: "ora")
            words.details = lines(following(turns)?.asSentence) + lines(toPlace) + details
        }
        if walking.isQuiet { words.details += lines(String(localized: "Ti seguo in silenzio")) }
        return words
    }

    private func text(_ street: Street) -> String {
        street.isAlongside ? String(localized: "Lungo \(street.name)") : street.name
    }

    /// "Tra 40 m gira a destra in Corso del Popolo, poi a sinistra".
    private func text(_ turns: Turns) -> String {
        let first = turns.steps[0].text()
        let start = turns.metres.map { String(localized: "tra \(distance($0)) \(first)") } ?? first
        return [start, following(turns)].compactMap(\.self).joined(separator: ", ").asSentence
    }

    /// What comes at once after the first corner.
    private func following(_ turns: Turns) -> String? {
        let steps = turns.steps.dropFirst().map { String(localized: "poi \($0.text(isShort: true))") }
        return steps.isEmpty ? nil : steps.joined(separator: ", ")
    }

    func words(_ spare: Instruction.Spare) -> String? {
        switch spare {
        case .early(let minutes): minutes > 0 ? String(localized: "arrivi con \(duration(minutes)) di anticipo") : nil
        case .justInTime: String(localized: "arrivi giusto in tempo")
        case .tooLate: String(localized: "rischi di non fare in tempo")
        }
    }

    // MARK: At the stop

    private func words(_ waiting: Instruction.Waiting) -> GuidanceWords {
        let ride = waiting.ride
        var details: [GuidanceWords.Detail]
        if waiting.minutes == nil, !isKnown(ride) {
            details = lines(wasDue(ride), String(localized: "Può essere in ritardo: se arriva, sali."))
        } else {
            let text = hasPassed(ride) ? wasDue(ride) : String(localized: "Passa \(at(ride.departure))")
            details = [.init(text: text, delay: delay(of: ride))]
        }
        if let vehicle = waiting.vehicle {
            let place =
                vehicle.stops == 0
                ? String(localized: "È all'ultima fermata prima di questa")
                : String(localized: "È a \(vehicle.stops) fermate da qui")
            details += lines("\(place) · \(Texts.age(of: vehicle.measuredAt, now: now, isSpoken: isSpoken))")
        }
        details += platform(of: ride)
        details += lines(text(waiting.exit))
        if !waiting.later.isEmpty {
            let later = waiting.later.map { other in
                [other.departure.clock, other.otherLine.map { "(\($0.name))" }].compactMap(\.self).joined(separator: " ")
            }
            details += lines(String(localized: "Dopo: \(later.joined(separator: ", "))"))
        }
        if let givenUp = waiting.givenUp { details += lines(text(givenUp)) }
        if let others = waiting.otherWays {
            details += lines(String(localized: "Non trovo altre partenze in tempo.")) + lines(text(others))
        }
        let figure = waiting.minutes.map(until) ?? (isKnown(ride) ? String(localized: "in arrivo") : nil)
        return GuidanceWords(
            context: name(waiting.stop, of: ride).asSentence, line: ride.line, trainNumber: ride.trainNumber,
            title: ride.headsign ?? waiting.exit.stop.name, figure: figure, details: details + warning(waiting.change),
            symbol: ride.line.symbol,
            short: figure == nil ? String(localized: "Aspetta \(ride.vehicle.the)") : ride.vehicle.name.asSentence)
    }

    func text(_ exit: Exit) -> String { String(localized: "Scendi a \(exit.stop.name), alla \(exit.stopsLeft)ª fermata") }

    private func text(_ givenUp: Instruction.Waiting.GivenUp) -> String {
        let ride = givenUp.ride
        let name = name(ride).asSentence
        guard givenUp.wasSeen else {
            return String(localized: "\(name) doveva già passare. Se arriva, sali: ti seguo lo stesso.")
        }
        return ride.vehicle.isFeminine
            ? String(localized: "\(name) è passata. Se la vedi ancora, sali: ti seguo lo stesso.")
            : String(localized: "\(name) è passato. Se lo vedi ancora, sali: ti seguo lo stesso.")
    }

    // MARK: On board

    func words(_ gettingOff: Instruction.GettingOff) -> GuidanceWords {
        var words = GuidanceWords(
            context: String(localized: "A bordo \(gettingOff.ride.vehicle.of)"), title: "", figure: gettingOff.stop.name,
            symbol: "bell.fill")
        switch gettingOff.moment {
        case .passed:
            words.title = String(localized: "Hai passato la tua fermata?")
            words.details = lines(String(localized: "Se sei ancora a bordo, scendi alla prossima."))
        case .now: words.title = String(localized: "Scendi qui")
        case .after(let stops, isSure: true):
            words.title =
                stops > 1 ? String(localized: "Scendi tra \(stops) fermate") : String(localized: "Scendi alla prossima")
        case .after(let stops, isSure: false):
            words.title =
                stops > 1
                ? String(localized: "La tua fermata dovrebbe essere tra \(stops) fermate")
                : String(localized: "La tua fermata dovrebbe essere la prossima")
            words.short = String(localized: "Preparati a scendere")
            words.details = lines(String(localized: "Controlla il nome della fermata."))
        }
        if let next = gettingOff.next {
            words.details += lines(
                text(next), next.turns.map { String(localized: "Dalla fermata: \(text($0).lowercasedFirst)") })
        }
        words.details += warning(gettingOff.change)
        return words
    }

    func text(_ next: Instruction.GettingOff.Next) -> String {
        let ride = next.ride.map { String(localized: "prendi \($0.vehicle.the) delle \($0.departure.clock)") }
        return switch (next.walk.map(distance), ride) {
        case (let walk?, let ride?): String(localized: "Poi cammina \(walk) e \(ride)")
        case (let walk?, nil): String(localized: "Poi cammina \(walk)")
        case (nil, let ride?): String(localized: "Poi \(ride)")
        case (nil, nil): String(localized: "Poi sei arrivato")
        }
    }

    private func words(_ loss: Loss, _ others: Instruction.OtherWays?) -> GuidanceWords {
        let details = lines(others.map(text))
        return switch loss {
        case .passed(let next):
            GuidanceWords(
                context: String(localized: "Hai passato la tua fermata"),
                title: next == nil ? String(localized: "Scendi alla prossima") : String(localized: "Scendi a"),
                figure: next?.name, details: details, symbol: "bell.fill")
        case .early:
            GuidanceWords(
                title: String(localized: "Sei sceso prima della tua fermata?"), details: details, symbol: "questionmark.circle",
                short: String(localized: "Sei sceso prima?"))
        case .offRoute:
            GuidanceWords(
                title: String(localized: "Non sei più sul percorso previsto"),
                details: others == nil ? lines(String(localized: "Se il mezzo torna sul percorso, continuo da lì.")) : details,
                symbol: "exclamationmark.circle", short: String(localized: "Fuori percorso"))
        case .missed:
            GuidanceWords(
                title: String(localized: "Serve un altro percorso"), details: details, symbol: "exclamationmark.circle")
        }
    }

    private func text(_ others: Instruction.OtherWays) -> String {
        switch others {
        case .searching: String(localized: "Cerco un percorso…")
        case .nothingFound: String(localized: "Nessun percorso trovato da qui.")
        case .found: String(localized: "Da qui ci sono altri percorsi.")
        }
    }

    func warning(_ change: Instruction.ChangeWarning?) -> [GuidanceWords.Detail] {
        switch change {
        case nil: return []
        case .exitSkipped(let stop, let others):
            return lines(text(skipped: stop).asWholeSentence, others.map(text))
        case .tight(let time):
            let walk = time.walking.map(duration)
            let time = duration(time.minutes)
            return lines(
                walk.map { String(localized: "Al cambio hai \(time), \($0) di cammino") }
                    ?? String(localized: "Al cambio hai \(time)"))
        case .canceled(let ride, let others):
            let reason: Message.GivingUp =
                switch guide.journey.legs[ride.leg].ride?.refusal {
                case .startSkipped: .startSkipped
                case .endSkipped: .endSkipped
                default: .canceled
                }
            return lines(text(ride, reason).asWholeSentence, others.map(text))
        case .lost(let ride, let others): return lines(text(ride, .changeLost).asWholeSentence, others.map(text))
        }
    }

    func text(skipped stop: LegEnd) -> String { String(localized: "Fermata soppressa: \(stop.name)") }

    /// Why a ride cannot be taken.
    func text(_ ride: NamedRide, _ reason: Message.GivingUp) -> String {
        let (leg, vehicle, ride) = (guide.journey.legs[ride.leg], ride.vehicle, name(ride))
        let name = ride.asSentence
        return switch reason {
        case .canceled:
            vehicle.isFeminine ? String(localized: "\(name) è soppressa") : String(localized: "\(name) è soppresso")
        case .startSkipped: String(localized: "\(name) non ferma a \(leg.from.name)")
        case .endSkipped: String(localized: "\(name) non ferma a \(leg.to.name)")
        case .changeLost: String(localized: "Perdi \(ride)")
        case .missed: String(localized: "Non fai in tempo per \(ride)")
        case .gone: vehicle.isFeminine ? String(localized: "\(name) è passata") : String(localized: "\(name) è passato")
        case .overdue: String(localized: "\(name) doveva già passare")
        }
    }

    func text(next: ServiceTime, of ride: NamedRide) -> String {
        ride.vehicle.isFeminine
            ? String(localized: "La prossima passa \(at(next)).") : String(localized: "Il prossimo passa \(at(next)).")
    }

    /// Why the journey does not go on as planned. Else, until they are on another ride: the instruction shows only what has
    /// taken the place of the lost one.
    private var lostRide: String? {
        if let reason = warning(guide.lostRest).first { return reason.text }
        guard case .givenUp(let ride, let reason, let next) = guide.alert else { return nil }
        return sentences([text(ride, reason), next.map { text(next: $0, of: ride) }])
    }

    // MARK: Around the instruction

    /// For one that is clear: what the guide has guessed.
    func text(_ question: Question) -> String {
        guard question.isClear else { return String(localized: "Dove sei adesso?") }
        return switch guide.whereabouts(question.options[0]) {
        case .aboard(let ride): String(localized: "Sei a bordo \(ride.vehicle.of)?")
        case .atStop(let stop): String(localized: "Sei alla \(name(stop, isStation: isStation(at: question.options[0].leg)))?")
        case .notLeft: String(localized: "Devi ancora partire?")
        case .onFoot(let end): String(localized: "Stai andando a piedi \(towards(end, from: question.options[0].leg))?")
        }
    }

    func text(_ placement: Placement) -> String {
        switch guide.whereabouts(placement) {
        case .aboard(let ride): String(localized: "Sono a bordo \(ride.vehicle.of)")
        case .atStop(let stop): String(localized: "Sono alla \(name(stop, isStation: isStation(at: placement.leg)))")
        case .notLeft: String(localized: "Devo ancora partire")
        case .onFoot(let end): String(localized: "Vado a piedi \(towards(end, from: placement.leg))")
        }
    }

    private func towards(_ end: LegEnd, from leg: Int) -> String {
        guard end.kind != .requested else { return String(localized: "verso la destinazione") }
        return String(localized: "verso la \(name(end, isStation: isStation(at: leg + 1)))")
    }

    func text(_ note: Note, _ failure: BackendError?) -> String {
        switch note {
        case .coarsePosition: String(localized: "Posizione troppo imprecisa per seguirti.")
        case .byClock: String(localized: "Senza segnale: seguo l'orario.")
        // Under the ground only the traveller knows when they get on.
        case .oldPosition where guide.phase == .wait:
            String(localized: "Senza segnale: quando sali, tocca “Sono a bordo”.")
        case .oldPosition: String(localized: "Senza segnale: la mappa mostra l'ultima posizione.")
        case .noPosition: String(localized: "Cerco la tua posizione…")
        case .uncertainPosition: String(localized: "Posizione incerta.")
        case .oldTimes(let minutes):
            failure == .offline
                ? String(localized: "Sei offline: orari di \(duration(minutes)) fa.")
                : String(localized: "Gli orari non si aggiornano: sono di \(duration(minutes)) fa.")
        }
    }

    // MARK: Parts of sentences

    /// `nil` without any.
    func sentences(_ texts: [String?]) -> String? {
        let texts = texts.compactMap(\.self)
        return texts.isEmpty ? nil : texts.map(\.asWholeSentence).joined(separator: " ")
    }

    private func lines(_ texts: String?...) -> [GuidanceWords.Detail] { texts.compactMap { $0.map { .init(text: $0) } } }

    /// "Bus 4L alle 16:58".
    func passes(_ ride: NamedRide) -> GuidanceWords.Detail {
        let text =
            hasPassed(ride)
            ? String(localized: "\(ride.vehicle.the.asSentence) doveva passare \(at(ride.departure))")
            : "\(ride.vehicle.name.asSentence) \(at(ride.departure))"
        return .init(text: text, delay: delay(of: ride))
    }

    func hasPassed(_ ride: NamedRide) -> Bool { ride.departure.instant < now }

    func wasDue(_ ride: NamedRide) -> String { String(localized: "Doveva passare \(at(ride.departure))") }

    func delay(of ride: NamedRide) -> Delay? {
        let leg = guide.journey.legs[ride.leg]
        return leg.ride.flatMap { $0.delay(of: leg.departure, seenAt: $0.departureKnownAt, now: now) }
    }

    /// Somebody has seen its vehicle, or predicts it.
    func isKnown(_ ride: NamedRide) -> Bool { guide.vehicle != nil || delay(of: ride)?.isOld == false }

    /// Nearly no feed says where a train stops, the boards of the station do.
    func platform(of ride: NamedRide) -> [GuidanceWords.Detail] {
        if let platform = guide.journey.legs[ride.leg].from.newPlatform { return lines(platform.text(of: ride.line)) }
        return ride.hasPlatformOnBoards ? lines(String(localized: "Il binario è sui tabelloni")) : []
    }

    /// "il bus 4L delle 16:58", "il treno RV 3632": the number of a train says which one it is.
    private func name(_ ride: NamedRide) -> String {
        ride.trainNumber == nil ? String(localized: "\(ride.vehicle.the) delle \(ride.departure.clock)") : ride.vehicle.the
    }

    private func name(_ stop: LegEnd, of ride: NamedRide) -> String { name(stop, isStation: isStation(at: ride.leg)) }

    /// "stazione Trento", "fermata Rialto". The names of some feeds begin with the word.
    func name(_ stop: LegEnd, isStation: Bool) -> String {
        let hasWord = ["fermata ", "stazione "].contains(where: stop.name.lowercased().hasPrefix)
        if hasWord { return stop.name.lowercasedFirst }
        return isStation ? String(localized: "stazione \(stop.name)") : String(localized: "fermata \(stop.name)")
    }

    func isStation(at leg: Int) -> Bool {
        let legs = guide.journey.legs
        guard legs.indices.contains(leg), let line = legs[leg].ride?.line else { return false }
        return line.mode == .rail && !line.isMetro
    }

    /// Without the day: also after midnight nobody waits for a ride of tomorrow.
    func at(_ time: ServiceTime) -> String { isSpoken ? time.spokenClock : String(localized: "alle \(time.clock)") }

    private func arrival(_ time: ServiceTime) -> String {
        String(localized: "Arrivo \(time.moment(from: now, isSpoken: isSpoken))")
    }

    private func until(_ minutes: Int) -> String {
        minutes == 0 ? String(localized: "ora") : String(localized: "tra \(duration(minutes))")
    }

    func duration(_ minutes: Int) -> String {
        isSpoken ? Texts.spokenDuration(minutes: minutes) : Texts.duration(.seconds(minutes * 60))
    }

    private func distance(_ metres: Int) -> String { Texts.distance(Double(metres), isSpoken: isSpoken) }
}

nonisolated extension Answer {
    var text: String {
        switch self {
        case .alreadyAboard: String(localized: "Sono già a bordo")
        case .aboard: String(localized: "Sono a bordo")
        case .stillAboard: String(localized: "Sono ancora a bordo")
        case .atStop: String(localized: "Sono alla fermata")
        case .stillAtStop: String(localized: "Sono ancora alla fermata")
        case .waitingForNext: String(localized: "Aspetto il prossimo")
        case .gotOff: String(localized: "Sono sceso")
        case .search: String(localized: "Cerca da qui")
        }
    }
}

/// A vehicle in the middle of a sentence, with what agrees with it.
nonisolated struct NamedVehicle {
    /// "bus 4L", "treno RV 3632".
    var name: String
    var isFeminine: Bool

    var the: String { isFeminine ? String(localized: "la \(name)") : String(localized: "il \(name)") }
    var of: String { isFeminine ? String(localized: "della \(name)") : String(localized: "del \(name)") }
}

nonisolated extension NamedRide {
    var vehicle: NamedVehicle {
        let noun =
            switch (line.routeType, line.mode) {
            case _ where line.isMetro: String(localized: "metro")
            case (5...7, _): String(localized: "funivia")
            case (_, .rail): String(localized: "treno")
            case (_, .tram): String(localized: "tram")
            case (_, .ferry): String(localized: "battello")
            default: String(localized: "bus")
            }
        let label = line.name.lowercased() == noun ? nil : line.name
        return NamedVehicle(
            name: [noun, label, trainNumber].compactMap(\.self).joined(separator: " "),
            isFeminine: line.isMetro || 5...7 ~= line.routeType)
    }
}

nonisolated extension Line {
    /// Some operators call it a railway, others a tram.
    fileprivate var isMetro: Bool { routeType == 1 }
}

nonisolated extension WalkStep {
    fileprivate var symbol: String {
        switch direction {
        case .left, .sharpLeft: "arrow.turn.up.left"
        case .right, .sharpRight: "arrow.turn.up.right"
        case .slightLeft: "arrow.up.left"
        case .slightRight: "arrow.up.right"
        case .straight, nil: action == .stairs || action == .underpass ? "figure.stairs" : "arrow.up"
        }
    }
}

nonisolated extension String {
    fileprivate var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
    /// With a stop at its end. The names of some stops end with another sign: `Ferrovia "B"`.
    var asWholeSentence: String { last.map(".…?!".contains) == true ? self : "\(self)." }
}
