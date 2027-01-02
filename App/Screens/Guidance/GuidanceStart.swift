import Domain
import Guidance
import SwiftUI

extension View {
    /// "Avvia" in the bar at the bottom of an open journey.
    func offersGuidance(of model: JourneyModel) -> some View {
        modifier(GuidanceStart(model: model))
    }
}

private struct GuidanceStart: ViewModifier {
    let model: JourneyModel

    /// What the traveller reads before it starts, or why it does not.
    private enum Dialog: Hashable {
        case otherJourney(String?)
        case reason, denied, approximate
    }

    @Environment(GuidanceService.self) private var guidance
    @Environment(Router.self) private var router
    @Environment(LocationService.self) private var location
    @Environment(\.isPanelLow) private var isPanelLow
    @Environment(\.openURL) private var openURL
    @State private var dialog = Dialog.reason
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content
            .toolbar { ToolbarItem(placement: .bottomBar) { bar } }
            // A low panel has the room of one bar.
            .toolbarVisibility(isPanelLow ? .hidden : .automatic, for: .bottomBar)
            .alert(title, isPresented: $isAsking) {
                switch dialog {
                case .otherJourney:
                    Button("Avvia questo", action: ask)
                    Button("Annulla", role: .cancel) {}
                // One button: the questions of the system come after it, and there the traveller can say no.
                case .reason: Button("Continua", action: ask)
                case .denied, .approximate:
                    Button("Impostazioni") { openURL(.settingsOfTheApp) }
                    Button("Annulla", role: .cancel) {}
                }
            } message: {
                if let message { Text(message) }
            }
    }

    @ViewBuilder private var bar: some View {
        let journey = model.journey
        if let running = guidance.running, isGuided(running.source) {
            Button(action: router.showGuidance) {
                Text("Torna alla guida").font(.row, weight: .semibold).foregroundStyle(.onAccent)
            }
            .buttonStyle(.glassProminent)
        } else if !model.hasArrived, let startTime = Guide.opens(journey), let arrival = journey.arrival,
            model.now < arrival.instant
        {
            let opens = max(model.notBefore ?? startTime, startTime)
            if opens <= model.now {
                Button(action: start) { Text("Avvia").font(.row, weight: .semibold).foregroundStyle(.onAccent) }
                    .buttonStyle(.glassProminent).accessibilityLabel("Avvia la guida")
            } else {
                let time = ServiceTime(chosen: opens)
                // Short: a bar cuts the end of a text, and there is the time.
                Text("Guida \(from(time))").font(.row, weight: .semibold)
                    .accessibilityLabel("Potrai avviare la guida \(time.moment(from: model.now, isSpoken: true))")
            }
        }
    }

    private func isGuided(_ source: GuidanceSession.Source) -> Bool {
        // Two walks have the same name.
        source.journey == model.journey.id && source.route.destination == model.open.route.destination
            && source.visit?.id == model.returning?.visit.id
    }

    /// "dalle 17:20", "domani dalle 09:05".
    private func from(_ time: ServiceTime) -> String {
        [time.day(from: model.now), String(localized: "dalle \(time.clock)")].compactMap(\.self).joined(separator: " ")
    }

    // MARK: The way to the start

    private func start() {
        if let running = guidance.running {
            tell(.otherJourney(running.source.route.destination?.nameInText))
        } else {
            Task {
                await guidance.alerts.readPermission()
                if location.permission == .notAsked || guidance.alerts.permission == .notAsked { tell(.reason) } else { ask() }
            }
        }
    }

    private func ask() {
        Task {
            switch await location.requestForGuidance() {
            case .precise:
                // Refused, the guidance has its page.
                await guidance.alerts.request()
                guard model.canStart else { return }
                guidance.start(model)
                router.showGuidance()
            case .approximate: tell(.approximate)
            case .denied, .notAsked: tell(.denied)
            }
        }
    }

    private func tell(_ new: Dialog) { (dialog, isAsking) = (new, true) }

    private var title: String {
        switch dialog {
        case .otherJourney(let name?): String(localized: "Stai già seguendo il viaggio per \(name)")
        case .otherJourney(nil): String(localized: "Stai già seguendo un altro viaggio")
        case .reason: String(localized: "Ti avviso anche con il telefono in tasca")
        case .denied: String(localized: "Posizione non consentita")
        case .approximate: String(localized: "Serve la posizione esatta")
        }
    }

    private var message: String? {
        switch dialog {
        case .otherJourney: nil
        case .reason:
            String(
                localized: """
                    TransitMesh segue la tua posizione solo durante la guida, anche con lo schermo spento, e ti dice quando \
                    partire e quando scendere. La posizione va al server solo quando serve un nuovo percorso.
                    """)
        case .denied: String(localized: "Senza la tua posizione la guida non può dirti quando scendere.")
        case .approximate:
            String(localized: "Quella approssimativa può sbagliare di chilometri: la guida non può dirti quando scendere.")
        }
    }
}

// MARK: The way back

/// The first row of the home while a guidance runs.
struct GuidanceSection: View {
    @Environment(GuidanceService.self) private var guidance

    var body: some View {
        if let session = guidance.running {
            Section {
                NavigationLink(value: Page.guidance) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Torna alla guida").font(.row, weight: .semibold)
                            Text(session.shown.words.brief).foregroundStyle(Color.primary)
                        }
                    } icon: {
                        Image(systemName: session.shown.words.symbol)
                    }
                    .labelStyle(.square)
                }
            }
        } else if let session = guidance.session, let returning = session.returning, let page = session.returnPage,
            (returning.selected?.arrival?.instant ?? returning.visit.earliest.instant + Router.savedLimit) > .now
        {
            Section {
                NavigationLink(value: page) {
                    Label {
                        if let back = returning.selected {
                            Text("Ritorno \(back.departure.moment(from: .now))")
                        } else {
                            Text("Cerca il ritorno")
                        }
                    } icon: {
                        Image(systemName: "arrow.turn.up.left")
                    }
                    .labelStyle(.square)
                }
            }
        }
    }
}

/// Over the map while another page is open: one tap on a stop closes the guidance page.
struct GuidanceButton: View {
    let guidance: GuidanceService
    let router: Router

    var body: some View {
        if let session = guidance.running, router.path.last != .guidance {
            Button(action: router.showGuidance) {
                Label(session.shown.words.brief, systemImage: session.shown.words.symbol).font(.row).frame(minHeight: 32)
            }
            .buttonStyle(.glass)
            // Larger it would hide the map.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityShowsLargeContentViewer()
            .accessibilityLabel("Torna alla guida: \(session.shown.spoken.brief)")
        }
    }
}
