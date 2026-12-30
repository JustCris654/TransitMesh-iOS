import Domain
import SwiftUI

/// Why the map shows no stops, or not all of them: without it an empty map would say that there are none. When it has all of
/// them, the same for a layer. That there is nothing here is no message: the map shows it.
struct MapNotice: View {
    let model: MapModel

    private enum Content: Hashable {
        case loading
        case failed(BackendError)
        case layer(LayerNotice)
    }

    /// `content` after a while: a short wait says nothing, and a new try does not hide what failed.
    @State private var shown: Content?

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
            }
        }
        .animation(.default, value: shown)
        .task(id: content) {
            switch content {
            case .loading, .layer(.loading):
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { shown = content }
            case .failed, .layer(.failed), nil: shown = content
            }
        }
    }

    private var content: Content? {
        if model.isLoading { return .loading }
        if let failure = model.failure { return .failed(failure) }
        // Nobody sees it, and VoiceOver reads the page.
        if model.isCovered { return nil }
        return model.layerNotices.first.map { .layer($0) }
    }

    private static func failed(_ layer: LayerNotice.Layer, isOffline: Bool, showsOld: Bool) -> LocalizedStringKey {
        switch (isOffline, showsOld) {
        case (true, true): "Sei offline: i \(layer.name) non si aggiornano"
        case (true, false): "Sei offline: mancano i \(layer.name)"
        case (false, true): "I \(layer.name) non si aggiornano"
        case (false, false): "Mancano i \(layer.name)"
        }
    }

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
        text.font(.detail)
            .frame(minHeight: 44)
            .padding(.horizontal)
            .padding(.vertical, 2)
            .background(.regularMaterial, in: .rect(cornerRadius: 24))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
