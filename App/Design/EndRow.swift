import Domain
import SwiftUI

/// A stop, an address or a point of the map, to choose it or to open it: what it is, where, and how far.
struct EndRow: View {
    let end: JourneyEnd
    /// Its title and symbol come in the place of those of the end.
    var ownPlace: OwnPlace?
    /// Metres from the traveller.
    let distance: Double?

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        PairLayout {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    // The end of a long name is what tells two stops of the same street apart.
                    Text(ownPlace?.title ?? end.title).lineLimit(textSize.isAccessibilitySize ? nil : 2)
                    Text(details.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(textSize.isAccessibilitySize ? nil : 1)
                }
                .multilineTextAlignment(.leading)
            } icon: {
                Image(systemName: ownPlace?.symbol ?? end.symbol)
            }
        } trailing: {
            if let distance { Text(Texts.distance(distance)).font(.footnote).monospacedDigit() }
        }
        // All of the row can be tapped, also when it has a second button.
        .padding(.vertical, 9)
        .contentShape(.rect)
        .listRowInsets(.vertical, 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var details: [String] {
        let isKindKnown = ownPlace != nil && !end.isStreetOnly
        let town = end.town(isFar: distance.map { $0 > 20_000 } ?? true)
        return [ownPlace == nil ? nil : end.title, isKindKnown ? nil : end.kindName, town].compactMap(\.self)
    }

    private var spoken: String {
        ([ownPlace?.title ?? end.title] + details + [distance.map(Texts.spokenDistance)].compactMap(\.self)).joined(
            separator: ", ")
    }
}

extension JourneyEnd {
    var title: String { name ?? String(localized: "Punto sulla mappa") }

    /// For rows whose text is not known yet.
    static let placeholder = JourneyEnd.address(
        Address(
            kind: .address, name: "Una strada qualunque", locality: "Una città",
            coordinate: Coordinate(latitude: 0, longitude: 0)))

    fileprivate var isStreetOnly: Bool {
        if case .address(let address) = self { address.isStreetOnly } else { false }
    }

    /// What it is, in a word.
    fileprivate var kindName: String? {
        switch self {
        case .stop(let stop): stop.modes.main == .rail ? String(localized: "Stazione") : String(localized: "Fermata")
        case .address(let address): address.isStreetOnly ? String(localized: "Senza numero civico") : address.kind.name
        case .point(_, let address): address == nil ? nil : String(localized: "Punto sulla mappa")
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .stop(let stop): stop.modes.main.mapSymbol
        case .address(let address): address.kind.symbol
        case .point: "mappin"
        }
    }

    /// "Mestre, Venezia (VE)". Near the traveller the province says nothing new.
    func town(isFar: Bool) -> String? {
        let address: Address? =
            switch self {
            case .stop: nil
            case .address(let address): address
            case .point(_, let address): address
            }
        // "Merano" in Merano.
        let names = [address?.district, locality].compactMap(\.self).filter { $0.lowercased() != name?.lowercased() }
        guard isFar, let province = address?.province else { return names.isEmpty ? nil : names.joined(separator: ", ") }
        return names.isEmpty ? province : "\(names.joined(separator: ", ")) (\(province))"
    }
}

extension Address.Kind {
    fileprivate var name: String {
        switch self {
        case .address: String(localized: "Indirizzo")
        case .street: String(localized: "Via")
        case .town: String(localized: "Località")
        case .stop: String(localized: "Stazione")
        case .airport: String(localized: "Aeroporto")
        case .hotel: String(localized: "Hotel")
        case .shop: String(localized: "Negozio o locale")
        case .health: String(localized: "Salute")
        case .worship: String(localized: "Luogo di culto")
        case .culture: String(localized: "Cultura e studio")
        case .office: String(localized: "Ufficio pubblico")
        case .place: String(localized: "Luogo")
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .address: "mappin.and.ellipse"
        case .street: "road.lanes"
        case .town: "building.2"
        case .stop: "train.side.front.car"
        case .airport: "airplane"
        case .hotel: "bed.double"
        case .shop: "storefront"
        case .health: "cross.case"
        case .worship: "building"
        case .culture: "building.columns"
        case .office: "envelope"
        case .place: "mappin.circle"
        }
    }
}

nonisolated extension Stop {
    init(_ stop: SavedStop) {
        self.init(id: stop.id, name: stop.name, coordinate: stop.coordinate)
    }
}
