import Domain
import SwiftUI

/// The card of a shared vehicle or of a station. When there are several at one point it lists them first.
struct SharedScreen: View {
    let model: SharedModel

    @Environment(LocationService.self) private var location

    var body: some View {
        PanelList {
            CutTitle(title: spot.name, detail: detail)
            if model.isGone {
                Notice(
                    title: String(localized: "Non è più qui"),
                    detail: String(localized: "Qualcuno l'ha preso, o l'operatore l'ha tolto."), symbol: "mappin.slash")
            } else {
                Section {
                    if let failure = model.failure {
                        FailureRow(failure: failure, receivedAt: model.updatedAt, retry: model.retry)
                    }
                    if spot.count > 1 {
                        ForEach(spot.parts) { part in
                            NavigationLink(value: Page.shared(part)) { PartRow(spot: part) }
                                .getsFocusBack { $0 == .shared(part) }
                        }
                    } else if let station = spot.stations.first {
                        StationRows(station: station, system: system)
                    } else if let rental = spot.vehicles.first?.rental {
                        VehicleRows(rental: rental)
                    }
                    if let near = model.address.end?.name {
                        Label("Vicino a \(near)", systemImage: "mappin.and.ellipse").listItemTint(.monochrome)
                    }
                }
                Section {
                    if let end { GoHereButton(end: end) }
                    if spot.count == 1, let name = operatorName {
                        OperatorButton(name: name, link: spot.vehicles.first?.rental.link, site: system?.url)
                    }
                } footer: {
                    if model.failure == nil { AgeText(receivedAt: model.updatedAt) }
                }
            }
        }
        .pageTitle(spot.name, detail: detail, failure: model.failure, receivedAt: model.updatedAt)
        .whileVisible(id: model.attempt) { await model.refresh() }
        .task { if let point = spot.coordinate { await model.address.find(at: point) } }
        .task { await location.keepUpdating() }
    }

    private var spot: SharedSpot { model.spot }

    private var system: SharingSystem? {
        spot.count == 1
            ? (spot.stations.first?.id.system ?? spot.vehicles.first?.rental.systemID).flatMap { model.systems[$0] } : nil
    }

    private var operatorName: String? { system?.name ?? spot.vehicles.first?.rental.systemName }

    private var detail: String {
        [spot.count == 1 ? operatorName : nil, spot.coordinate.flatMap(location.distance).map(Texts.distance)]
            .compactMap(\.self).joined(separator: " · ")
    }

    /// A station has a name of its own. A vehicle is only where it is: tomorrow it is gone.
    private var end: JourneyEnd? {
        guard let point = spot.coordinate else { return nil }
        if spot.count == 1, let station = spot.stations.first {
            return .address(Address(kind: .place, name: station.name, coordinate: point))
        }
        return model.address.end ?? .point(point, near: nil)
    }
}

private struct StationRows: View {
    let station: SharingStation
    let system: SharingSystem?

    var body: some View {
        let spot = SharedSpot(stations: [station], receivedAt: .now)
        // The accent colour is for what can be tapped.
        Group {
            if spot.available.isEmpty {
                Label(spot.facts[0], systemImage: (system?.modes.first ?? .bicycle).vehicleSymbol)
            }
            ForEach(spot.available, id: \.mode) { mode, count in
                Label(mode.shared(count), systemImage: mode.vehicleSymbol)
            }
            if let docks = station.docks { Label(docks, systemImage: "parkingsign") }
        }
        .listItemTint(.monochrome)
    }
}

private struct VehicleRows: View {
    let rental: Rental

    var body: some View {
        Group {
            if let range = rental.rangeText { LabeledContent("Autonomia") { Text(range) } }
            // In the words, and in the language, of the operator.
            if let price = rental.price { LabeledContent("Prezzo") { Text(price) } }
        }
        .foregroundStyle(Color.primary)
    }
}

/// One of several at a point.
private struct PartRow: View {
    let spot: SharedSpot

    var body: some View {
        let rental = spot.vehicles.first?.rental
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(spot.name)
                Text(
                    (rental.map { [$0.systemName, $0.rangeSentence].compactMap(\.self) } ?? spot.facts).joined(
                        separator: " · ")
                )
                .font(.footnote).foregroundStyle(.quiet)
            }
        } icon: {
            Image(systemName: (rental?.mode ?? spot.available.first?.mode ?? .bicycle).vehicleSymbol)
        }
        .accessibilityElement(children: .combine)
    }
}
