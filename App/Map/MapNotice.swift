import Domain
import SwiftUI

/// Why the map shows no stops, or not all of them: without it an empty map would say that there are none.
struct MapNotice: View {
    let model: MapModel

    private enum Content: Hashable {
        case loading
        case failed(BackendError)
    }

    /// `content` after a while: a short wait says nothing, and a new try does not hide what failed.
    @State private var shown: Content?

    var body: some View {
        ZStack {
            switch shown {
            case nil: EmptyView()
            case .loading:
                card(
                    HStack {
                        ProgressView()
                        Text("Carico le fermate")
                    })
            case .failed(let failure):
                card(failed(failure))
            }
        }
        .animation(.default, value: shown)
        .task(id: content) {
            if content == .loading { try? await Task.sleep(for: .seconds(1)) }
            if !Task.isCancelled { shown = content }
        }
    }

    private var content: Content? {
        model.isLoading ? .loading : model.failure.map { .failed($0) }
    }

    private func failed(_ failure: BackendError) -> some View {
        HStack(spacing: 16) {
            Label(
                failure == .offline ? "Sei offline: mancano delle fermate" : "Mancano delle fermate",
                systemImage: failure == .offline ? "wifi.slash" : "exclamationmark.circle"
            )
            .accessibilityElement(children: .combine)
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
