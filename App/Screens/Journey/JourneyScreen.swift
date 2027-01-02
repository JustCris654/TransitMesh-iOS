import Domain
import SwiftUI

/// A journey as a list: how it stands, what threatens it, and its legs on one line. A tap on a leg shows it on the map.
struct JourneyScreen: View {
    let model: JourneyModel

    @Environment(Router.self) private var router
    @Environment(MapModel.self) private var map
    @Environment(GuidanceService.self) private var guidance

    var body: some View {
        let journey = model.journey
        ScrollViewReader { list in
            PanelList {
                if !model.hasArrived { outbound }
                if let returning = model.returning {
                    ReturnSection(model: returning, now: model.now)
                    if let line = model.returnLine, !returning.isUncertain {
                        Section {
                            if !line.journey.alerts.isEmpty {
                                AlertRows(alerts: line.journey.alerts).rowGround(.attention)
                            }
                            JourneyLine(model: line)
                        } footer: {
                            if returning.failure == nil { AgeText(receivedAt: returning.receivedAt) }
                        }
                    }
                }
            }
            // The panel has another height at once, the list a moment later. What was tapped can be under its edge.
            .task(id: model.rowToShow) {
                guard let row = model.rowToShow else { return }
                try? await Task.sleep(for: .milliseconds(100))
                // As far up as it goes: the first row has a margin over it.
                withAnimation { list.scrollTo(row, anchor: row == .summary ? .bottom : .top) }
                model.rowToShow = nil
            }
        }
        .remembersScroll(model.scroll, rows: model.rows)
        .environment(\.defaultMinListRowHeight, 1)
        .pageTitle(
            title, detail: model.hasArrived ? model.open.route.origin?.title : journey.obstacleText() ?? destination,
            failure: model.hasArrived ? model.returning?.failure : model.failure,
            receivedAt: model.hasArrived ? model.returning?.receivedAt : model.receivedAt
        )
        .toolbar {
            if model.onMap.legOnMap != nil {
                Button("Tutto il viaggio", systemImage: "list.bullet") { model.onMap.showOnMap(nil, map, router) }
            }
            ShareLink(item: sharedText) {
                Label("Condividi il viaggio", systemImage: "square.and.arrow.up")
            }
        }
        .offersGuidance(of: guidedDirection)
        .onChange(of: model.returning?.visit, initial: true) {
            model.updateReturn()
            if let visit = model.returning?.visit, visit.hasArrived { guidance.remember(visit) }
        }
        .onChange(of: model.returning?.isUncertain) { model.updateReturn() }
        // In the place of what the model says of a departure that was taken: a second announcement would cut the first one.
        .onChange(of: journey.id) {
            for case .late(let text) in summary.states {
                guard let arrival = journey.arrival?.moment(from: model.now, isSpoken: true) else { continue }
                VoiceOver.say(String(localized: "Viaggio cambiato, arrivi \(arrival)") + ". " + text)
            }
        }
        .onChange(of: router.height) { _, height in
            // Another page has a height of its own.
            guard case .journey = router.path.last else { return }
            if height == .full { model.hidesMap(map) }
            // A leg lowers it only for a look, and nobody can read a low one.
            if model.onMap.legOnMap == nil, height != .low { PanelHeight.ofJourneys = height }
        }
        .task(id: model.choice) { await model.takeChoice() }
        .whileVisible {
            if let returning = model.returning, !returning.isGuided { returning.check(at: .now) }
            return model.tick()
        }
        .whileVisible(id: model.attempt) { await model.refresh() }
        .whileVisible { model.hasArrived ? nil : await model.loadSharing() }
        .whileVisible(id: model.returnLine?.journey.id) { await model.returnLine?.loadSharing() }
    }

    private var title: String {
        if model.hasArrived { return String(localized: "Ritorno") }
        return model.returning == nil ? String(localized: "Viaggio") : String(localized: "Andata e ritorno")
    }

    @ViewBuilder private var outbound: some View {
        let journey = model.journey
        Section {
            // A list scrolls only to the rows of a `ForEach`.
            ForEach([JourneyModel.Row.summary], id: \.self) { row in
                JourneyRow(journey: summary, isOld: model.isFailedAndOld, direction: model.returning == nil ? nil : "Andata")
                    .reportsScroll(row, to: model.scroll)
                    .rowGround(.neutral, isAlone: true)
            }
            if let failure = model.failure, let receivedAt = model.receivedAt {
                FailureRow(failure: failure, receivedAt: receivedAt, retry: model.retry)
            }
            ForEach(journey.warnings(at: model.now), id: \.topic) {
                WarningRows(warning: $0, journey: journey, model: model).rowGround(.attention)
            }
            if let ride = journey.doubtfulRide(at: model.now) {
                DoubtRows(ride: ride, journey: journey, model: model).rowGround(.attention)
            }
            ForEach(journey.alerts.isEmpty ? [] : [JourneyModel.Row.alerts], id: \.self) { row in
                AlertRows(alerts: journey.alerts).reportsScroll(row, to: model.scroll).rowGround(.attention)
            }
        }
        Section {
            JourneyLine(model: model)
        } footer: {
            if model.failure == nil, let receivedAt = model.receivedAt { AgeText(receivedAt: receivedAt) }
        }
    }

    private var guidedDirection: JourneyModel {
        guard let line = model.returnLine, let visit = model.returning?.visit,
            visit.hasArrived || visit.arrival.instant <= model.now
        else { return model }
        return line
    }

    private var sharedText: String {
        let out = model.journey.text(of: model.open.route, knownAt: model.receivedAt)
        guard let returning = model.returning, let line = model.returnLine else { return out }
        let stay = Texts.duration(.seconds(returning.visit.minutes(until: line.journey) * 60))
        let back = line.journey.text(of: line.open.route, knownAt: returning.receivedAt)
        if model.hasArrived { return back }
        return [out, String(localized: "Permanenza \(stay)"), back].joined(separator: "\n\n")
    }

    private var destination: String? {
        model.open.route.destination.map { String(localized: "per \($0.nameInText)") }
    }

    /// Without what the rows under it say.
    private var summary: JourneySummary {
        // An update of the list after the latest arrival has asked for those that leave now.
        let time = if case .arrival = model.open.request.time { model.open.route.time } else { JourneyRequest.Time.now }
        var summary = JourneySummary(model.journey, label: nil, hasLeft: false, time: time, now: model.now)
        summary.states.removeAll { state in
            switch state {
            case .broken, .unsure, .alerts: true
            case .left, .late, .tightChange, .live: false
            }
        }
        return summary
    }
}

/// What nobody may miss, and what can be done. With the journey that it is about, as the rows of the line.
private struct WarningRows: View {
    let warning: JourneyWarning
    let journey: Journey
    let model: JourneyModel

    @Environment(Router.self) private var router

    var body: some View {
        AttentionLabel(symbol: symbol) {
            Text(warning.topic.title).font(.row, weight: .semibold)
            Text(warning.detail).font(.detail)
        }
        .accessibilityElement(children: .combine)
        .reportsScroll(JourneyModel.Row.warning(warning.topic), to: model.scroll)
        if case .broken(let ride) = warning.kind {
            if journey.obstacle?.reason == .endSkipped, journey.legs[ride].departure.best.instant < model.now {
                // The news can have come after the traveller got on, and what follows starts from a stop behind them.
                Button {
                    let goesWithout = model.route(fromRideAt: ride, of: journey, toCatch: nil).isWithoutVehicle
                    model.search(Route(destination: model.open.route.destination, isWithoutVehicle: goesWithout), router)
                } label: {
                    SearchLabel(title: String(localized: "Sei a bordo? Cerca da dove sei"), symbol: "location.magnifyingglass")
                }
                .listRowInsets(.vertical, 0)
            }
            InsteadRows(ride: ride, journey: journey, model: model)
        }
    }

    private var symbol: String {
        switch warning.kind {
        case .broken: "xmark.circle.fill"
        case .newPlatform: "signpost.right.fill"
        }
    }
}

/// How to go on without a ride: the next departure of the same operator, and the search over all of them. The one that
/// can take the traveller there first is over the other: after the last train of an operator there can be one of another.
private struct InsteadRows: View {
    let ride: Int
    let journey: Journey
    let model: JourneyModel

    var body: some View {
        let next = journey.next(insteadOfRideAt: ride, at: model.now)
        let isLate = next.map { journey.isMuchLater(with: $0, insteadOfRideAt: ride) } == true
        if isLate { SearchRow(ride: ride, journey: journey, model: model) }
        if let next {
            OtherDepartureRow(
                other: next, ride: ride, journey: journey, model: model,
                title: String(localized: "La prossima dello stesso operatore")
            )
            .listRowInsets(.vertical, 0)
        }
        if !isLate { SearchRow(ride: ride, journey: journey, model: model) }
    }
}

private struct SearchRow: View {
    let ride: Int
    let journey: Journey
    let model: JourneyModel

    @Environment(Router.self) private var router

    var body: some View {
        let route = model.route(fromRideAt: ride, of: journey, toCatch: nil)
        Button {
            // Its time is the one of the tap.
            model.search(model.route(fromRideAt: ride, of: journey, toCatch: nil), router)
        } label: {
            SearchLabel(
                title: route.origin == model.open.route.origin
                    ? String(localized: "Cerca altri viaggi") : String(localized: "Cerca da \(journey.legs[ride].from.name)"),
                symbol: "magnifyingglass")
        }
        .listRowInsets(.vertical, 0)
    }
}

private struct SearchLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .asLink()
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
    }
}

/// The vehicle left about when the traveller got to the stop. Only they know whether they are on it: both answers.
private struct DoubtRows: View {
    let ride: Int
    let journey: Journey
    let model: JourneyModel

    var body: some View {
        let leg = journey.legs[ride]
        if let line = leg.ride?.line {
            AttentionLabel(symbol: "questionmark.circle") {
                Text("\(line.spokenName) delle \(leg.departure.best.clock): sei a bordo?").font(.row, weight: .semibold)
                Group {
                    if let arrival = journey.arrival { Text("Se sì, arrivi \(arrival.moment(from: model.now)).") }
                    Text("Se no, puoi continuare così:")
                }
                .font(.detail)
            }
            .accessibilityElement(children: .combine)
            .reportsScroll(JourneyModel.Row.doubt, to: model.scroll)
            if journey.next(insteadOfRideAt: ride, at: model.now) == nil { NoOtherDeparture(model: model) }
            InsteadRows(ride: ride, journey: journey, model: model)
        }
    }
}
