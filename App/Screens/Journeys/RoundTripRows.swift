import Domain
import SwiftUI

struct StayButton: View {
    let model: JourneysModel

    var body: some View {
        Button(action: model.editStay) {
            if let minutes = model.route.minimumStay {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.left.arrow.right")
                    Text("Ritorno dopo almeno \(Texts.duration(.seconds(minutes * 60)))")
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").imageScale(.small)
                }
                .inChip()
                .accessibilityLabel("Ritorno dopo almeno \(Texts.spokenDuration(minutes: minutes))")
            } else {
                Label("Aggiungi ritorno", systemImage: "plus").font(.row, weight: .semibold)
                    .frame(minHeight: 44).contentShape(.rect)
            }
        }
        .buttonStyle(.borderless)
        .listRowInsets(.vertical, 0)
    }
}

/// One row for the complete outing, in the planner's order. A tap opens it with all the other returns.
struct RoundTripRows: View {
    let model: JourneysModel
    let trips: RoundTripPlan
    let failure: BackendError?
    @Environment(Router.self) private var router

    var body: some View {
        if trips.groups.isEmpty {
            let partial = trips.isIncomplete || !trips.silentFeeds.isEmpty || !trips.expiredFeeds.isEmpty
            Notice(
                title: model.emptyTitle(trips),
                detail: partial ? BackendError.timetablesUnavailable.detail : nil,
                symbol: partial ? "exclamationmark.circle" : "clock",
                actionTitle: partial ? "Riprova" : trips.outboundFound ? "Modifica durata" : "Opzioni",
                action: partial ? model.searchAgain : trips.outboundFound ? model.editStay : { model.sheet = .options },
                others: [.init(title: "Solo andata") { router.show(model.oneWay) }])
        } else {
            Section {
                if let failure { FailureRow(failure: failure, receivedAt: trips.receivedAt, retry: model.searchAgain) }
                if trips.isIncomplete { JourneyMissingRow(text: String(localized: "Non ho potuto verificare tutti i ritorni")) }
                if !trips.silentFeeds.isEmpty { JourneyMissingRow(text: model.feedNames.silence(of: trips.silentFeeds)) }
                if !trips.expiredFeeds.isEmpty { JourneyMissingRow(text: model.feedNames.absence(of: trips.expiredFeeds)) }
                if model.isTooLate {
                    Button("Aggiorna", action: model.searchAgain).rowGround(.panel)
                }
                ForEach(trips.groups, id: \.visit.id) { group in
                    if let back = group.visit.choices.first, group.outbound.arrival != nil {
                        JourneyLink(journey: group.outbound, model: model, visit: group.visit) {
                            RoundTripRow(
                                group: group, back: back, reason: reason(for: group, returning: back), model: model)
                        }
                        .reportsScroll(group.outbound.id, to: model.scroll)
                        .rowGround(.neutral, isAlone: true)
                    } else {
                        Button("Cerca un nuovo ritorno", action: model.searchAgain).rowGround(.attention)
                    }
                }
            } footer: {
                if failure == nil { AgeText(receivedAt: trips.receivedAt) }
            }
        }
    }

    private func reason(for group: RoundTripPlan.Group, returning back: Journey) -> String? {
        let others = trips.groups.filter { !model.hasLeft($0.outbound) && $0.visit.choices.first != nil }
        guard !model.hasLeft(group.outbound), others.count > 1 else { return nil }
        if others.allSatisfy({ $0.outbound.departure >= group.outbound.departure }),
            others.contains(where: { $0.outbound.departure > group.outbound.departure })
        {
            return String(localized: "parti prima")
        }
        let minutes = group.outbound.minutesOnFoot + back.minutesOnFoot
        let walks = others.compactMap { other in
            other.visit.choices.first.map { other.outbound.minutesOnFoot + $0.minutesOnFoot }
        }
        if walks.min() == minutes, walks.contains(where: { $0 > minutes }) { return String(localized: "meno a piedi") }
        return nil
    }
}

private struct RoundTripRow: View {
    let group: RoundTripPlan.Group
    let back: Journey
    let reason: String?
    let model: JourneysModel

    var body: some View {
        let left = model.hasLeft(group.outbound)
        let out = summary(group.outbound, hasLeft: left, time: model.time)
        let returning = summary(back, hasLeft: left, time: .now)
        let stay = group.visit.minutes(until: back)
        let spoken = Texts.spokenDuration(minutes: stay)
        let walk = group.outbound.minutesOnFoot + back.minutesOnFoot
        VStack(alignment: .leading, spacing: 6) {
            JourneyRow(journey: out, isOnMap: model.shown == group.outbound.id, isOld: model.isFailedAndOld, direction: "Andata")
            Divider()
            StayLabel(visit: group.visit, back: back)
            Divider()
            JourneyRow(journey: returning, isOld: model.isFailedAndOld, direction: "Ritorno")
            PairLayout {
                if walk > 0 { Text("\(Texts.duration(.seconds(walk * 60))) a piedi in tutto").font(.detail) }
            } trailing: {
                if let reason { ReasonLabel(text: reason).font(.detail) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Andata. \(out.spoken). Permanenza di \(spoken). Ritorno. \(returning.spoken)")
        .accessibilityValue(reason ?? "")
    }

    /// The bar shows the line. Keep transfers, rentals, private vehicles and every warning with their direction.
    private func summary(_ journey: Journey, hasLeft: Bool, time: JourneyRequest.Time) -> JourneySummary {
        var summary = JourneySummary(journey, label: nil, hasLeft: hasLeft, time: time, now: model.now)
        if journey.changes.isEmpty, journey.use == nil, journey.legs.allSatisfy({ $0.ride != nil || $0.mode == .walk }) {
            summary.facts = []
        }
        return summary
    }
}

struct StayLabel: View {
    let visit: Visit
    let back: Journey

    var body: some View {
        let minutes = visit.minutes(until: back)
        let extra = minutes - visit.minimumMinutes
        PairLayout {
            Label("Permanenza \(Texts.duration(.seconds(minutes * 60)))", systemImage: "hourglass")
                .font(.detail, weight: .semibold)
        } trailing: {
            if extra > 0 { Text("\(Texts.duration(.seconds(extra * 60))) in più").font(.detail) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Permanenza di \(Texts.spokenDuration(minutes: minutes))")
    }
}

extension Visit {
    /// Count only complete minutes spent there. The clocks on either side omit seconds.
    func minutes(until back: Journey) -> Int { Int(back.departure.instant.timeIntervalSince(arrival.instant) / 60) }
}
