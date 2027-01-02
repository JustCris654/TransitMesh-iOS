import Domain
import SwiftUI

struct JourneysScreen: View {
    let model: JourneysModel
    @Environment(Router.self) private var router
    @State private var id = UUID()
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        // The page goes with the clock, and a sheet of the view that does so is made again each time: a finger that is on an
        // open menu of it at that moment loses its tap.
        JourneysPage(model: model, wheels: sheet.only { $0 != .options && hasRoom }, show: show)
            .onAppear { model.views.append(id) }
            .onDisappear { model.views.removeAll { $0 == id } }
            .sheet(item: sheet.only { $0 == .options || !hasRoom }) { sheet in
                if sheet == .options {
                    OptionsSheet(model: model)
                } else {
                    TimeSheet(model: model, choice: sheet)
                }
            }
    }

    /// For the wheels next to their button. Elsewhere they are a sheet, and of the page: with large text a phone on its side
    /// has no place for the row of the button, and a row that the list does not make presents nothing.
    private var hasRoom: Bool { width == .regular && height == .regular }

    private var sheet: Binding<JourneysModel.Sheet?> {
        Binding {
            model.sheet
        } set: {
            // The phone was turned, and nobody has closed the sheet: the new view shows it again.
            let isReplaced = model.views.contains(id) && model.views.last != id
            if !isReplaced { model.sheet = $0 }
        }
    }

    private func show(_ time: JourneyRequest.Time) {
        var route = model.route
        route.time = time
        router.show(route)
    }
}

private struct JourneysPage: View {
    let model: JourneysModel
    /// Open next to the button of the time.
    let wheels: Binding<JourneysModel.Sheet?>
    let show: (JourneyRequest.Time) -> Void
    @Environment(Router.self) private var router

    var body: some View {
        PanelList {
            Section {
                EndsRow(route: model.route, positionDetail: positionDetail)
                ChoicesRow(model: model, wheels: wheels.only { $0 != .stay }, chooseTime: show).rowGround(.panel)
                if model.route.origin != nil, model.route.destination != nil {
                    StayButton(model: model)
                        .popover(item: wheels.only { $0 == .stay }) {
                            TimeSheet(model: model, choice: $0).presentationCompactAdaptation(.popover)
                        }
                        .rowGround(.panel)
                }
                if let vehicle = model.awayVehicle {
                    AwayVehicleRow(
                        mode: vehicle.mode, text: vehicle.text, canBeFetched: vehicle.canBeFetched,
                        action: vehicle.canBeFetched ? fetchVehicle : hasVehicle
                    )
                    .labelStyle(.aligned)
                    .rowGround(.neutral, isAlone: true)
                }
            }
            results
        }
        .remembersScroll(model.scroll, rows: model.journeys.map(\.id))
        .pageTitle(String(localized: "Viaggi"), detail: age, failure: failure, receivedAt: model.receivedAt)
        .toolbar {
            if model.receivedAt != nil, model.isSearching {
                ProgressView()
            } else if model.isOld {
                Button("Aggiorna", action: model.searchAgain).font(.row, weight: .semibold)
            }
        }
        .whileVisible { model.tick() }
        .whileVisible(id: model.query) { await model.search() }
        .whileVisible(id: model.earlier) { await load(.earlier) }
        .whileVisible(id: model.later) { await load(.later) }
        // The one that the traveller opens is on the map also after coming back.
        .onChange(of: router.path.last) { _, page in
            if case .journey(let open) = page { model.showOnMap(open.journey.id) }
            // Command-F opens the search also over an open sheet.
            if page != .journeys(model.route) { model.sheet = nil }
        }
    }

    private func fetchVehicle() {
        var route = model.route
        route.isWithoutVehicle = false
        router.show(route)
    }

    private func hasVehicle() {
        model.takeBack()
        guard model.route.isWithoutVehicle != nil else { return }
        var route = model.route
        route.isWithoutVehicle = nil
        router.show(route)
    }

    private func load(_ side: JourneyPlan.Side) async -> Duration? {
        await model.loadMore(on: side)
        return nil
    }

    /// In the bar, where it is in sight wherever the list is.
    private var age: String? {
        guard model.isOld, let receivedAt = model.receivedAt else { return nil }
        return String(localized: "Aggiornato \(Texts.age(of: receivedAt, now: model.now))")
    }

    /// How much to trust the own position.
    private var positionDetail: String? {
        guard let position = model.position else { return nil }
        let details = [
            model.isPositionOld ? String(localized: "Trovata \(Texts.age(of: position.measuredAt, now: model.now))") : nil,
            position.accuracy > 200 ? String(localized: "Approssimativa, entro \(Texts.distance(position.accuracy))") : nil,
        ].compactMap(\.self)
        return details.isEmpty ? nil : details.joined(separator: ". ")
    }

    private var failure: BackendError? {
        if case .failed(let failure) = model.problem { failure } else { nil }
    }

    // MARK: Results

    @ViewBuilder private var results: some View {
        if model.route.destination == nil {
            Notice(
                title: String(localized: "Dove vuoi andare?"), symbol: "mappin.and.ellipse",
                actionTitle: "Scegli la destinazione", action: chooseDestination)
        } else if model.route.origin == nil {
            Notice(
                title: String(localized: "Da dove parti?"), symbol: "smallcircle.filled.circle",
                actionTitle: "Scegli la partenza", action: chooseOrigin)
        } else if !model.query.isPositionAllowed {
            PositionNotice(location: model.location, choose: choosePosition)
        } else if let trips = model.roundTrips {
            RoundTripRows(model: model, trips: trips, failure: failure)
        } else if let plan = model.plan {
            if plan.journeys.isEmpty {
                NothingFound(model: model, plan: plan, show: show)
            } else {
                list(plan)
            }
        } else if let problem = model.problem {
            notice(problem)
        } else {
            SearchingRows()
        }
    }

    private func list(_ plan: JourneyPlan) -> some View {
        Section {
            if let failure {
                FailureRow(failure: failure, receivedAt: plan.receivedAt, retry: model.searchAgain)
            }
            if !plan.silentFeeds.isEmpty { JourneyMissingRow(text: model.feedNames.silence(of: plan.silentFeeds)) }
            let ended = model.ended
            if !ended.isEmpty {
                endedRow(ended)
            } else if model.hasOnlyLongWalks, plan.silentFeeds.isEmpty {
                JourneyMissingRow(
                    text: String(localized: "Per questo orario non ho trovato mezzi pubblici. Qualche corsa può mancare."))
            }
            if let vehicle = model.vehicleLeftBehind {
                JourneyMissingRow(text: String(localized: "Nessuno di questi viaggi passa a prendere \(vehicle.ownName)"))
            }
            if model.isTooLate { tooLate }
            MoreRow(side: .earlier, model: model)
            ForEach(plan.journeys) { journey in
                let summary = JourneySummary(
                    journey, label: model.labels[journey.id], hasLeft: model.hasLeft(journey), time: model.time, now: model.now)
                JourneyLink(journey: journey, model: model) {
                    JourneyRow(journey: summary, isOnMap: model.shown == journey.id, isOld: model.isFailedAndOld)
                }
                // From the ends of the journey to the answer in one step.
                .accessibilityAddTraits(journey.id == plan.journeys.first?.id ? .isHeader : [])
                .reportsScroll(journey.id, to: model.scroll)
                .rowGround(.neutral, isAlone: true)
            }
            MoreRow(side: .later, model: model)
            // It is true every day, and can be of trains that do not go there: it may not take the place of a journey.
            let others = plan.expiredFeeds.filter { !ended.contains($0) }
            if !others.isEmpty { JourneyMissingRow(text: model.feedNames.absence(of: others)) }
        } footer: {
            if model.problem == nil { AgeText(receivedAt: plan.receivedAt) }
        }
    }

    /// Quiet, but over the journeys: they are not all that goes there.
    @ViewBuilder private func endedRow(_ feeds: [String]) -> some View {
        let absence = model.feedNames.absence(of: feeds)
        if let time = model.timeBeforeEnd {
            let day = time.day(from: model.now)
            PairLayout {
                MissingLabel(text: String(localized: "\(absence). Ci sono fino a \(day)."))
            } trailing: {
                Button {
                    show(time)
                } label: {
                    Text("Cerca").foregroundStyle(.tint).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Cerca \(day)")
                .accessibilityInputLabels(["Cerca"])
            }
            .rowGround(.attention)
        } else {
            JourneyMissingRow(text: absence)
        }
    }

    private var tooLate: some View {
        PairLayout {
            AttentionLabel(symbol: "clock") { Text(JourneysModel.tooLate) }.labelStyle(.aligned)
        } trailing: {
            Button {
                if model.time == .now { model.searchAgain() } else { show(.now) }
            } label: {
                Text(model.wayOut).foregroundStyle(.tint).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
        }
        .rowGround(.attention)
    }

    @ViewBuilder private func notice(_ problem: JourneysModel.Problem) -> some View {
        switch problem {
        case .positionNotFound:
            Notice(
                title: problem.title,
                detail: String(localized: "Al chiuso o sotto terra può succedere."), symbol: "location.slash",
                action: model.searchAgain, others: [.init(title: "Scegli un altro punto", run: choosePosition)])
        case .sameEnds:
            Notice(
                title: problem.title,
                detail: String(localized: "Tra i due ci sono meno di 50 metri."), symbol: "mappin.and.ellipse",
                actionTitle: "Cambia la destinazione", action: chooseDestination)
        case .failed(.outsideCoverage(let end?)):
            Notice(
                title: problem.title,
                detail: String(localized: "Per ora c'è solo l'Italia."), symbol: "map",
                actionTitle: end == .origin ? "Cambia la partenza" : "Cambia la destinazione",
                action: end == .origin ? chooseOrigin : chooseDestination)
        case .failed(.dateOutOfRange(let days)):
            noTimetables(but: days)
        case .failed(.unsupported) where model.route.minimumStay != nil:
            Notice(
                title: String(localized: "Questo server non supporta l'andata e il ritorno"),
                symbol: "arrow.left.arrow.right", actionTitle: "Solo andata", action: { router.show(model.oneWay) })
        case .failed(let failure):
            Notice(failure: failure, retry: model.searchAgain)
        }
    }

    /// `days`: from the first to the last one that has a timetable, when they are known.
    private func noTimetables(but days: ClosedRange<String>?) -> some View {
        let asked = model.request?.time ?? model.time
        let near = days.flatMap(asked.moved)
        let day = near?.day(from: model.now) ?? ""
        let detail = near.map {
            $0.date > asked.date
                ? String(localized: "Ci sono orari da \(day).") : String(localized: "Ci sono orari fino a \(day).")
        }
        var actions: [Notice.Action] = []
        // Those of a server that nobody updates can all be over.
        if let near, near.date >= Calendar.italy.startOfDay(for: model.now) {
            actions.append(.init(title: "Cerca \(day)") { show(near) })
        }
        if model.time != .now { actions.append(.init(title: "Parti ora") { show(.now) }) }
        return Notice(
            title: BackendError.dateOutOfRange(days).title, detail: detail ?? String(localized: "Prova un giorno più vicino."),
            symbol: "calendar", others: actions)
    }

    private func chooseOrigin() { router.path.append(.search(.newOrigin(of: model.route))) }
    private func chooseDestination() { router.path.append(.search(.newDestination(of: model.route))) }
    /// Instead of the own position, at whichever end it is.
    private func choosePosition() { model.route.origin == .ownPosition ? chooseOrigin() : chooseDestination() }
}

// MARK: Ends and choices

/// All the symbols of the page in one column. The style of a list gives them one that is as wide as the row wants.
private struct AlignedLabelStyle: LabelStyle {
    @ScaledMetric private var column = 24

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.frame(width: column).accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == AlignedLabelStyle {
    fileprivate static var aligned: AlignedLabelStyle { AlignedLabelStyle() }
}

private struct EndsRow: View {
    let route: Route
    let positionDetail: String?
    @Environment(Router.self) private var router
    @ScaledMetric private var column = 24

    var body: some View {
        PairLayout {
            VStack(alignment: .leading, spacing: 0) {
                EndButton(
                    end: route.origin, positionDetail: positionDetail, symbol: "smallcircle.filled.circle", role: "Partenza",
                    missing: "Scegli la partenza", goal: .newOrigin(of: route))
                Divider().padding(.leading, column + 8)
                EndButton(
                    end: route.destination, positionDetail: positionDetail, symbol: "mappin.circle", role: "Arrivo",
                    missing: "Scegli la destinazione", goal: .newDestination(of: route))
            }
            .layoutPriority(1)
        } trailing: {
            Button {
                var back = route
                (back.origin, back.destination) = (route.destination, route.origin)
                router.show(back)
            } label: {
                Label("Scambia partenza e arrivo", systemImage: "arrow.up.arrow.down")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(route.origin == nil && route.destination == nil)
        }
        .listRowInsets(.vertical, 2)
    }
}

private struct EndButton: View {
    let end: Route.End?
    let positionDetail: String?
    let symbol: String
    let role: LocalizedStringKey
    let missing: LocalizedStringKey
    let goal: SearchGoal
    @Environment(Router.self) private var router

    var body: some View {
        // Not a link: a tap on a row of a list follows all the links that it has, and the second end would open over the first.
        Button {
            router.path.append(.search(goal))
        } label: {
            HStack {
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        if let end {
                            Text(end.title).font(.row, weight: .semibold)
                            if let detail { Text(detail).font(.detail).foregroundStyle(.quiet) }
                        } else {
                            Text(missing).foregroundStyle(.tint)
                        }
                    }
                } icon: {
                    Image(systemName: end == .ownPosition ? "location.fill" : symbol)
                }
                .labelStyle(.aligned)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .getsFocusBack { $0 == .search(goal) }
        .accessibilityLabel(role)
        .accessibilityInputLabels([end.map { Text($0.title) } ?? Text(missing), Text(role)])
        .accessibilityValue([end?.title ?? String(localized: "da scegliere"), detail].compactMap(\.self).joined(separator: ", "))
    }

    private var detail: String? {
        if end == .ownPosition { return positionDetail }
        // "Roma Termini, Roma" says it twice.
        return end?.locality.flatMap { end?.title.localizedStandardContains($0) == true ? nil : $0 }
    }
}

nonisolated extension Route.End {
    var title: String {
        switch self {
        case .ownPosition: String(localized: "La mia posizione")
        case .chosen(.point(_, let address?)): String(localized: "Vicino a \(address.name)")
        case .chosen(let end): end.name ?? String(localized: "Punto sulla mappa")
        }
    }

    var locality: String? { if case .chosen(let end) = self { end.locality } else { nil } }
}

/// When, and how: what is on is in the text of the button.
private struct ChoicesRow: View {
    let model: JourneysModel
    /// Open next to the button of the time.
    let wheels: Binding<JourneysModel.Sheet?>
    let chooseTime: (JourneyRequest.Time) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                time.fixedSize()
                options.fixedSize()
            }
            VStack(alignment: .leading, spacing: 4) {
                time
                options
            }
        }
        .buttonStyle(.borderless)
        .listRowInsets(.vertical, 0)
    }

    private var time: some View {
        TimeMenu(model: model)
            .popover(item: wheels) {
                TimeSheet(model: model, choice: $0)
                    // In a window that gets narrow the panel becomes a sheet: a popover that became one too would keep it away.
                    .presentationCompactAdaptation(.popover)
            }
    }

    private var options: some View {
        Button {
            model.sheet = .options
        } label: {
            let changes = model.wanted.changes
            ChoiceLabel(
                text: changes.isEmpty
                    ? String(localized: "Opzioni") : String(localized: "Opzioni: \(changes.joined(separator: ", "))"),
                symbol: "slider.horizontal.3")
        }
    }
}

/// The page and the row go with the clock, and a menu that they made would be made again each time, also while it is open: a
/// finger that is on it at that moment loses its tap. So here only the label knows the clock.
private struct TimeMenu: View {
    let model: JourneysModel
    @Environment(Router.self) private var router

    var body: some View {
        Menu {
            // Not a picker: the time that is on can be changed too.
            choice("Parti ora", isOn: model.time == .now) {
                var route = model.route
                route.time = .now
                if model.time != .now { router.show(route) }
            }
            choice("Parti alle…", isOn: model.time.isDeparture) { open(.departure) }
            choice("Arriva entro…", isOn: model.time.isArrival) { open(.arrival) }
        } label: {
            TimeLabel(model: model)
        }
    }

    private func choice(_ title: LocalizedStringKey, isOn: Bool, _ choose: @escaping () -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: { _ in choose() }))
    }

    private func open(_ sheet: JourneysModel.Sheet) {
        model.draft =
            switch model.time {
            case .departure(let date) where date > .now, .arrival(let date) where date > .now: date
            // The next five minutes: a time that is nearly gone is not worth a choice.
            default: Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 300).rounded(.up) * 300)
            }
        model.sheet = sheet
    }
}

private struct TimeLabel: View {
    let model: JourneysModel

    var body: some View { ChoiceLabel(text: model.time.text(from: model.now), symbol: "clock", opensMenu: true) }
}

private struct ChoiceLabel: View {
    let text: String
    let symbol: String
    var opensMenu = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).imageScale(.small).accessibilityHidden(true)
            // The time is always whole. Of many options the first ones are enough: the sheet has them all.
            Text(text).lineLimit(opensMenu ? nil : 3).multilineTextAlignment(.leading)
            if opensMenu { Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true) }
        }
        .inChip()
    }
}

extension Binding<JourneysModel.Sheet?> {
    /// `nil` for the sheets that are shown somewhere else. Only who shows one can close it.
    fileprivate func only(_ isHere: @escaping (JourneysModel.Sheet) -> Bool) -> Self {
        Self {
            wrappedValue.flatMap { isHere($0) ? $0 : nil }
        } set: { sheet in
            if wrappedValue.map(isHere) == true { wrappedValue = sheet }
        }
    }
}

// MARK: Rows

struct JourneyLink<Label: View>: View {
    let journey: Journey
    let model: JourneysModel
    var visit: Visit?
    @ViewBuilder let label: () -> Label
    @Environment(Router.self) private var router

    var body: some View {
        if let request = model.request {
            let open = OpenJourney(journey: journey, request: request, route: model.route, visit: visit)
            NavigationLink(value: Page.journey(open), label: label)
                .navigationLinkIndicatorVisibility(.hidden)
                // Another departure that was taken on its page has made it another journey.
                .getsFocusBack {
                    if case .journey(let open) = $0 { journey.id == model.opened ?? open.journey.id } else { false }
                }
                .swipeActions { showOnMap }
                .contextMenu { showOnMap }
        }
    }

    private var showOnMap: some View {
        Button("Mostra sulla mappa", systemImage: "map") {
            model.showOnMap(journey.id)
            if router.height == .full { router.height = .half }
        }
        .tint(.accentColor)
    }
}

/// "Prima" over the journeys, "Dopo" under them.
private struct MoreRow: View {
    let side: JourneyPlan.Side
    let model: JourneysModel

    var body: some View {
        if model.offersMore(on: side) {
            switch model.more(on: side) {
            case .offered:
                Button {
                    model.askMore(on: side)
                } label: {
                    label.frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .listRowInsets(.vertical, 0)
                .rowGround(.panel)
            case .loading:
                HStack(spacing: 10) {
                    label
                    ProgressView()
                }
                .foregroundStyle(.quiet)
                .frame(maxWidth: .infinity, minHeight: 44)
                .listRowInsets(.vertical, 0)
                .rowGround(.panel)
            case .failed(let failure):
                PairLayout {
                    AttentionLabel(symbol: failure.symbol) { Text(failure.title) }.labelStyle(.aligned)
                } trailing: {
                    Button {
                        model.askMore(on: side)
                    } label: {
                        Text("Riprova").foregroundStyle(.tint).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                }
                .rowGround(.attention)
            case .ended:
                Text(side == .earlier ? "Nessun altro viaggio nelle 12 ore prima" : "Nessun altro viaggio nelle 12 ore dopo")
                    .font(.detail)
                    .frame(maxWidth: .infinity)
                    .rowGround(.panel)
            }
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            Image(systemName: side == .earlier ? "chevron.up" : "chevron.down").imageScale(.small)
            Text(side == .earlier ? "Prima" : "Dopo")
        }
        .font(.row, weight: .semibold)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(side == .earlier ? "Viaggi prima" : "Viaggi dopo")
    }
}

/// The journeys that are here are right, but others can be missing.
struct JourneyMissingRow: View {
    let text: String

    var body: some View { MissingLabel(text: text).rowGround(.attention) }
}

private struct MissingLabel: View {
    let text: String

    var body: some View {
        AttentionLabel(symbol: "exclamationmark.circle") { Text(text).font(.detail) }.labelStyle(.aligned)
    }
}

// MARK: Nothing to show

private struct SearchingRows: View {
    var body: some View {
        LoadingRows(text: "Cerco i viaggi") { _ in
            JourneyRow(journey: .placeholder).rowGround(.neutral, isAlone: true)
        }
    }
}

/// The own position is an end of the route, and the app may not know it.
private struct PositionNotice: View {
    let location: LocationService
    let choose: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        if location.permission == .denied {
            Notice(
                title: String(localized: "Posizione non consentita"),
                detail: String(localized: "Scegli un altro punto, o consentila a TransitMesh nelle Impostazioni."),
                symbol: "location.slash", actionTitle: "Scegli un altro punto", action: choose,
                others: [.init(title: "Impostazioni", run: openSettings)])
        } else {
            Notice(
                title: String(localized: "Serve la tua posizione"),
                detail: String(localized: "Solo per cercare questo viaggio."), symbol: "location",
                actionTitle: "Usa la mia posizione", action: location.request,
                others: [.init(title: "Scegli un altro punto", run: choose)])
        }
    }

    private func openSettings() {
        if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
    }
}

/// The server has answered that there is no journey: until when it has looked, and what can change the answer.
private struct NothingFound: View {
    let model: JourneysModel
    let plan: JourneyPlan
    let show: (JourneyRequest.Time) -> Void

    var body: some View {
        let title = model.feedNames.nothing(in: plan)
        if !plan.silentFeeds.isEmpty {
            Notice(
                title: title, detail: BackendError.timetablesUnavailable.detail,
                symbol: "exclamationmark.circle", action: model.searchAgain, others: wider)
        } else if !plan.expiredFeeds.isEmpty {
            Notice(
                title: title, detail: reach, symbol: "calendar",
                others: beforeEnd + atOnce + further + wider)
        } else {
            Notice(
                title: title, detail: reach, symbol: "clock",
                others: further + atOnce + wider)
        }
    }

    /// Where an arrival cannot be made, there may be an earlier one.
    private var side: JourneyPlan.Side { model.time.isArrival ? .earlier : .later }

    /// Every departure from now on that could arrive in time was looked at: before them there are only those that have left.
    private var isAllSeen: Bool {
        guard side == .earlier, let request = model.request else { return false }
        return plan.horizon(of: request) <= model.now
    }

    private var reach: String? {
        guard let request = model.request else { return nil }
        if isAllSeen { return String(localized: "Ho cercato da adesso: nessuna partenza arriva in tempo.") }
        let limit = ServiceTime(chosen: plan.horizon(of: request))
        // The day apart: inside the sentence "domani" and "20 ott" want other words before them.
        let moment = limit.clock + (limit.day(from: model.now).map { " (\($0))" } ?? "")
        return side == .later
            ? String(localized: "Ho cercato partenze fino alle \(moment).")
            : String(localized: "Ho cercato partenze dalle \(moment).")
    }

    private var further: [Notice.Action] {
        isAllSeen ? [] : [.init(title: side == .later ? "Cerca più tardi" : "Cerca prima") { model.lookFurther(on: side) }]
    }

    private var atOnce: [Notice.Action] { model.time == .now ? [] : [.init(title: "Parti ora") { show(.now) }] }

    private var beforeEnd: [Notice.Action] {
        model.timeBeforeEnd.map { time in [.init(title: "Cerca \(time.day(from: model.now))") { show(time) }] } ?? []
    }

    /// The options that leave journeys out.
    private var wider: [Notice.Action] {
        let (preferences, options) = (model.preferences, model.preferences.options)
        var actions: [Notice.Action] = []
        if let walk = JourneyOptions.walks.first(where: { $0 > options.maxWalk }), options.maxWalk < 3000 {
            actions.append(.init(title: "Cammina fino a \(Texts.distance(Double(walk)))") { preferences.options.maxWalk = walk })
        }
        if !options.avoided.isEmpty { actions.append(.init(title: "Usa tutti i mezzi") { preferences.options.avoided = [] }) }
        if options.maxChanges != nil { actions.append(.init(title: "Con più cambi") { preferences.options.maxChanges = nil }) }
        return actions
    }
}
