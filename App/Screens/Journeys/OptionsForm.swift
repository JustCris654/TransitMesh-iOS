import Domain
import SwiftUI

/// The options of every search, over the journeys. They count when it closes: any number of changes is one search.
struct OptionsSheet: View {
    let model: JourneysModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            // Not by the clock of the model, which would make an open menu again.
            PanelList {
                OptionsForm(preferences: model.preferences, feedNames: model.feedNames, parked: model.parked(at: .now))
            }
            .navigationTitle("Opzioni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { dismiss() } }
            }
        }
        // Its own height, not that of the panel under it.
        .environment(\.isPanelLow, false)
    }
}

/// Sections of a list: the same ones over the journeys and in the page of the settings.
struct OptionsForm: View {
    @Bindable var preferences: Preferences
    let feedNames: FeedNames
    /// The own vehicle that is not with the traveller when they search.
    let parked: ParkedVehicle?

    var body: some View {
        OwnVehicleSection(preferences: preferences, vehicles: feedNames.ownVehicles ?? [:], parked: parked)
        Section("Mezzi") {
            ForEach(Mode.transit, id: \.self) { mode in
                Toggle(isOn: $preferences.options.uses(mode)) {
                    // Here and not around it: a toggle in a list gives its label a style of its own.
                    Label(mode.transitName, systemImage: mode.transitSymbol).labelStyle(.square)
                }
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
                Toggle(isOn: $preferences.options.shares(mode)) {
                    // Here and not around it: a toggle in a list gives its label a style of its own.
                    Label(mode.sharedNames, systemImage: mode.vehicleSymbol).labelStyle(.square)
                }
            }
        }
        if !feedNames.possible(preferences.options).changes.isEmpty {
            Section { Button("Torna alle opzioni normali") { preferences.options = JourneyOptions() } }
        }
    }
}

/// What the traveller has with them, and what the journeys may do with it: only what the server can. Where they have left it
/// does not need the server: who asks for it stands in a garage without a signal.
private struct OwnVehicleSection: View {
    @Bindable var preferences: Preferences
    /// Empty while they are not known.
    let vehicles: [Mode: Set<OwnVehicle.Use>]
    let parked: ParkedVehicle?
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        if !vehicles.isEmpty || saved.places.parked != nil {
            Section("Il tuo mezzo") {
                // Also while another one is chosen, or none: nobody finds again what the app hides.
                if let parked = saved.places.parked {
                    AwayVehicleRow(mode: parked.mode, text: parked.text(at: .now), canBeFetched: false) {
                        saved.change { $0.parked = nil }
                    }
                    .labelStyle(.square)
                }
                if !vehicles.isEmpty { choices }
            }
        }
    }

    @ViewBuilder private var choices: some View {
        Picker("Mezzo", selection: $preferences.options.vehicle(of: vehicles)) {
            Text("Nessuno").tag(Mode?.none)
            ForEach(Mode.own.filter { vehicles[$0] != nil }, id: \.self) { Text($0.ownKind).tag(Mode?.some($0)) }
        }
        .tint(.quiet)
        if let own = preferences.options.own, let possible = vehicles[own.mode] {
            let isParked = parked?.mode == own.mode
            // From where it stands it goes on no ride.
            let uses = isParked ? possible.subtracting([.onBoard]) : possible
            ForEach(OwnVehicle.Use.allCases.filter(uses.contains), id: \.self) { use in
                Toggle(use.name(with: own.mode, isParked: isParked), isOn: $preferences.options.has(use, of: uses))
            }
            // Nobody chooses how far it is from where it stands to their home.
            if !isParked, own.uses != [.wholeWay] {
                Picker(own.mode.rideToStop, selection: $preferences.options.maxRide) {
                    ForEach(OwnVehicle.rides, id: \.self) { Text(Texts.duration(.seconds($0))).tag($0) }
                }
                .tint(.quiet)
            }
        }
    }
}

nonisolated extension OwnVehicle {
    /// Seconds: from the least to the most that the backend takes.
    fileprivate static let rides = [300, 600, 900, 1200, 1800, 2700, 3600]
}

nonisolated extension OwnVehicle.Use {
    fileprivate func name(with mode: Mode, isParked: Bool) -> String {
        switch (self, mode) {
        case (.wholeWay, _): String(localized: "Per tutto il tragitto")
        case (.park, .bicycle) where isParked: String(localized: "Mezzi pubblici, poi in bici")
        case (.park, .scooter) where isParked: String(localized: "Mezzi pubblici, poi in monopattino")
        case (.park, _) where isParked: String(localized: "Mezzi pubblici, poi in auto")
        case (.park, .car): String(localized: "Fino a un parcheggio, poi mezzi pubblici")
        case (.park, _): String(localized: "Fino alla fermata, poi parcheggio")
        case (.onBoard, _): String(localized: "A bordo dei mezzi che la accettano")
        }
    }
}

extension Binding<JourneyOptions> {
    /// A new one with all that the server can do with it.
    fileprivate func vehicle(of vehicles: [Mode: Set<OwnVehicle.Use>]) -> Binding<Mode?> {
        Binding<Mode?> {
            wrappedValue.own.flatMap { vehicles[$0.mode] == nil ? nil : $0.mode }
        } set: { mode in
            wrappedValue.own = mode.map { OwnVehicle(mode: $0, uses: vehicles[$0] ?? []) }
        }
    }

    /// Without the last one of `uses`, those that can be seen, there is no vehicle.
    fileprivate func has(_ use: OwnVehicle.Use, of uses: Set<OwnVehicle.Use>) -> Binding<Bool> {
        Binding<Bool> {
            wrappedValue.own?.uses.contains(use) == true
        } set: { isOn in
            if isOn { wrappedValue.own?.uses.insert(use) } else { wrappedValue.own?.uses.remove(use) }
            if wrappedValue.own?.uses.isDisjoint(with: uses) == true { wrappedValue.own = nil }
        }
    }

    fileprivate var maxRide: Binding<Int> {
        Binding<Int> {
            wrappedValue.own?.maxRide ?? 0
        } set: {
            wrappedValue.own?.maxRide = $0
        }
    }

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
        var changes = own.map { [String(localized: "con \($0.mode.ownName)")] } ?? []
        changes += Mode.transit.filter(avoided.contains).map { String(localized: "senza \($0.transitName.lowercased())") }
        // Their whole name: "con bici" next to "con la tua bici" would be a second one of their own.
        changes += Mode.shared.filter(shared.contains).map { String(localized: "con \($0.sharedName.lowercased())") }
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
    fileprivate var rideToStop: String {
        switch self {
        case .bicycle: String(localized: "In bici fino alla fermata")
        case .scooter: String(localized: "In monopattino fino alla fermata")
        default: String(localized: "In auto fino al parcheggio")
        }
    }

    var sharedName: String {
        switch self {
        case .bicycle: String(localized: "Bici condivisa")
        case .scooter: String(localized: "Monopattino condiviso")
        case .moped: String(localized: "Scooter condiviso")
        default: String(localized: "Auto condivisa")
        }
    }

    var vehicleSymbol: String {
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
