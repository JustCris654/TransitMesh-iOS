import Domain
import SwiftUI

/// A way on the own vehicle, the place where it is left or was left, and what the app remembers of it.
struct OwnVehicleRow: View {
    let row: JourneyModel.Row
    let index: Int
    let ride: OwnRide
    let journey: Journey
    let model: JourneyModel

    @Environment(SavedPlacesModel.self) private var saved
    @Environment(\.openURL) private var openURL

    private var leg: Leg { journey.legs[index] }
    /// It stands where the way starts. Else it is left where the way ends.
    private var isTaken: Bool { leg.from.isVehiclePlace }
    private var place: LegEnd { isTaken ? leg.from : leg.to }

    var body: some View {
        switch row {
        case .leg: way.on(Rail(below: .own))
        case .parking:
            let ring = Rail.Ring(color: Color(.systemGray), isFilled: true)
            parking.on(Rail(above: isTaken ? .walk : .own, ring: ring, below: isTaken ? .own : .walk))
        default: memory.on(Rail(below: isTaken ? .own : .walk))
        }
    }

    // MARK: The way

    private var way: some View {
        PairLayout {
            LegButton(index: index, journey: journey, model: model, spoken: spokenWay) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: ride.mode.vehicleSymbol)
                        Text(way(Texts.duration(.seconds(leg.minutes * 60))))
                        OnMapMark(isShown: model.legOnMap == index)
                    }
                    Text(facts.joined(separator: " · ")).font(.footnote)
                }
                .padding(.vertical, Rail.padding)
            }
            .accessibilityAddTraits(.isHeader)
        } trailing: {
            if ride.mode == .car {
                // Its way is without traffic and without words: who drives has a navigator.
                Button(action: drive) {
                    Text("Apri in Mappe").frame(minHeight: 44).contentShape(.rect)
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            } else if leg.needsDirections {
                DetailButton(
                    title: String(localized: "Indicazioni"),
                    spoken: String(localized: "Indicazioni con \(ride.mode.ownName)"), detail: .directions(index), model: model)
            }
        }
    }

    private func way(_ duration: String) -> String { String(localized: "\(duration) con \(ride.mode.ownName)") }

    private var facts: [String] {
        // A part of the minutes: without a word of it the way looks slow.
        let pause = Int((Double(ride.taking + ride.leaving) / 60).rounded())
        return [
            Texts.distance(Double(leg.distance)),
            ride.mode == .car ? String(localized: "tempo senza traffico") : nil,
            pause == 0
                ? nil
                : journey.use == .onBoard
                    ? String(localized: "inclusi \(pause) min alla fermata")
                    : ride.leaving > 0
                        ? String(localized: "inclusi \(pause) min per parcheggiare")
                        : String(localized: "inclusi \(pause) min per partire"),
            leg.pushedText(leg.pushed(from: 0, to: leg.path.count - 1), of: leg.distance),
        ].compactMap(\.self)
    }

    private var spokenWay: String {
        ([way(Texts.spokenDuration(minutes: leg.minutes))] + facts).joined(separator: ", ")
    }

    private func drive() {
        let end = leg.to.coordinate
        if let maps = URL(string: "https://maps.apple.com/?daddr=\(end.latitude),\(end.longitude)&dirflg=d") { openURL(maps) }
    }

    // MARK: The parking place

    private var parking: some View {
        LegButton(index: index, journey: journey, model: model, spoken: spokenPlace) {
            StopText(
                name: name, note: notes.isEmpty ? nil : Text(notes.joined(separator: " · ").asSentence), clock: time.clock
            )
            .padding(.vertical, Rail.padding)
        }
    }

    private var time: ServiceTime { (isTaken ? leg.departure : leg.arrival).best }

    private var name: String {
        place.placeName ?? model.open.request.options.own?.parked?.name
            ?? String(localized: "Dove hai lasciato \(ride.mode.ownShortName)")
    }

    /// What is known of it.
    private var notes: [String] {
        guard case .parking(let parking) = place.kind else { return [] }
        if parking.kind == .noneKnown {
            // Its name is that of the stop.
            return [
                ride.mode == .scooter
                    ? String(localized: "Nessun parcheggio bici noto: cerca dove legarlo")
                    : String(localized: "Nessun parcheggio bici noto: cerca dove legarla")
            ]
        }
        let isInName = place.name.isEmpty || place.name.localizedStandardContains(parking.kindText)
        return (isInName ? [] : [parking.kindText]) + parking.facts
    }

    private var spokenPlace: String {
        let name =
            isTaken
            ? String(localized: "Riprendi \(ride.mode.ownName): \(name)")
            : String(localized: "Lascia \(ride.mode.ownName): \(name)")
        return ([name, time.spokenClock] + notes).joined(separator: ", ")
    }

    // MARK: What the app remembers

    @ViewBuilder private var memory: some View {
        if isTaken {
            Button {
                saved.change { $0.parked = nil }
            } label: {
                Text("Ho ripreso \(ride.mode.ownShortName)").frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
        } else {
            // One vehicle at a time: another place takes the place of this one.
            Toggle(
                "Ricorda che \(ride.mode.ownShortName) è qui",
                isOn: Binding {
                    journey.vehiclePlace(at: index, is: saved.places.parked)
                } set: { isHere in
                    let parked = isHere ? journey.parked(at: index) : nil
                    saved.change { $0.parked = parked }
                }
            )
        }
    }
}

nonisolated extension Journey {
    /// Whether the app remembers the own vehicle at the parking place of the leg at `index`.
    func vehiclePlace(at index: Int, is parked: ParkedVehicle?) -> Bool {
        let leg = legs[index]
        guard let parked, parked.mode == leg.mode else { return false }
        if leg.from.isVehiclePlace { return parked.coordinate.distance(to: leg.from.coordinate) < 5 }
        // One of another day, that nobody has taken back in the app: this journey leaves it there again.
        return parked.coordinate.distance(to: leg.to.coordinate) < 5
            && abs(parked.since.instant.distance(to: leg.arrival.best.instant)) < 12 * 3600
    }
}
