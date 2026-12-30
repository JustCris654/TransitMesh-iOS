import Domain
import SwiftUI

/// What lies on the streets of the map, as the traveller chose it. It says nothing of the journeys: their options are in
/// `Preferences`.
nonisolated struct MapLayers: Codable, Hashable {
    /// Means of transport whose stops and vehicles are left out.
    var hiddenModes: Set<Mode> = []
    var showsVehicles = false
    var showsSharing = false

    /// A place goes away only with the last of its means. One whose means are not known stays.
    func hides(_ modes: [Mode]) -> Bool {
        !hiddenModes.isEmpty && !modes.isEmpty && hiddenModes.isSuperset(of: modes)
    }

    private static let key = "map layers"

    @MainActor static var saved: MapLayers {
        get {
            AppServices.settings.data(forKey: key).flatMap { try? JSONDecoder().decode(MapLayers.self, from: $0) } ?? MapLayers()
        }
        set { AppServices.settings.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
}

/// Why a layer that is on shows nothing, or nothing new.
nonisolated enum LayerNotice: Hashable {
    enum Layer: Hashable {
        case vehicles, sharing

        /// After "i".
        var name: String {
            switch self {
            case .vehicles: String(localized: "mezzi in tempo reale")
            case .sharing: String(localized: "mezzi condivisi")
            }
        }
    }

    case loading(Layer)
    /// `showsOld`: what it had before is still on the map.
    case failed(Layer, BackendError, showsOld: Bool)
    /// Not shown. It keeps `MapNotice` from saying again what it has said, each time the map comes near.
    case tooFar(Layer)
    case empty(Layer)
    /// There are only vehicles of means that the traveller has hidden.
    case hidden

    var layer: Layer {
        switch self {
        case .loading(let layer), .failed(let layer, _, _), .tooFar(let layer), .empty(let layer): layer
        case .hidden: .vehicles
        }
    }
}

/// Its symbol takes the accent colour while the map is not the usual one. Another symbol would make the button again and
/// close the menu at the first choice.
struct MapLayersMenu: View {
    @Bindable var model: MapModel

    var body: some View {
        Menu {
            Section("Fermate e mezzi") {
                ForEach(Mode.transit, id: \.self) { mode in
                    Toggle(isOn: $model.layers.shows(mode)) { Label(mode.transitName, systemImage: mode.mapSymbol) }
                }
            }
            Section {
                Toggle(isOn: $model.layers.showsVehicles) {
                    Label("Mezzi in tempo reale", systemImage: "dot.radiowaves.up.forward")
                }
                Toggle(isOn: $model.layers.showsSharing) { Label("Mezzi condivisi", systemImage: "bicycle") }
            }
        } label: {
            Image(systemName: "square.3.layers.3d")
                .font(.title3)
                .frame(minWidth: 32, minHeight: 32)
                .foregroundStyle(changes.isEmpty ? AnyShapeStyle(.foreground) : AnyShapeStyle(.tint))
        }
        .menuActionDismissBehavior(.disabled)
        // The order of the code, also when it opens upwards.
        .menuOrder(.fixed)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Livelli della mappa")
        .accessibilityValue(changes.joined(separator: ", "))
    }

    private var changes: [String] {
        let layers = model.layers
        return Mode.transit.filter(layers.hiddenModes.contains).map { String(localized: "senza \($0.transitName.lowercased())") }
            + (layers.showsVehicles ? [String(localized: "con i mezzi in tempo reale")] : [])
            + (layers.showsSharing ? [String(localized: "con i mezzi condivisi")] : [])
    }
}

extension Binding<MapLayers> {
    fileprivate func shows(_ mode: Mode) -> Binding<Bool> {
        Binding<Bool> {
            !wrappedValue.hiddenModes.contains(mode)
        } set: { isOn in
            if isOn { wrappedValue.hiddenModes.remove(mode) } else { wrappedValue.hiddenModes.insert(mode) }
        }
    }
}
