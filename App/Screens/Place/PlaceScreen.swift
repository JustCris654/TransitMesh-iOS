import Domain
import SwiftUI

struct PlaceScreen: View {
    let model: PlaceModel

    @Environment(Router.self) private var router
    @Environment(LocationService.self) private var location
    @Environment(SavedPlacesModel.self) private var saved
    @Environment(\.isPanelLow) private var isPanelLow

    var body: some View {
        PanelList {
            CutTitle(title: model.place.name, buttons: 2)
            // Old rows that have all left say nothing any more.
            if let content = model.content, model.failure == nil && content.isRecent || !content.lines.isEmpty {
                Section {
                    if !content.rows.isEmpty {
                        if let failure = model.failure {
                            FailureRow(failure: failure, receivedAt: content.receivedAt, retry: model.retry)
                        }
                        GapRows(gaps: content.gaps.filter(\.isSilent), feedNames: model.feedNames)
                    }
                    AlertRows(alerts: content.alerts)
                }
                Section {
                    if content.rows.isEmpty { nothing(in: content) } else { departures(content) }
                } header: {
                    if !model.chosen.isEmpty { ChosenLines(model: model) }
                } footer: {
                    if model.failure == nil, !content.rows.isEmpty { AgeText(receivedAt: content.receivedAt) }
                }
            } else if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: "Carico le partenze") { _ in LoadingDeparture() }
            }
        }
        .remembersScroll(model.scroll, rows: model.content?.rows.map(\.id) ?? [])
        .pageTitle(
            model.place.name, detail: detail, failure: model.failure, receivedAt: model.content?.receivedAt
        )
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // What is saved is the place, with its town and its means.
                if !model.isOnlyStop || saved.places.isFavorite(model.place) { FavoriteButton(place: model.place) }
                if let lines = model.content?.lines, !lines.isEmpty { DepartureMenu(model: model, lines: lines) }
            }
            // Under the departures, which stay the first thing. In words: nobody can tell the two symbols apart.
            let end = JourneyEnd.stop(SavedStop(model.place))
            ToolbarItem(placement: .bottomBar) { GoHereButton(end: end).labelStyle(.titleOnly).font(.row, weight: .semibold) }
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                LeaveFromHereButton(end: end).labelStyle(.titleOnly).font(.row, weight: .semibold)
            }
        }
        // A low panel has the room of one bar.
        .toolbarVisibility(isPanelLow ? .hidden : .automatic, for: .bottomBar)
        .task { await location.keepUpdating() }
        .whileVisible { await model.tick() }
        .whileVisible(id: model.query) { await model.refresh() }
    }

    private var detail: String {
        let distance = location.distance(to: model.place.coordinate)
        return [model.place.locality, distance.map(Texts.distance)].compactMap(\.self).joined(separator: " · ")
    }

    @ViewBuilder private func departures(_ content: PlaceContent) -> some View {
        let whole = content.missingFrom ?? content.rows.count
        rows(content.rows[..<whole], of: content)
        if content.missingFrom != nil { MissingRow(isComing: model.failure == nil) }
        rows(content.rows[whole...], of: content)
        if model.isMoreComing, model.failure == nil {
            ProgressView().frame(maxWidth: .infinity).rowGround(.panel)
        } else if model.canShowMore {
            Button("Mostra altre partenze", action: model.showMore)
        }
        GapRows(gaps: content.gaps.filter { !$0.isSilent }, feedNames: model.feedNames)
    }

    private func rows(_ rows: ArraySlice<PlaceContent.Row>, of content: PlaceContent) -> some View {
        let isOld = model.failure != nil && !content.isRecent
        return ForEach(rows) { row in
            PlaceRow(row: row, model: model).reportsScroll(row.id, to: model.scroll)
                .rowGround(.tint(isOld || row.isOld(for: content.gaps, at: content.receivedAt) ? nil : row.line.tint))
        }
    }

    @ViewBuilder private func nothing(in content: PlaceContent) -> some View {
        if let failure = model.failure {
            Notice(failure: failure, retry: model.retry)
        } else if !content.isRecent {
            ProgressView().frame(maxWidth: .infinity).rowGround(.panel)
        } else if let gap = content.gaps.first {
            Notice(title: model.feedNames.text(gap), symbol: "exclamationmark.circle", action: model.retry)
        } else if model.isGone {
            Notice(
                title: String(localized: "Questa fermata non è più negli orari"), symbol: "mappin.slash",
                actionTitle: "Cerca un luogo", action: router.openSearch)
        } else {
            let hours = Int(content.window.components.seconds / 3600)
            let showMore: (() -> Void)? = model.canShowMore ? { model.showMore() } : nil
            Notice(
                title: String(localized: "Nessuna partenza nelle prossime \(hours) ore"), symbol: "clock",
                actionTitle: "Cerca più avanti", action: showMore)
        }
    }
}

private struct PlaceRow: View {
    let row: PlaceContent.Row
    let model: PlaceModel

    var body: some View {
        DepartureLink(row: row, now: model.now)
    }
}

/// A row of departures that opens the trip of the first one.
struct DepartureLink: View {
    let row: PlaceContent.Row
    let now: Date

    var body: some View {
        let departure = DepartureSummary(row, now: now)
        NavigationLink(value: Page.trip(departure.trip)) {
            DepartureRow(departure: departure)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .getsFocusBack { $0 == .trip(departure.trip) }
    }
}

/// Why some departures can be missing, and how old those that stay are. A feed that does not answer now is over the
/// departures. A timetable that has ended is under them: it says so every day, and can be of trains that nobody waits for.
struct GapRows: View {
    let gaps: [PlaceContent.Gap]
    let feedNames: FeedNames

    var body: some View {
        ForEach(gaps, id: \.self) { gap in
            AttentionLabel(symbol: "exclamationmark.circle") {
                Text(feedNames.text(gap)).font(gap.isSilent ? .row : .detail)
                if case .silent(_, let since?) = gap { AgeOfRows(receivedAt: since) }
            }
            .accessibilityElement(children: .combine)
            .rowGround(.attention)
        }
    }
}

/// Between the runs that are all here and the others, of which only the first ones of each line are known.
private struct MissingRow: View {
    let isComing: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isComing { ProgressView() }
            Text("Da qui mancano delle partenze").font(.detail)
        }
        .accessibilityElement(children: .combine)
        .rowGround(.panel)
    }
}

private struct FavoriteButton: View {
    let place: Place

    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        let isFavorite = saved.places.isFavorite(place)
        Button(
            isFavorite ? "Togli dai preferiti" : "Aggiungi ai preferiti", systemImage: isFavorite ? "star.fill" : "star"
        ) { saved.setFavorite(place, !isFavorite) }
        .sensoryFeedback(.success, trigger: isFavorite) { !$0 && $1 }
    }
}

/// The order of the rows, and the lines to keep. The symbol takes the accent colour while some lines are hidden:
/// another symbol would make the button again and close the menu at the first choice.
private struct DepartureMenu: View {
    let model: PlaceModel
    let lines: [Line]

    var body: some View {
        Menu {
            Picker("Ordine", selection: Binding(get: { model.order }, set: model.choose)) {
                Label("Per linea", systemImage: "list.bullet").tag(DepartureOrder.line)
                Label("Per orario", systemImage: "clock").tag(DepartureOrder.time)
            }
            if lines.count > 1 {
                Section("Mostra solo") {
                    ForEach(lines, id: \.id) { line in
                        let key = LineKey(line)
                        Toggle(isOn: Binding(get: { model.chosen.contains(key) }, set: { _ in model.toggle(key) })) {
                            Label(line.spokenName, systemImage: line.symbol)
                        }
                        .menuActionDismissBehavior(.disabled)
                    }
                }
            }
        } label: {
            Label("Ordine e linee", systemImage: "line.3.horizontal.decrease")
        }
        .tint(model.chosen.isEmpty ? nil : .accentColor)
    }
}

/// Says that the list is not all, and gives the rest back. Also when the chosen lines have no departures now.
private struct ChosenLines: View {
    let model: PlaceModel

    var body: some View {
        PairLayout {
            Text("Solo \(names.formatted(.list(type: .and)))")
        } trailing: {
            Button(action: model.showAllLines) {
                // A section header makes everything in it primary.
                Text("Mostra tutte").font(.row, weight: .semibold).foregroundStyle(.tint)
                    .frame(minHeight: 44).contentShape(.rect)
            }
        }
    }

    private var names: [String] {
        model.chosen.sorted().map(\.name)
    }
}
