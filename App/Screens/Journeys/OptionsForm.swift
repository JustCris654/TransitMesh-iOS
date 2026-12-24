import Domain
import SwiftUI

/// The options of every search, over the journeys. They count when it closes: any number of changes is one search.
struct OptionsSheet: View {
    let preferences: Preferences
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PanelList { OptionsForm(preferences: preferences) }
                .navigationTitle("Opzioni")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } }
                }
        }
        // Full, so that all of them are in sight: the system makes such a sheet opaque.
        .environment(\.isOnGlass, false)
    }
}

/// Sections of a list: the same ones over the journeys and in the page of the settings.
struct OptionsForm: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Section("Mezzi") {
            ForEach(Mode.transit, id: \.self) { mode in
                Toggle(isOn: $preferences.options.uses(mode)) { Label(mode.transitName, systemImage: mode.transitSymbol) }
            }
        }
        Section("A piedi e cambi") {
            Picker("Passo", selection: $preferences.options.pace) {
                Text("Lento").tag(JourneyOptions.Pace.slow)
                Text("Normale").tag(JourneyOptions.Pace.normal)
                Text("Veloce").tag(JourneyOptions.Pace.fast)
            }
            Picker("A piedi fino alla fermata", selection: $preferences.options.maxWalk) {
                ForEach(JourneyOptions.walks, id: \.self) { Text(Texts.distance(Double($0))).tag($0) }
            }
            Picker("Cambi", selection: $preferences.options.maxChanges) {
                // Short, because a picker cuts what does not fit in large text.
                Text("Tutti").tag(Int?.none)
                Text("Nessuno").tag(Int?.some(0))
                ForEach(1..<4) { Text("Fino a \($0)").tag(Int?.some($0)) }
            }
        }
        // What is chosen: the grey of the system has 3:1.
        .tint(.quiet)
        Section("Mezzi condivisi") {
            ForEach(Mode.shared, id: \.self) { mode in
                Toggle(isOn: $preferences.options.shares(mode)) { Label(mode.sharedNames, systemImage: mode.sharedSymbol) }
            }
        }
        if !preferences.options.changes.isEmpty {
            Section { Button("Torna alle opzioni normali") { preferences.options = JourneyOptions() } }
        }
    }
}

extension Binding<JourneyOptions> {
    fileprivate func uses(_ mode: Mode) -> Binding<Bool> {
        Binding<Bool> {
            !wrappedValue.avoided.contains(mode)
        } set: { isOn in
            if isOn { wrappedValue.avoided.remove(mode) } else { wrappedValue.avoided.insert(mode) }
        }
    }

    fileprivate func shares(_ mode: Mode) -> Binding<Bool> {
        Binding<Bool> {
            wrappedValue.shared.contains(mode)
        } set: { isOn in
            if isOn { wrappedValue.shared.insert(mode) } else { wrappedValue.shared.remove(mode) }
        }
    }
}

nonisolated extension JourneyOptions {
    /// Metres to the first stop, and from the last one.
    static let walks = [500, 1000, 2000, 3000, 5000]

    /// What is on, in words: "senza bus", "al massimo 1 cambio".
    var changes: [String] {
        let usual = JourneyOptions()
        var changes = Mode.transit.filter(avoided.contains).map { String(localized: "senza \($0.transitName.lowercased())") }
        changes += Mode.shared.filter(shared.contains).map { String(localized: "con \($0.sharedNames.lowercased())") }
        if let maxChanges {
            changes.append(
                maxChanges == 0 ? String(localized: "senza cambi") : String(localized: "al massimo \(maxChanges) cambi"))
        }
        if maxWalk != usual.maxWalk { changes.append(String(localized: "a piedi fino a \(Texts.distance(Double(maxWalk)))")) }
        switch pace {
        case .slow: changes.append(String(localized: "passo lento"))
        case .normal: break
        case .fast: changes.append(String(localized: "passo veloce"))
        }
        return changes
    }
}

nonisolated extension Mode {
    var sharedName: String {
        switch self {
        case .bicycle: String(localized: "Bici condivisa")
        case .scooter: String(localized: "Monopattino condiviso")
        case .moped: String(localized: "Scooter condiviso")
        default: String(localized: "Auto condivisa")
        }
    }

    var sharedSymbol: String {
        switch self {
        case .bicycle: "bicycle"
        case .scooter: "scooter"
        case .moped: "moped.fill"
        default: "car.fill"
        }
    }

    var transitName: String {
        switch self {
        case .rail: String(localized: "Treni e metro")
        case .tram: String(localized: "Tram")
        case .ferry: String(localized: "Battelli")
        default: String(localized: "Bus")
        }
    }

    fileprivate var transitSymbol: String {
        switch self {
        case .rail: "train.side.front.car"
        case .tram: "tram.fill"
        case .ferry: "ferry.fill"
        default: "bus.fill"
        }
    }

    fileprivate var sharedNames: String {
        switch self {
        case .bicycle: String(localized: "Bici")
        case .scooter: String(localized: "Monopattini")
        case .moped: String(localized: "Scooter")
        default: String(localized: "Auto")
        }
    }
}
