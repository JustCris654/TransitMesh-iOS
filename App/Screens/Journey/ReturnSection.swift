import Domain
import SwiftUI

/// The visit between the two journey lines, or under the instructions on the way out.
struct ReturnSection: View {
    @Bindable var model: ReturnModel
    let now: Date

    var body: some View {
        let visit = model.visit
        Section {
            if model.isUncertain {
                JourneyMissingRow(text: String(localized: "Verifico il ritorno appena conosco l'arrivo."))
            } else {
                if let failure = model.failure {
                    FailureRow(failure: failure, receivedAt: model.receivedAt, retry: model.search)
                } else if model.isIncomplete {
                    JourneyMissingRow(text: String(localized: "Non ho potuto verificare tutti i ritorni"))
                }
                if let previous = model.changedFrom {
                    let time = previous.moment(from: now)
                    JourneyMissingRow(text: String(localized: "Il ritorno con partenza \(time) non è più possibile."))
                }
                if model.isSearching {
                    HStack {
                        ProgressView()
                        Text("Cerco un nuovo ritorno")
                    }
                }
                if let back = model.selected {
                    let isOld = model.failure != nil && now.timeIntervalSince(model.receivedAt) > Refresh.liveLimit
                    VStack(alignment: .leading, spacing: 6) {
                        StayLabel(visit: visit, back: back)
                        if visit.earliest.instant > now {
                            Text("Puoi ripartire \(visit.earliest.moment(from: now)) o più tardi.").font(.detail)
                        }
                    }
                    let chosen = summary(back)
                    JourneyRow(journey: chosen, isOld: isOld, direction: "Ritorno")
                        .accessibilityLabel("Ritorno. \(chosen.spoken)")
                    if back.departure.instant <= now - 60, !model.isSearching {
                        Button("Cerca un altro ritorno", action: model.search)
                    }
                    let others = visit.choices.dropFirst().filter { $0.departure.instant > now - 60 }
                    if !others.isEmpty {
                        DisclosureGroup(isExpanded: $model.showsChoices) {
                            ForEach(others.indices, id: \.self) { index in
                                let other = others[index]
                                ReturnChoice(model: model, journey: other, summary: summary(other), isOld: isOld)
                            }
                        } label: {
                            Text("Altri ritorni").font(.row, weight: .semibold).foregroundStyle(.tint)
                                .frame(minHeight: 44)
                        }
                        .disclosureGroupStyle(RowsDisclosureStyle())
                        .listRowInsets(.vertical, 0)
                    }
                } else if model.failure == nil, !model.isSearching {
                    JourneyMissingRow(text: String(localized: "Nessun ritorno compatibile"))
                    Button("Cerca di nuovo", action: model.search)
                }
            }
        }
        .onChange(of: model.changedFrom) { _, oldTime in
            if let oldTime {
                let time = oldTime.moment(from: now, isSpoken: true)
                VoiceOver.say(String(localized: "Il ritorno con partenza \(time) non è più possibile."), afterOthers: true)
            }
        }
    }

    private func summary(_ journey: Journey) -> JourneySummary {
        JourneySummary(journey, label: nil, hasLeft: journey.departure.instant < now - 60, now: now)
    }
}

private struct ReturnChoice: View {
    let model: ReturnModel
    let journey: Journey
    let summary: JourneySummary
    let isOld: Bool

    @State private var confirms = false
    @State private var pending: Journey?

    var body: some View {
        let duration = Texts.spokenDuration(minutes: model.visit.minutes(until: journey))
        Button {
            if model.isGuided {
                pending = journey
                confirms = true
            } else {
                model.choose(journey)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                JourneyRow(journey: summary, isOld: isOld)
                StayLabel(visit: model.visit, back: journey)
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ritorno. \(summary.spoken). Permanenza di \(duration)")
        .accessibilityHint("Scegli questo ritorno")
        .confirmationDialog("Vuoi cambiare il ritorno?", isPresented: $confirms, titleVisibility: .visible, presenting: pending) {
            choice in
            Button("Scegli questo ritorno") { model.choose(choice) }
        } message: { choice in
            Text("Parti \(choice.departure.moment(from: .now)).")
        }
    }
}
