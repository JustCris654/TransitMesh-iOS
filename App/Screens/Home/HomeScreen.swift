import Domain
import SwiftUI

/// The first page of the panel: the search, and what leaves near the traveller without a tap.
struct HomeScreen: View {
    let model: HomeModel

    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        @Bindable var search = model.search
        // Not a `Group`: with it the bar would be made again, and the keyboard would close as soon as it opens.
        ZStack {
            if router.isSearching {
                // Not a page: without it the gesture of VoiceOver to go back does nothing.
                SearchList(goal: .destination, model: search).accessibilityAction(.escape) { router.isSearching = false }
            } else {
                HomeList(model: model)
            }
        }
        .navigationTitle("Vicino a te")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SearchField(
                text: $search.text, prompt: "Dove vuoi andare?", isActive: $router.isSearching, number: router.searchNumber)
            ToolbarItem(placement: .primaryAction) {
                if router.isSearching {
                    Button(role: .close) { router.isSearching = false }
                } else {
                    NavigationLink(value: Page.settings) { Label("Impostazioni", systemImage: "gearshape") }
                }
            }
        }
        .onChange(of: router.isSearching) { if !router.isSearching { search.text = "" } }
    }
}

private struct HomeList: View {
    let model: HomeModel

    @Environment(Router.self) private var router
    @Environment(SavedPlacesModel.self) private var saved
    @Environment(LocationService.self) private var location
    @Environment(\.isPanelLow) private var isPanelLow

    private struct Trigger: Hashable {
        var query: HomeModel.Query
        var isPanelLow: Bool
    }

    var body: some View {
        PanelList {
            GuidanceSection(now: model.now)
            Section {
                if let failure = saved.failure { SavedFailureRow(failure: failure) }
            } header: {
                SavedChips()
            }
            if model.area != nil {
                AreaRow(model: model)
            } else {
                PositionRows(model: model)
            }
            departures
            if model.area == nil, !location.permission.isGranted || model.isWithoutPosition {
                RecentRows(goal: .destination, limit: 5)
            }
        }
        .remembersScroll(model.scroll, rows: model.content?.rowIDs ?? [])
        .task { await location.keepUpdating() }
        .task(id: model.isWaitingForPosition) { await model.waitForPosition() }
        .onChange(of: location.position) { model.travellerMoved() }
        .whileVisible { await model.tick() }
        .whileVisible(id: Trigger(query: model.query, isPanelLow: isPanelLow)) {
            isPanelLow ? nil : await model.refresh()
        }
    }

    @ViewBuilder private var departures: some View {
        if model.isBeginning {
            if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: model.query.subject == nil ? "Cerco dove sei" : "Cerco le fermate") { _ in
                    LoadingDeparture()
                }
            }
        } else if let content = model.content {
            let places = content.places
            Section {
                if let failure = model.failure {
                    if content.hasDepartures, let receivedAt = content.receivedAt {
                        FailureRow(failure: failure, receivedAt: receivedAt, retry: model.retry)
                    } else {
                        Notice(failure: failure, retry: model.retry)
                    }
                }
                GapRows(gaps: content.gaps.filter(\.isSilent), feedNames: model.feedNames)
                // Only next to words that say there is none: the missing operators can be of another region.
                if !places.isWhole, places.isFar || places.items.isEmpty {
                    AttentionLabel(symbol: "exclamationmark.circle") { Text("Ora mancano le fermate di alcuni operatori") }
                        .rowGround(.attention)
                }
                if places.isFar, !places.items.isEmpty {
                    Text("Nessuna fermata a meno di 1 km. Le più vicine:").rowGround(.panel)
                }
            }
            ForEach(content.groups) { PlaceSection(group: $0, model: model) }
            end(content)
        }
    }

    @ViewBuilder private func end(_ content: HomeContent) -> some View {
        let places = content.places
        if places.items.isEmpty, model.failure == nil {
            switch places.subject {
            case .around:
                Notice(
                    title: String(localized: "Qui intorno non abbiamo fermate"), symbol: "mappin.slash",
                    actionTitle: "Cerca un luogo"
                ) { router.isSearching = true }
            case .area:
                Notice(
                    title: String(localized: "Nessuna fermata in questa zona"),
                    detail: String(localized: "Sposta la mappa e cerca di nuovo."), symbol: "mappin.slash")
            case .favorites: EmptyView()
            }
        } else {
            Section {
                if model.isMoreComing, model.failure == nil {
                    ProgressView().frame(maxWidth: .infinity).rowGround(.panel)
                } else if places.hasMore, content.receivedAt != nil {
                    Button("Mostra altre fermate", action: model.showMore)
                }
                GapRows(gaps: content.gaps.filter { !$0.isSilent }, feedNames: model.feedNames)
            } footer: {
                if model.failure == nil, let receivedAt = content.receivedAt { AgeText(receivedAt: receivedAt) }
            }
        }
    }
}

// MARK: Departures

private struct PlaceSection: View {
    let group: HomeContent.Group
    let model: HomeModel

    var body: some View {
        let isOld = model.failure != nil && model.content?.isRecent == false
        Section {
            NavigationLink(value: Page.place(group.item.place)) { PlaceTitle(group: group, model: model) }
                .getsFocusBack { $0 == .place(group.item.place) }
                .reportsScroll(HomeContent.RowID(place: group.id), to: model.scroll)
                .rowGround(.panel)
            ForEach(group.rows) { row in
                HomeRow(row: row, model: model)
                    .reportsScroll(HomeContent.RowID(place: group.id, row: row.id), to: model.scroll)
                    .rowGround(.tint(isOld || row.isOld ? nil : row.line.tint))
            }
            if model.isLoading(group) {
                LoadingDeparture()
            }
            if group.hasMore {
                NavigationLink("Tutte le partenze", value: Page.place(group.item.place))
                    .accessibilityLabel("Tutte le partenze di \(group.item.place.name)")
            }
        }
    }
}

private struct PlaceTitle: View {
    let group: HomeContent.Group
    let model: HomeModel

    @Environment(LocationService.self) private var location

    var body: some View {
        // From where the traveller is now, also when the list is of before. An area has its places from its middle: there
        // the distances would look out of order.
        let distance = model.content?.places.subject == .around ? location.distance(to: group.item.place.coordinate) : nil
        PairLayout(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.item.place.name).font(.sectionTitle)
                if let note { Text(note).font(.detail) }
            }
        } trailing: {
            if let distance { Text(Texts.distance(distance)).font(.detail) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [group.item.place.name, distance.map(Texts.spokenDistance), note].compactMap(\.self).joined(separator: ", ")
        )
        .accessibilityAddTraits(.isHeader)
    }

    /// Why there are no departures under it. After a failure nobody knows, and the row over the list says it.
    private var note: String? {
        if !group.rows.isEmpty || model.isLoading(group) { return nil }
        if group.item.isGone { return String(localized: "Ora non è negli orari") }
        if let gap = group.gap { return model.feedNames.text(gap) }
        return model.failure == nil ? String(localized: "Nessuna partenza nelle prossime 2 ore") : nil
    }
}

/// Reads the time by itself, so that the rest of the page is not made again with it.
private struct HomeRow: View {
    let row: PlaceContent.Row
    let model: HomeModel

    var body: some View {
        DepartureLink(row: row, now: model.now)
    }
}

// MARK: Where

/// The list is of an area of the map.
private struct AreaRow: View {
    let model: HomeModel

    @Environment(MapModel.self) private var map
    @Environment(LocationService.self) private var location

    var body: some View {
        PairLayout {
            Label("In questa zona", systemImage: "map")
        } trailing: {
            Button {
                model.list(nil)
                if let position = location.position { map.show(position.coordinate) }
            } label: {
                Text(location.permission.isGranted ? "Torna vicino a te" : "Chiudi").frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
        }
        .listItemTint(Color.primary)
    }
}

/// What stands between the traveller and an exact list. Nothing when the position is exact.
private struct PositionRows: View {
    let model: HomeModel

    @Environment(MapModel.self) private var map
    @Environment(LocationService.self) private var location
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch location.permission {
        case .notAsked:
            Section {
                Button("Mostra le partenze vicino a te", systemImage: "location") {
                    location.request()
                    map.isFollowing = true
                }
                .labelStyle(.square)
            } footer: {
                Text("La posizione serve a trovare le fermate intorno a te, solo mentre usi l'app.")
            }
        case .denied:
            Section {
                Button("Mostra le partenze vicino a te", systemImage: "location.slash") { openURL(.settingsOfTheApp) }
                    .labelStyle(.square)
            } footer: {
                Text("Ora la posizione non è consentita: puoi cambiarlo nelle Impostazioni.")
            }
        case .approximate:
            PairLayout {
                Label("Posizione approssimativa", systemImage: "location.circle")
            } trailing: {
                Button {
                    location.requestExact()
                } label: {
                    Text("Usa quella esatta").frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.borderless)
            }
            .listItemTint(Color.primary)
        case .precise:
            if model.isWithoutPosition {
                Label("Non trovo la tua posizione", systemImage: "location.slash").listItemTint(Color.primary)
            } else if model.isOfBefore {
                Label {
                    Text("Cerco dove sei")
                    Text("Intanto restano le fermate di prima")
                } icon: {
                    Image(systemName: "location")
                }
                .listItemTint(Color.primary)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Over the map, when it shows another area than the list.
struct ListAreaButton: View {
    let model: HomeModel
    let map: MapModel
    let router: Router

    var body: some View {
        if router.path.isEmpty, !router.isSearching, let area = map.visibleArea, model.canList(area) {
            Button {
                model.list(area)
                if router.height == .low { router.height = .half }
            } label: {
                // 44 points with the glass.
                Label("Cerca in questa zona", systemImage: "magnifyingglass").font(.row).frame(minHeight: 32)
            }
            .buttonStyle(.glass)
            // The area on its way is not the one that the traveller will see.
            .disabled(map.isMoving)
            // Larger it would hide the map that it is about.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityShowsLargeContentViewer()
        }
    }
}
