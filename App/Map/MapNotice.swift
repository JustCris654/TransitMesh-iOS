import Domain
import SwiftUI

/// Why the map shows no stops, or not all of them: without it an empty map would say that there are none. When it has all of
/// them, the same for a layer.
struct MapNotice: View {
    let model: MapModel

    private enum Content: Hashable {
        case loading
        case failed(BackendError)
        case layer(LayerNotice)
    }

    /// `content` after a while: a short wait says nothing, and a new try does not hide what failed.
    @State private var shown: Content?
    /// Nothing is wrong, and a layer can be on for days: that it is empty or too far away is said once, until it has shown
    /// something or was switched on again.
    @State private var told: Set<LayerNotice> = []

    var body: some View {
        ZStack {
            switch shown {
            case nil: EmptyView()
            case .loading: card(loading("Carico le fermate"))
            case .failed(let failure):
                card(failed(failure, failure == .offline ? "Sei offline: mancano delle fermate" : "Mancano delle fermate"))
            case .layer(.loading(let layer)): card(loading("Carico i \(layer.name)"))
            case .layer(.failed(let layer, let failure, let showsOld)):
                card(failed(failure, Self.failed(layer, isOffline: failure == .offline, showsOld: showsOld)))
            case .layer(.tooFar(let layer)): card(Text(Self.tooFar(layer)))
            case .layer(.empty(let layer)): card(Text(Self.empty(layer)))
            case .layer(.hidden): card(Text(Self.hidden))
            }
        }
        .animation(.default, value: shown)
        .task(id: content) {
            switch content {
            case .loading, .layer(.loading):
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { shown = content }
            case .layer(.tooFar(let layer)): await tell(.tooFar(layer), Self.tooFar(layer))
            case .layer(.empty(let layer)): await tell(.empty(layer), Self.empty(layer))
            case .layer(.hidden): await tell(.hidden, Self.hidden)
            case .failed, .layer(.failed), nil: shown = content
            }
        }
        .onChange(of: model.layerNotices) { _, new in
            told = told.filter { old in new.contains { $0.layer == old.layer } }
        }
    }

    private var content: Content? {
        if model.isLoading { return .loading }
        if let failure = model.failure { return .failed(failure) }
        // Nobody sees it, and VoiceOver reads the page.
        if model.isCovered { return nil }
        return model.layerNotices.first { !told.contains($0) || shown == .layer($0) }.map { .layer($0) }
    }

    /// Then it goes away.
    private func tell(_ notice: LayerNotice, _ text: String) async {
        shown = .layer(notice)
        if told.insert(notice).inserted { AccessibilityNotification.Announcement(text).post() }
        try? await Task.sleep(for: .seconds(6))
        if !Task.isCancelled { shown = nil }
    }

    private static func failed(_ layer: LayerNotice.Layer, isOffline: Bool, showsOld: Bool) -> LocalizedStringKey {
        switch (isOffline, showsOld) {
        case (true, true): "Sei offline: i \(layer.name) non si aggiornano"
        case (true, false): "Sei offline: mancano i \(layer.name)"
        case (false, true): "I \(layer.name) non si aggiornano"
        case (false, false): "Mancano i \(layer.name)"
        }
    }

    private static func tooFar(_ layer: LayerNotice.Layer) -> String {
        String(localized: "Avvicina la mappa per vedere i \(layer.name)")
    }

    private static func empty(_ layer: LayerNotice.Layer) -> String { String(localized: "Qui non ci sono \(layer.name)") }

    private static var hidden: String { String(localized: "Qui ci sono solo mezzi che hai nascosto") }

    private func loading(_ text: LocalizedStringKey) -> some View {
        HStack {
            ProgressView()
            Text(text)
        }
    }

    private func failed(_ failure: BackendError, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 16) {
            Label(text, systemImage: failure.symbol).accessibilityElement(children: .combine)
            Button {
                model.onRetry?()
            } label: {
                Text("Riprova").frame(minHeight: 44).contentShape(.rect)
            }
        }
    }

    /// A message is content and not a control: a material, not glass. Its text grows as much as the names on the map.
    private func card(_ text: some View) -> some View {
        text.font(.subheadline)
            .frame(minHeight: 44)
            .padding(.horizontal)
            .padding(.vertical, 2)
            .background(.regularMaterial, in: .rect(cornerRadius: 24))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
