import Domain
import SwiftUI

/// Casa, Lavoro and the favourites, one tap away. The header of a section and not a row, which would cut them at its edges.
struct SavedChips: View {
    @Environment(Router.self) private var router
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(OwnPlace.allCases, id: \.self) { place in
                    let end = saved.places[place]
                    Chip(title: place.title, symbol: end == nil ? "plus" : "\(place.symbol).fill") {
                        // The journeys to it, or its choice when it is not set.
                        if let end {
                            router.choose(end, for: .destination, saved: saved)
                        } else {
                            router.path.append(.search(place.goal))
                        }
                    }
                    .getsFocusBack { $0 == .search(place.goal) }
                    .accessibilityLabel(
                        end.map { "\(place.title), \($0.title)" } ?? String(localized: "\(place.title), da impostare"))
                }
                ForEach(saved.places.favorites) { stop in
                    let page = saved.page(of: stop)
                    Chip(title: stop.name, symbol: "star.fill") { router.path.append(page) }
                        .getsFocusBack { $0 == page }
                        .accessibilityLabel("\(stop.name), fermata preferita")
                }
                Chip(title: String(localized: "Modifica"), symbol: "pencil") { router.path.append(.savedPlaces) }
                    .getsFocusBack { $0 == .savedPlaces }
                    .accessibilityLabel("Modifica i luoghi salvati")
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .listRowInsets(EdgeInsets())
    }
}

/// The button of the system on the ground of a row, which it does not have here.
private struct Chip: View {
    let title: String
    let symbol: String
    let action: () -> Void

    @Environment(\.isOnGlass) private var isOnGlass
    @Environment(\.accessibilityReduceTransparency) private var isPanelOpaque

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).imageScale(.small)
                Text(title).lineLimit(1)
            }
            .font(.body)
            .frame(maxWidth: 220)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minHeight: 30)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .background(
            isOnGlass ? AnyShapeStyle(.thickMaterial) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)), in: .capsule
        )
        // There the system draws the button as white as the panel, or as black, and gives its own bar such an edge.
        .overlay { if isPanelOpaque { Capsule().strokeBorder(Color(.separator)) } }
    }
}
