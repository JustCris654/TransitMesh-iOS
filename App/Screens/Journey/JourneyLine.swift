import Domain
import SwiftUI

/// The legs of a journey on one vertical line, as rows of a list. A tap on a leg shows it on the map.
struct JourneyLine: View {
    @Bindable var model: JourneyModel

    var body: some View {
        // A list can draw a row once more after it is gone, and another departure can take legs and stops away: so each
        // row keeps the journey that it was made from, and never looks into the present one.
        let journey = model.journey
        // One view for each row: a list finds only those when it has to scroll to one.
        ForEach(model.line, id: \.self) { row in
            LineRow(row: row, journey: journey, model: model).reportsScroll(row, to: $model.scroll)
        }
        .listRowInsets(.vertical, 0)
        .listRowSeparator(.hidden)
    }
}

private struct LineRow: View {
    let row: JourneyModel.Row
    let journey: Journey
    let model: JourneyModel

    var body: some View {
        let legs = journey.legs
        switch row {
        case .start:
            TerminusRow(
                end: model.open.route.origin, time: legs[0].departure.best, isStart: true, now: model.now,
                isFree: legs.allSatisfy { $0.ride == nil }, line: legs[0].ownLine)
        case .end:
            let last = legs[legs.count - 1]
            TerminusRow(
                end: model.open.route.destination, time: last.arrival.best, isStart: false, now: model.now,
                isCanceled: journey.obstacle != nil,
                line: last.mode != .walk && !last.isOnOwnVehicle && last.endsAtDestination
                    ? .shared : last.ownLine)
        case .change(let ride):
            if let change = journey.change(before: ride) {
                ChangeText(change: change, journey: journey, now: model.now)
                    .padding(.vertical, Rail.padding).on(Rail(below: legs[ride - 1].ownLine))
            }
        case .direction(let index, _, let direction):
            DirectionRow(direction: direction, line: legs[index].ownLine)
        case .leg(let index), .more(let index), .arrival(let index), .pass(let index, _), .other(let index, _),
            .noOther(let index), .allOperators(let index), .parking(let index):
            switch legs[index].kind {
            case .walk: WalkRow(index: index, journey: journey, model: model)
            case .ride(let ride): RideRow(row: row, index: index, ride: ride, journey: journey, model: model)
            case .shared(let rental): SharedRow(row: row, index: index, rental: rental, journey: journey, model: model)
            case .own(let ride): OwnVehicleRow(row: row, index: index, ride: ride, journey: journey, model: model)
            }
        case .summary, .warning, .doubt, .alerts: EmptyView()
        }
    }
}

/// Where the journey starts, or ends, by the name that the traveller gave it.
private struct TerminusRow: View {
    let end: Route.End?
    let time: ServiceTime
    let isStart: Bool
    let now: Date
    /// No timetable binds it: its times are those of who leaves now.
    var isFree = false
    var isCanceled = false
    /// That it is joined to.
    var line = Rail.Stroke.walk

    var body: some View {
        let ring = Rail.Ring(color: Color(.systemGray), isFilled: !isStart)
        StopText(name: end?.title ?? "", note: note.map(Text.init(verbatim:)), clock: time.clock, isCanceled: isCanceled)
            .padding(.vertical, Rail.padding)
            .on(isStart ? Rail(ring: ring, below: line) : Rail(above: line, ring: ring))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }

    private var note: String? { isFree ? String(localized: "Parti quando vuoi") : time.day(from: now) }

    private var spoken: String {
        let clock = isCanceled ? nil : time.spokenClock
        return [isStart ? String(localized: "Partenza") : String(localized: "Arrivo"), end?.title, note, clock]
            .compactMap(\.self).joined(separator: ", ")
    }
}

/// The name of a stop and its time.
struct StopText: View {
    let name: String
    /// Only when what comes before it is of another one.
    var day: String?
    var note: Text?
    let clock: String
    var delay: Delay?
    var isCanceled = false

    var body: some View {
        PairLayout(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.semibold)
                Group {
                    if let day { Text(day) }
                    note
                }
                .font(.footnote)
            }
            .multilineTextAlignment(.leading)
        } trailing: {
            let delay = isCanceled ? nil : delay
            StopTime(clock: clock, delay: delay, isLive: delay?.isOld == false, isBold: true, isCanceled: isCanceled)
        }
    }
}

/// Shows a leg on the map, and at the second tap the whole journey again.
struct LegButton<Content: View>: View {
    let index: Int
    let journey: Journey
    let model: JourneyModel
    let spoken: String
    @ViewBuilder let content: Content

    @Environment(Router.self) private var router
    @Environment(MapModel.self) private var map

    var body: some View {
        let isOnMap = model.legOnMap == index
        Button {
            model.showOnMap(isOnMap ? nil : index, map, router)
        } label: {
            content.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(journey.isBehindOrLost(index, at: model.now) ? Color.quiet : .primary)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isOnMap ? .isSelected : [])
        .accessibilityHint(isOnMap ? "Mostra tutto il viaggio" : "Mostra sulla mappa")
    }
}

/// Next to the leg that the map shows, as in the list of the journeys.
struct OnMapMark: View {
    let isShown: Bool

    @Environment(\.isOnGlass) private var isMapInSight

    var body: some View {
        if isShown, isMapInSight { Image(systemName: "map.fill").font(.footnote) }
    }
}

/// Opens what a leg has more, under it.
struct DetailButton: View {
    let title: String
    /// Tells it apart from those of the other legs, and starts as `title` does, for Voice Control.
    let spoken: String
    let detail: JourneyModel.Detail
    let model: JourneyModel

    var body: some View {
        let isOpen = model.details.contains(detail)
        Button {
            withAnimation { model.toggle(detail) }
        } label: {
            HStack(spacing: 4) {
                Text(title).multilineTextAlignment(.leading)
                Image(systemName: "chevron.down").imageScale(.small).rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .font(.subheadline)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(spoken)
        .accessibilityValue(isOpen ? "Aperto" : "Chiuso")
    }
}

// MARK: Rides

private struct RideRow: View {
    let row: JourneyModel.Row
    let index: Int
    let ride: Ride
    let journey: Journey
    let model: JourneyModel

    private var leg: Leg { journey.legs[index] }
    /// The line begins, or ends, with this ride.
    private var isStart: Bool { index == 1 && journey.startsAtStop }
    private var isEnd: Bool { index == journey.legs.count - 2 && journey.endsAtStop }

    var body: some View {
        let color = journey.isBehind(index, at: model.now) ? Color(.systemGray3) : Color(ride.line.badgeColor)
        let ring = Rail.Ring(color: color, isFilled: true)
        switch row {
        case .leg:
            departure.accessibilityAddTraits(.isHeader)
                .on(
                    Rail(
                        above: isStart ? nil : index == 0 ? .walk : journey.legs[index - 1].ownLine, ring: ring,
                        below: .vehicle(color)))
        case .arrival:
            let next = index + 1 < journey.legs.count ? journey.legs[index + 1].ownLine : .walk
            arrival.on(Rail(above: .vehicle(color), ring: ring, below: isEnd ? nil : next))
        case .pass(_, let pass):
            PassRow(pass: ride.passes[pass], day: day(ofPass: pass), now: model.now)
                .on(Rail(above: .vehicle(color), ring: .init(color: color), below: .vehicle(color)))
        case .other(_, let run):
            let others = journey.others(forRideAt: index, at: model.now)
            if let other = others.first(where: { $0.run == run }) {
                OtherDepartureRow(
                    other: other, ride: index, journey: journey, model: model,
                    title: run == others.first?.run ? OtherDepartureRow.scope : nil
                )
                .on(Rail(below: .vehicle(color)))
            }
        case .noOther: NoOtherDeparture(model: model).on(Rail(below: .vehicle(color)))
        case .allOperators:
            AllOperatorsRow(ride: index, journey: journey, model: model).on(Rail(below: .vehicle(color)))
        default: more.on(Rail(below: .vehicle(color)))
        }
    }

    private var departure: some View {
        LegButton(index: index, journey: journey, model: model, spoken: spokenDeparture) {
            VStack(alignment: .leading, spacing: 6) {
                StopText(
                    name: leg.from.name,
                    day: isStart
                        ? leg.departure.best.day(from: model.now)
                        : leg.departure.best.day(from: model.now, after: journey.departure),
                    note: newPlatform(of: leg.from), clock: leg.departure.best.clock,
                    delay: ride.delay(of: leg.departure, seenAt: ride.departureKnownAt, now: model.now),
                    isCanceled: isCanceled || ride.refusal == .startSkipped)
                FlowLayout(spacing: 8) {
                    LineBadge(line: ride.line)
                    if let number = ride.trainNumber { Text(number).font(.footnote).monospacedDigit() }
                    if let direction = ride.direction { Text(direction) }
                    OnMapMark(isShown: model.legOnMap == index)
                }
                Group {
                    if let name = ride.line.operatorName { Text(name).foregroundStyle(.quiet) }
                    if takesBicycle { Text("Bici ammessa") }
                    if let trouble { Text(trouble).fontWeight(.semibold).foregroundStyle(.canceled) }
                    if let age = age() { Text(age) }
                    if let motion = model.motions[ride.id] {
                        Text(whereabouts(of: motion))
                        VehicleAge(motion: motion)
                    }
                }
                .font(.footnote)
            }
            .padding(.top, Rail.padding)
        }
    }

    private var more: some View {
        FlowLayout(spacing: 20, lineSpacing: 0) {
            let duration = Texts.duration(.seconds(leg.minutes * 60))
            let spokenDuration = Texts.spokenDuration(minutes: leg.minutes)
            // As people count under the ground: the one where they get off is the last.
            let stops = ride.passes.count { !$0.isSkipped } + 1
            let title = String(localized: "\(stops) fermate, \(duration)")
            let spoken = String(localized: "\(stops) fermate, \(spokenDuration)")
            if ride.passes.isEmpty {
                Text(title).font(.subheadline).frame(minHeight: 44).accessibilityLabel(spoken)
            } else {
                DetailButton(title: title, spoken: spoken, detail: .stops(index), model: model)
            }
            if !journey.isBehindOrLost(index, at: model.now) {
                DetailButton(
                    title: String(localized: "Altre partenze"),
                    spoken: OtherDepartureRow.heading(of: ride.line),
                    detail: .departures(index), model: model)
            }
        }
    }

    private var arrival: some View {
        LegButton(index: index, journey: journey, model: model, spoken: spokenArrival) {
            StopText(
                name: leg.to.name, day: leg.arrival.best.day(from: model.now, after: leg.departure.best),
                note: ride.refusal == .endSkipped
                    ? Text("Non ferma qui").foregroundStyle(.canceled) : newPlatform(of: leg.to),
                clock: leg.arrival.best.clock, delay: ride.delay(of: leg.arrival, seenAt: ride.arrivalKnownAt, now: model.now),
                isCanceled: isCanceled || ride.refusal == .endSkipped
            )
            .padding(.vertical, Rail.padding)
        }
    }

    private func newPlatform(of end: LegEnd) -> Text? {
        end.newPlatform.map { Text(verbatim: $0.text(of: ride.line)).fontWeight(.semibold).foregroundStyle(.late) }
    }

    /// Where the vehicle stops first on a new day.
    private func day(ofPass index: Int) -> String? {
        let pass = ride.passes[index]
        let before = ride.passes[..<index].last { !$0.isSkipped }?.departure ?? leg.departure.best
        return pass.isSkipped ? nil : pass.departure.day(from: model.now, after: before)
    }

    private var isCanceled: Bool { ride.refusal == .canceled || ride.refusal == .unknown }

    /// Why nobody can take it.
    private var trouble: String? {
        switch ride.refusal {
        case .canceled: String(localized: "Corsa cancellata")
        case .unknown: String(localized: "Corsa non più negli orari")
        case .startSkipped: String(localized: "Non ferma a \(leg.from.name)")
        case .endSkipped: String(localized: "Non ferma a \(leg.to.name)")
        case .missed, nil:
            // After another ride it is a change that is lost, and the row of the change says it.
            journey.obstacle?.ride == index && journey.change(before: index) == nil
                ? String(localized: "Ormai è tardi per questa corsa") : nil
        }
    }

    /// Only for who has a bicycle: nobody else needs a line more.
    private var takesBicycle: Bool { ride.takesBicycles == true && model.open.request.options.own?.mode == .bicycle }

    /// Only when this ride is older than the rest of the page.
    private func age(isSpoken: Bool = false) -> String? {
        guard case .unanswered = ride.state else { return nil }
        return String(localized: "Ultimo dato: \(Texts.age(of: ride.knownAt, now: model.now, isSpoken: isSpoken))")
    }

    private func whereabouts(of motion: VehicleMotion) -> String {
        // After its time only a new answer tells that it has still to come.
        if !ride.isGone, leg.departure.best.instant > model.now || model.isCurrent {
            return String(localized: "Non è ancora passato da \(leg.from.name)")
        }
        let stops = leg.stops
        // Until an answer says that it has left, it is not on its line.
        guard let next = motion.nextStop(at: model.now), stops.indices.contains(next) else {
            return String(localized: "Il mezzo è sulla mappa")
        }
        return String(localized: "Prossima fermata: \(stops[next].name)")
    }

    private var spokenDeparture: String {
        let delay =
            trouble ?? ride.delay(of: leg.departure, seenAt: ride.departureKnownAt, now: model.now)?.spoken
            ?? String(localized: "da orario")
        let moment = leg.departure.best.moment(from: model.now, after: isStart ? nil : journey.departure, isSpoken: true)
        let start = ride.refusal == .startSkipped ? nil : String(localized: "parte da \(leg.from.name) \(moment)")
        let motion = model.motions[ride.id]
        return [
            ride.name, start, delay, leg.from.newPlatform?.text(of: ride.line), ride.line.operatorName,
            takesBicycle ? String(localized: "Bici ammessa") : nil, age(isSpoken: true),
            motion.map(whereabouts), motion?.age(at: model.now, isSpoken: true),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }

    private var spokenArrival: String {
        let delay =
            ride.delay(of: leg.arrival, seenAt: ride.arrivalKnownAt, now: model.now)?.spoken ?? String(localized: "da orario")
        let parts: [String?] =
            switch ride.refusal {
            case .canceled, .unknown: [leg.to.name, trouble]
            case .endSkipped: [leg.to.name, String(localized: "non ferma qui")]
            case .startSkipped, .missed, nil:
                [
                    String(localized: "Scendi a \(leg.to.name)"),
                    leg.arrival.best.moment(from: model.now, after: leg.departure.best, isSpoken: true), delay,
                    leg.to.newPlatform?.text(of: ride.line),
                ]
            }
        return parts.compactMap(\.self).joined(separator: ", ")
    }
}

private struct PassRow: View {
    let pass: Ride.Pass
    /// Only when the stop before it is of another one.
    let day: String?
    let now: Date

    var body: some View {
        PairLayout(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pass.stop.name).strikethrough(pass.isSkipped).multilineTextAlignment(.leading)
                if let day { Text(day).font(.footnote) }
                if pass.isSkipped { Text("Non ferma qui").font(.footnote).foregroundStyle(.canceled) }
            }
        } trailing: {
            StopTime(clock: pass.departure.clock, isLive: false, isBold: false, isCanceled: pass.isSkipped)
        }
        .padding(.vertical, Rail.padding)
        .foregroundStyle(pass.isSkipped || pass.departure.instant < now ? Color.quiet : .primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [pass.stop.name, day, pass.isSkipped ? String(localized: "non ferma qui") : pass.departure.spokenClock]
                .compactMap(\.self).joined(separator: ", "))
    }
}

// MARK: Walks and changes

private struct WalkRow: View {
    let index: Int
    let journey: Journey
    let model: JourneyModel

    private var leg: Leg { journey.legs[index] }

    var body: some View {
        let change = journey.change(at: index)
        PairLayout {
            LegButton(index: index, journey: journey, model: model, spoken: spoken(change)) {
                VStack(alignment: .leading, spacing: 3) {
                    if let change { ChangeText(change: change, journey: journey, now: model.now) }
                    if !leg.isNoWalk {
                        FlowLayout {
                            Image(systemName: "figure.walk")
                            Text(leg.minutes > 0 ? "\(Texts.duration(.seconds(leg.minutes * 60))) a piedi" : "A piedi")
                            Text(Texts.distance(Double(leg.distance))).padding(.leading, 4)
                            OnMapMark(isShown: model.legOnMap == index)
                            if let start = journey.start(ofWalk: index) { Text(start) }
                            if let pushed { Text(pushed) }
                        }
                        .font(change == nil ? .body : .footnote)
                    }
                }
                .padding(.vertical, Rail.padding)
            }
        } trailing: {
            if leg.needsDirections {
                let title = String(localized: "Indicazioni")
                let end = leg.endsAtDestination ? model.open.route.destination?.nameInText : leg.to.placeName
                DetailButton(
                    title: title, spoken: end.map { String(localized: "Indicazioni per \($0)") } ?? title,
                    detail: .directions(index), model: model)
            }
        }
        .on(Rail(below: .walk))
    }

    private func spoken(_ change: Journey.Change?) -> String {
        let walk =
            leg.minutes > 0
            ? String(localized: "\(Texts.spokenDuration(minutes: leg.minutes)) a piedi") : String(localized: "A piedi")
        let distance = Texts.distance(Double(leg.distance))
        let lines = change?.lines(in: journey, now: model.now, isSpoken: true) ?? []
        let way = leg.isNoWalk ? [] : [walk, distance, journey.start(ofWalk: index), pushed].compactMap(\.self)
        return (lines + way).joined(separator: ", ")
    }

    /// Who takes a bicycle on board and walks has it in hand.
    private var pushed: String? {
        journey.use == .onBoard ? String(localized: "con \(Mode.bicycle.ownShortName) a mano") : nil
    }
}

private struct DirectionRow: View {
    let direction: WalkDirection
    let line: Rail.Stroke

    var body: some View {
        PairLayout(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(direction.text)
                if let pushed = direction.pushed { Text(pushed).font(.footnote) }
            }
        } trailing: {
            Text(Texts.distance(Double(direction.distance))).font(.footnote).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.vertical, 6)
        .on(Rail(below: line))
        .accessibilityElement(children: .combine)
    }
}

/// How much time a change leaves, and in words when it is little.
private struct ChangeText: View {
    let change: Journey.Change
    let journey: Journey
    let now: Date

    var body: some View {
        let lines = change.lines(in: journey, now: now)
        VStack(alignment: .leading, spacing: 2) {
            Text(lines[0]).fontWeight(.medium).foregroundStyle(style)
            ForEach(lines.dropFirst(), id: \.self) { Text($0).font(.footnote) }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(change.lines(in: journey, now: now, isSpoken: true).joined(separator: ", "))
    }

    private var style: AnyShapeStyle {
        switch change.verdict {
        case .tight: AnyShapeStyle(.late)
        case .unsure where change.isInDoubt(in: journey, at: now): AnyShapeStyle(.late)
        case .lost: AnyShapeStyle(.canceled)
        case .safe, .unsure, nil: AnyShapeStyle(.foreground)
        }
    }
}

nonisolated extension Journey.Change {
    /// Whether the traveller got on is still a question. After a quarter of an hour it is a change like the others.
    fileprivate func isInDoubt(in journey: Journey, at now: Date) -> Bool { journey.doubtfulRide(at: now) == ride }

    fileprivate func lines(in journey: Journey, now: Date, isSpoken: Bool = false) -> [String] {
        func text(_ minutes: Int) -> String {
            isSpoken ? Texts.spokenDuration(minutes: minutes) : Texts.duration(.seconds(minutes * 60))
        }
        let minutes = journey.minutes(of: self).all
        switch verdict {
        case .tight:
            return [String(localized: "Cambio stretto: \(text(minutes))")] + next(in: journey, now: now, isSpoken: isSpoken)
        case .lost:
            let late = max(1, Int((-spare / 60).rounded(.up)))
            return [String(localized: "Coincidenza persa: arrivi \(text(late)) dopo la partenza")]
        case .unsure where isInDoubt(in: journey, at: now): return [String(localized: "Cambio incerto")]
        // By the times that are known the vehicle of an unsure one can have left first.
        case .safe,
            .unsure where minutes > 0:
            return [String(localized: "Cambio: \(text(minutes))")]
        // One of the two rides does not take place.
        case .unsure, nil: return [String(localized: "Cambio")]
        }
    }

    /// "Dopo questo, con lo stesso operatore: 10:42 (+3 min), da Ferrovia "E"". Without the arrival, which would be read as
    /// what a lost change costs: somebody else can leave before it.
    private func next(in journey: Journey, now: Date, isSpoken: Bool) -> [String] {
        guard let next = journey.next(insteadOfRideAt: ride, at: now) else { return [] }
        let (departure, delay) = (next.departure.best, next.delay(at: now))
        let time =
            isSpoken
            ? "\(departure.moment(from: now, isSpoken: true)), \(delay?.spoken ?? String(localized: "da orario"))"
            : [departure.day(from: now), departure.clock, delay.map { "(\($0.text))" }].compactMap(\.self)
                .joined(separator: " ")
        let text = String(localized: "Dopo questo, con lo stesso operatore: \(time)")
        return [[text, next.start(insteadOf: journey.legs[ride])].compactMap(\.self).joined(separator: ", ")]
    }
}

// MARK: Shared vehicles

extension Leg {
    /// Of what the traveller does by themselves: the dots of a walk, or the dashes of their vehicle.
    fileprivate var ownLine: Rail.Stroke { isOnOwnVehicle ? .own : .walk }
}

extension Rail.Stroke {
    fileprivate static let shared = Self.vehicle(Color(.systemGray2))
}

private struct SharedRow: View {
    let row: JourneyModel.Row
    let index: Int
    let rental: Rental
    let journey: Journey
    let model: JourneyModel

    private var leg: Leg { journey.legs[index] }

    var body: some View {
        let ring = Rail.Ring(color: Color(.systemGray2), isFilled: true)
        switch row {
        case .leg: departure.accessibilityAddTraits(.isHeader).on(Rail(above: .walk, ring: ring, below: .shared))
        case .more:
            OperatorButton(name: rental.systemName, link: rental.link, site: model.sites[rental.systemID])
                .labelStyle(.titleOnly).on(Rail(below: .shared))
        default: arrival.on(Rail(above: .shared, ring: ring, below: .walk))
        }
    }

    private var departure: some View {
        LegButton(index: index, journey: journey, model: model, spoken: spoken) {
            VStack(alignment: .leading, spacing: 6) {
                // In the street there is nothing but the vehicle.
                StopText(name: leg.from.placeName ?? rental.kind, clock: leg.departure.best.clock)
                FlowLayout {
                    Image(systemName: rental.mode.vehicleSymbol)
                    Text(verbatim: leg.from.placeName == nil ? rental.systemName : "\(rental.kind), \(rental.systemName)")
                    OnMapMark(isShown: model.legOnMap == index)
                }
                Text(verbatim: "\(Texts.duration(.seconds(leg.minutes * 60))), \(Texts.distance(Double(leg.distance)))")
                    .font(.subheadline)
                ForEach(facts, id: \.self) { Text($0).font(.footnote) }
            }
            .padding(.top, Rail.padding)
        }
    }

    private var arrival: some View {
        LegButton(index: index, journey: journey, model: model, spoken: spokenEnd) {
            StopText(
                name: leg.to.placeName ?? String(localized: "Lascia il mezzo"), note: docks.map(Text.init(verbatim:)),
                clock: leg.arrival.best.clock
            )
            .padding(.vertical, Rail.padding)
        }
    }

    private var docks: String? {
        if case .station(let id) = leg.to.kind { model.stations[id]?.docks } else { nil }
    }

    private var facts: [String] {
        [rental.rangeSentence, rental.price].compactMap(\.self)
    }

    private var spoken: String {
        ([
            rental.kind, rental.systemName, leg.from.placeName.map { String(localized: "da \($0)") },
            Texts.spokenDuration(minutes: leg.minutes), Texts.distance(Double(leg.distance)),
        ].compactMap(\.self) + facts).joined(separator: ", ")
    }

    private var spokenEnd: String {
        [
            leg.to.placeName.map { String(localized: "Lascia il mezzo a \($0)") } ?? String(localized: "Lascia il mezzo"),
            leg.arrival.best.spokenClock, docks,
        ].compactMap(\.self).joined(separator: ", ")
    }
}
