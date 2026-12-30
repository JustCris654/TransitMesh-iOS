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
                        LabeledContent("Vicino a") { Text(near).foregroundStyle(Color.primary) }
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
                .labelStyle(.square)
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
        let docks = station.isReturning ? station.freeDocks : nil
        let figures =
            spot.available.map { Figure(count: $0.count, text: $0.mode.shared($0.count)) }
            + (docks.map { [Figure(count: $0, text: String(localized: "\($0) posti liberi"))] } ?? [])
        if !figures.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    ForEach(figures, id: \.text) { figure in
                        // Each as wide as the widest one: "monopattini" would break inside the word.
                        ZStack {
                            ForEach(figures, id: \.text) { $0.hidden() }
                            figure
                        }
                    }
                }
                VStack(spacing: 6) { ForEach(figures, id: \.text) { $0 } }
            }
            // They are blocks themselves, with the margins of the others. A row has 2 points at its end already.
            .listRowInsets(.leading, 12 - PanelMargin.list)
            .listRowInsets(.trailing, 10 - PanelMargin.list)
            .listRowInsets(.vertical, 3)
            .rowGround(.panel)
        }
        // The accent colour is for what can be tapped.
        Group {
            if spot.available.isEmpty {
                Label(spot.facts[0], systemImage: (system?.modes.first ?? .bicycle).vehicleSymbol)
            }
            if docks == nil, let text = station.docks { Label(text, systemImage: "parkingsign") }
        }
        .listItemTint(Color.primary)
    }
}

/// How many there are of something, to be read from afar.
private struct Figure: View {
    let count: Int
    /// "5 bici".
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(count, format: .number).font(.figure)
            // With the plural of the count, which has the larger text.
            Text(text.drop { $0 != " " }.dropFirst()).font(.detail, weight: .semibold)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.accentGround, in: .rect(cornerRadius: 18))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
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
                Text(spot.name).font(.direction)
                Text(
                    (rental.map { [$0.systemName, $0.rangeSentence].compactMap(\.self) } ?? spot.facts).joined(
                        separator: " · ")
                )
                .font(.detail).foregroundStyle(.quiet)
            }
        } icon: {
            Image(systemName: (rental?.mode ?? spot.available.first?.mode ?? .bicycle).vehicleSymbol)
        }
        .labelStyle(.square)
        .accessibilityElement(children: .combine)
    }
}
