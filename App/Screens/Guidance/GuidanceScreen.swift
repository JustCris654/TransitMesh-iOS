import Guidance
import SwiftUI

/// The journey under way: one instruction, and what the traveller can correct. Read while walking, so it is large, and
/// nothing on it changes without a reason.
struct GuidanceScreen: View {
    @Environment(GuidanceService.self) private var guidance

    var body: some View {
        if let session = guidance.session {
            GuidanceList(session: session)
        } else {
            PanelList {
                Notice(
                    title: String(localized: "La guida si è fermata"), detail: String(localized: "Avviala di nuovo dal viaggio."),
                    symbol: "exclamationmark.circle")
            }
            .pageTitle(String(localized: "Guida"))
        }
    }
}

private struct GuidanceList: View {
    let session: GuidanceSession

    @Environment(GuidanceService.self) private var guidance
    @Environment(Router.self) private var router
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isEnding = false
    /// Where the page moves to. Only for a moment, until the list has its height.
    @State private var goal: Goal?
    private static let instruction = "instruction"

    private struct Goal: Equatable {
        var step: Step
        /// `nil`: the instruction.
        var way: GuidanceWays.Way.ID?
        /// Of the list. `nil`: as it was.
        var height: CGFloat?
    }

    private struct Step: Equatable {
        var toDo: GuidanceSession.Shown.ToDo?
        var corrections: Int
    }

    var body: some View {
        let shown = session.shown
        let ways = shown.ways.map { WaySection(ways: $0, choose: session.choose) }
        ScrollViewReader { list in
            // Of the same moment as the instruction: the ground changes together with it.
            PanelList(tint: shown.lineAboard?.tint) {
                Section {
                    // A list scrolls only to the rows of a `ForEach`.
                    ForEach([Self.instruction], id: \.self) { _ in
                        InstructionRow(words: shown.words, spoken: shown.spoken.whole)
                            .rowGround(shown.ground(isStrong: contrast == .increased))
                    }
                }
                Section { AnswerRows(session: session, shown: shown) }
                // What the traveller has to choose comes before what they may read.
                if shown.needsChoice { ways }
                if let news = shown.lastNews { Section { NewsRow(news: news) } }
                Section { if session.isRunning { LimitRows(limits: shown.limits) } }
                if !shown.needsChoice { ways }
                if let returning = session.returning {
                    ReturnSection(model: returning)
                    if let open = session.returnJourney {
                        Section {
                            NavigationLink(value: Page.journey(open)) {
                                Label("Apri il ritorno", systemImage: "arrow.turn.up.left").labelStyle(.square)
                            }
                        }
                    }
                }
                if shown.offersSearch, !shown.isOver {
                    Section {
                        Button("Cerca altri viaggi", systemImage: "magnifyingglass") {
                            router.show(Route(destination: session.source.route.destination))
                        }
                        .labelStyle(.square)
                    }
                }
                if let stops = shown.stops {
                    @Bindable var session = session
                    StopsSection(stops: stops, showsAll: $session.showsAllStops)
                }
                if !shown.isOver {
                    Section {
                        if shown.phase == .ready { Footnote("Guarda la strada e i cartelli prima del telefono.") }
                        AlertPermissionRows(permission: guidance.alerts.permission)
                    }
                }
            }
            // The only time that the page moves by itself: what to do now must be in sight. Also when that changes, as from
            // "Scendi alla prossima" to "Scendi qui", and after a tap far below the instruction, which is another one then.
            .onChange(of: Step(toDo: shown.toDo, corrections: session.corrections), initial: true) { old, new in
                let toDo = new.toDo
                guard toDo != nil || old.toDo == .choose || new.corrections != old.corrections else { return }
                // A panel that turning the phone makes again is as low as they have left it.
                if toDo != nil, toDo != old.toDo, router.height == .low { router.height = .half }
                goal = Goal(step: new, way: toDo == .choose ? shown.ways?.ways.first?.id : nil)
            }
            // Opened over a full panel, the list is as high as that until the panel is down, with every row in sight.
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                goal?.height = $0
            }
            .task(id: goal) {
                // The panel has another height at once, the list a moment later, and the instruction is taller too.
                guard let goal, (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
                withAnimation {
                    if let way = goal.way {
                        // No farther than it takes: over it is why they have to choose.
                        list.scrollTo(way)
                    } else {
                        // To its beginning: at a large text size it is taller than half a panel.
                        list.scrollTo(Self.instruction, anchor: .top)
                    }
                }
                if (try? await Task.sleep(for: .seconds(1))) != nil { self.goal = nil }
            }
        }
        // The rows of the stops join into one line.
        .environment(\.defaultMinListRowHeight, 1)
        // The page can outlive the session and its clock after arrival.
        .whileVisible(id: session.isRunning) {
            guard !session.isRunning, let returning = session.returning else { return nil }
            returning.check(at: .now)
            return .seconds(5)
        }
        .pageTitle(shown.words.short ?? shown.words.title, detail: shown.words.subtitle)
        .toolbar {
            if shown.isOver {
                Button("Chiudi") { close { router.path = [] } }.font(.row, weight: .semibold)
            } else {
                Button("Termina") { isEnding = true }
                    .font(.row, weight: .semibold)
                    .confirmationDialog("Vuoi terminare la guida?", isPresented: $isEnding, titleVisibility: .visible) {
                        Button("Termina la guida", role: .destructive) { close { router.path = router.path.dropLast() } }
                    } message: {
                        Text("Non riceverai più avvisi.")
                    }
            }
        }
    }

    private func close(_ leave: () -> Void) {
        guidance.end()
        leave()
    }
}

extension View {
    /// What the page tells besides its rows. For the view under all the pages: an alert can be what opens this one.
    func tells(_ told: GuidanceSession.Told?) -> some View {
        onChange(of: told) {
            if let told { VoiceOver.say(told.text, afterOthers: told.level == .touch) }
        }
        .sensoryFeedback(trigger: told) { _, told in
            switch told?.level {
            case .alert: .warning
            case .touch: .impact(weight: .light)
            case .written, nil: nil
            }
        }
    }
}

extension GuidanceSession.Shown {
    /// Of the instruction. Full colour only for what is not to be missed. `isStrong`: "Increase contrast". The colour of a
    /// line promises only 4.5:1.
    fileprivate func ground(isStrong: Bool) -> RowGround {
        switch words.alert {
        case .leave: .full(nil)
        case .getOff: .full(isStrong ? nil : lineAboard)
        case nil: lineAboard.map { .tint($0.tint) } ?? .neutral
        }
    }

    /// What the traveller has to do at once.
    fileprivate enum ToDo: Equatable {
        /// What the instruction says.
        case act(String)
        /// How to go on.
        case choose
    }

    fileprivate var toDo: ToDo? { words.isAlert ? .act(words.title) : needsChoice ? .choose : nil }
    /// The journey does not go on before they choose.
    fileprivate var needsChoice: Bool { ways?.areNeeded == true }
}

/// One element for VoiceOver, with one sentence.
private struct InstructionRow: View {
    let words: GuidanceWords
    let spoken: String

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    // Half a panel has the room of three large lines: what to do comes first.
                    if !textSize.isAccessibilitySize { context }
                    if let line = words.line {
                        HStack {
                            LineBadge(line: line)
                            if let number = words.trainNumber { Text(number).font(.detail) }
                        }
                    }
                    Text(words.title).font(words.isAlert ? .actNow : .instruction)
                }
                Spacer(minLength: 0)
                if words.line == nil, !textSize.isAccessibilitySize {
                    // Taller than a short title, without a gap under that.
                    Image(systemName: words.symbol).font(.actNow).frame(height: 0, alignment: .top)
                }
            }
            // Under the symbol too: that of an alert is the name of a stop, and has to fit.
            if let figure = words.figure {
                if words.isAlert { StopToFind(name: figure) } else { Text(figure).font(.figure) }
            }
            if textSize.isAccessibilitySize { context }
            if !words.details.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(words.details, id: \.self) { DetailText(detail: $0) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits([.isHeader, .updatesFrequently])
    }

    @ViewBuilder private var context: some View {
        if let context = words.context { Text(context).font(.detail) }
    }
}

/// The name of the stop where to get off, as large as its widest word fits: "MONTEBELLUNA" would break inside the word. It
/// does not grow with the text for the same reason.
private struct StopToFind: View {
    let name: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([TextRole.getOff, .figure], id: \.self) { role in
                Text(name).font(role).keepsWords(of: name, in: role)
            }
            Text(name).font(.actNow).frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

private struct DetailText: View {
    let detail: GuidanceWords.Detail

    var body: some View {
        // One under the other when they do not fit.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) { content }
            VStack(alignment: .leading, spacing: 2) { content }
        }
    }

    @ViewBuilder private var content: some View {
        Text(detail.text)
        if let delay = detail.delay {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if !delay.isOld { LiveSymbol() }
                DelayText(delay: delay)
            }
        }
    }
}

/// What the traveller knows better than the guide.
private struct AnswerRows: View {
    let session: GuidanceSession
    let shown: GuidanceSession.Shown

    var body: some View {
        if let asked = shown.asked {
            Text(asked.text).font(.row, weight: .semibold).frame(minHeight: 34)
            if asked.options.isEmpty {
                Button("Sì", systemImage: "checkmark", action: session.confirm).labelStyle(.square)
            } else {
                ForEach(asked.options, id: \.self) { option in
                    Button {
                        session.place(option.placement)
                    } label: {
                        Text(option.text).frame(minHeight: 34)
                    }
                }
            }
        }
        if shown.asked?.options.isEmpty ?? true {
            ForEach(shown.answers, id: \.self) { answer in
                Button(answer.text, systemImage: answer.symbol) { session.tap(answer) }.labelStyle(.square)
            }
        }
        if session.canUndo {
            Button("Annulla", systemImage: "arrow.uturn.backward", action: session.undo).labelStyle(.square)
        }
    }
}

extension Answer {
    fileprivate var symbol: String {
        switch self {
        case .alreadyAboard, .aboard, .stillAboard: "arrow.right.to.line"
        case .atStop, .stillAtStop: "mappin.and.ellipse"
        case .waitingForNext: "clock"
        case .gotOff: "figure.walk"
        case .search: "magnifyingglass"
        }
    }
}

/// Who did not see it change reads it here.
private struct NewsRow: View {
    let news: GuidanceSession.Shown.LastNews

    var body: some View {
        Label {
            Text(news.words.whole).accessibilityLabel(news.spoken.whole)
            Ticking { now in
                Text(Texts.age(of: news.at, now: now))
                    .accessibilityLabel(Texts.age(of: news.at, now: now, isSpoken: true))
            }
            .foregroundStyle(.quiet)
        } icon: {
            Image(systemName: "info.circle").foregroundStyle(Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How the alerts can be heard. The app does not know the silent switch.
private struct AlertPermissionRows: View {
    let permission: GuidanceAlerts.Permission?

    @Environment(\.openURL) private var openURL

    var body: some View {
        switch permission {
        case .notAsked, .refused: row("Ti avviso solo con l'app aperta")
        case .late: row("Gli avvisi arrivano tardi, con il riepilogo programmato")
        case .silent: row("Gli avvisi non hanno suono")
        case .normal:
            footnote
            Footnote("Con una Full Immersion attiva arrivano in silenzio, se non consenti TransitMesh.")
        case .urgent: footnote
        case nil: EmptyView()
        }
    }

    private var footnote: some View {
        Footnote(
            "Gli avvisi suonano come le altre notifiche. In silenzioso vibrano solo se la vibrazione è attiva nelle Impostazioni."
        )
    }

    @ViewBuilder private func row(_ text: LocalizedStringKey) -> some View {
        AttentionLabel(symbol: "bell.slash") { Text(text) }
            .accessibilityElement(children: .combine)
            .rowGround(.attention)
        Button("Impostazioni", systemImage: "gearshape") { openURL(.settingsOfTheApp) }.labelStyle(.square)
    }
}

private struct Footnote: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View { Text(text).font(.detail).foregroundStyle(.quiet).rowGround(.panel) }
}

/// What the guide cannot do now, and why.
private struct LimitRows: View {
    let limits: [GuidanceSession.Shown.Limit]

    @Environment(LocationService.self) private var location
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch location.permission {
        case .precise: EmptyView()
        case .approximate:
            row(Text("Con la posizione approssimativa non posso seguirti."))
            Button("Usa quella esatta", systemImage: "location") { Task { await location.requestForGuidance() } }
                .labelStyle(.square)
        // As after "Consenti una volta", once the app has started again.
        case .notAsked:
            row(Text("Senza la posizione seguo l'orario e i tuoi tocchi, finché l'app è aperta."))
            Button("Consenti la posizione", systemImage: "location") { Task { await location.requestForGuidance() } }
                .labelStyle(.square)
        case .denied:
            row(Text("Posizione non consentita: seguo l'orario e i tuoi tocchi, finché l'app è aperta."))
            Button("Impostazioni", systemImage: "gearshape") { openURL(.settingsOfTheApp) }
                .labelStyle(.square)
        }
        ForEach(limits.filter { !$0.isAboutPosition || location.permission == .precise }, id: \.self) { limit in
            row(Text(limit.text), symbol: limit.symbol)
        }
    }

    private func row(_ text: Text, symbol: String = "location.slash") -> some View {
        AttentionLabel(symbol: symbol) { text }
            .accessibilityElement(children: .combine)
            .rowGround(.attention)
    }
}
