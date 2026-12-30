import Domain
import SwiftUI

/// What the search shows under its field: before typing what the traveller has used, then what the servers find.
struct SearchList: View {
    let goal: SearchGoal
    let model: SearchModel

    @Environment(MapModel.self) private var map
    @Environment(LocationService.self) private var location
    @Environment(\.scenePhase) private var phase

    var body: some View {
        PanelList {
            if model.sections.isEmpty {
                Suggestions(goal: goal)
            } else if model.isNothingFound {
                Notice(
                    title: String(localized: "Nessun risultato"),
                    detail: String(localized: "Controlla come è scritto, o cerca il nome della via."), symbol: "magnifyingglass")
                Section { PickerLink(goal: goal) }
            } else {
                ForEach(model.visibleSections) { ResultSection(section: $0, goal: goal, model: model) }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .task { await location.keepUpdating() }
        // Without it the search goes everywhere, and does not wait.
        .task { await model.feedNames.load() }
        // What failed is asked again only for who can see it.
        .task(id: phase == .background ? nil : model.query) { if phase != .background { await model.search(near: near) } }
    }

    /// The centre of a map that shows half of Italy would put a small town in its middle before Rome.
    private var near: Coordinate? {
        location.position?.coordinate ?? map.visibleArea.flatMap { $0.diagonal < 100_000 ? $0.center : nil }
    }
}

private struct Suggestions: View {
    let goal: SearchGoal

    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        Section {
            if goal.takesOwnPosition { OwnPositionRow(goal: goal) }
            ForEach(OwnPlace.allCases.filter { $0.goal != goal }, id: \.self) { place in
                if let end = saved.places[place], !goal.hasOther(end) { EndButton(end: end, ownPlace: place, goal: goal) }
            }
            PickerLink(goal: goal)
        }
        let favorites = saved.places.favorites.filter { !goal.hasOther(.stop($0)) }
        if !favorites.isEmpty {
            Section("Preferiti") {
                ForEach(favorites) { EndButton(end: .stop($0), goal: goal) }
            }
        }
        RecentRows(goal: goal)
    }
}

private struct PickerLink: View {
    let goal: SearchGoal

    var body: some View {
        NavigationLink(value: Page.pointPicker(goal)) {
            Label("Scegli sulla mappa", systemImage: "map").labelStyle(.square)
        }
        .getsFocusBack { $0 == .pointPicker(goal) }
    }
}

/// The recents that are not already Casa, Lavoro or a favourite.
struct RecentRows: View {
    let goal: SearchGoal
    var limit = Int.max

    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        let recents = saved.places.otherRecents.filter { !goal.hasOther($0) }.prefix(limit)
        if !recents.isEmpty {
            Section("Recenti") {
                ForEach(recents, id: \.self) { end in
                    EndButton(end: end, goal: goal)
                        .swipeActions {
                            Button("Rimuovi", role: .destructive) { saved.change { $0.forget(end) } }
                        }
                }
            }
        }
    }
}

extension SavedPlaces {
    fileprivate var otherRecents: [JourneyEnd] {
        recents.filter { end in
            if case .stop(let stop) = end, favorites.contains(where: { $0.id == stop.id }) { return false }
            return end != home && end != work
        }
    }
}

/// A row whose tap is the choice. From the home a small button opens its page instead.
private struct EndButton: View {
    let end: JourneyEnd
    var place: Place?
    var ownPlace: OwnPlace?
    let goal: SearchGoal

    @Environment(Router.self) private var router
    @Environment(SavedPlacesModel.self) private var saved
    @Environment(LocationService.self) private var location

    var body: some View {
        HStack(spacing: 0) {
            Button {
                router.choose(end, for: goal, saved: saved)
            } label: {
                EndRow(end: end, ownPlace: ownPlace, distance: location.distance(to: end.coordinate)).foregroundStyle(
                    Color.primary)
            }
            .getsFocusBack { $0 == page }
            .accessibilityActions { if goal == .destination { Button(pageName) { router.path.append(page) } } }
            if goal == .destination {
                Button(pageName, systemImage: "info.circle") { router.path.append(page) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, maxHeight: .infinity, alignment: .trailing)
                    .contentShape(.rect)
                    .accessibilityHidden(true)
            }
        }
        // Two buttons in one row of a list.
        .buttonStyle(.borderless)
        .listRowInsets(.vertical, 0)
    }

    private var pageName: LocalizedStringKey {
        if case .stop = end { "Apri la fermata" } else { "Mostra sulla mappa" }
    }

    private var page: Page {
        if case .stop(let stop) = end { place.map(Page.place) ?? saved.page(of: stop) } else { .point(end) }
    }
}

private struct OwnPositionRow: View {
    let goal: SearchGoal

    @Environment(Router.self) private var router
    @Environment(LocationService.self) private var location
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if location.permission == .denied { return openURL(.settingsOfTheApp) }
            if location.permission == .notAsked { location.request() }
            if let route = goal.route(with: .ownPosition) { router.show(route) }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("La mia posizione").font(.direction)
                    if location.permission == .denied {
                        Text("Non consentita: apri le Impostazioni").font(.detail).foregroundStyle(.quiet)
                    }
                }
            } icon: {
                Image(systemName: location.permission == .denied ? "location.slash" : "location")
            }
            .labelStyle(.square)
        }
        .foregroundStyle(.primary)
    }
}

extension SearchGoal {
    /// Not from the home, where the journey starts there, nor when it is already the other end.
    fileprivate var takesOwnPosition: Bool {
        switch self {
        case .newOrigin, .newDestination: other != .ownPosition
        case .destination, .home, .work: false
        }
    }

    /// Whether the end is already the other one of the journey, also as another of its platforms: to choose it again makes
    /// no sense.
    func hasOther(_ end: JourneyEnd) -> Bool {
        if case .chosen(let other) = other { end.repeats(other) } else { false }
    }

    private var other: Route.End? {
        switch self {
        case .newOrigin(let route): route.destination
        case .newDestination(let route): route.origin
        case .destination, .home, .work: nil
        }
    }
}

// MARK: Results

private struct ResultSection: View {
    let section: SearchModel.Section
    let goal: SearchGoal
    let model: SearchModel

    var body: some View {
        Section {
            if section.results == nil {
                ForEach(0..<SearchModel.Section.fewRows, id: \.self) { _ in
                    EndRow(end: .placeholder, distance: nil).redacted(reason: .placeholder).accessibilityHidden(true)
                }
            } else if let failure = section.failure, let title = section.failureTitle {
                PairLayout {
                    AttentionLabel(symbol: failure.symbol) { Text(title).font(.row, weight: .semibold) }
                } trailing: {
                    Button(action: model.retry) {
                        Text("Riprova").foregroundStyle(.tint).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                }
                .rowGround(.attention)
            } else if section.results?.isEmpty == true {
                Text(section.source == .stops ? "Nessuna fermata con questo nome" : "Nessun indirizzo con questo nome")
            }
            ForEach(section.visible) { EndButton(end: $0.end, place: $0.place, goal: goal) }
            if section.hiddenCount > 0 {
                Button(section.limit == 0 ? "Mostra \(section.hiddenCount) risultati" : "Mostra altri") {
                    model.showMore(of: section.source)
                }
            }
            if !section.missingFeeds.isEmpty {
                AttentionLabel(symbol: "exclamationmark.circle") { Text(missing).font(.detail) }
                    .frame(minHeight: 44)
                    .rowGround(.attention)
            }
            ForEach(0..<section.emptyRows, id: \.self) { _ in
                EndRow(end: .placeholder, distance: nil).hidden().rowGround(.panel)
            }
        } header: {
            HStack {
                Text(section.source == .stops ? "Fermate e stazioni" : "Indirizzi e luoghi")
                if section.isLate { ProgressView().controlSize(.small) }
            }
            // Larger it leaves no room for a result over the keyboard of an iPad on its side. The font is the one that a
            // header has: without it the list sets its own, at the full size.
            .font(.sectionTitle)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    private var missing: String {
        model.feedNames.list(section.missingFeeds).map { String(localized: "Ora mancano le fermate di \($0)") }
            ?? String(localized: "Ora mancano le fermate di alcuni operatori")
    }
}
