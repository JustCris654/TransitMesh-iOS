import Backend
import Domain
import Foundation
import Observation

/// The same visit on the journey page and in live guidance. Once the outbound is chosen, a new search is only
/// for the way back. A clock tick or a position never starts a second request while one is in flight.
@Observable
final class ReturnModel {
    private(set) var visit: Visit {
        didSet { if visit.hasArrived { remember(visit) } }
    }
    private(set) var isUncertain = false
    private var lostReturn: (id: Journey.ID, departure: ServiceTime)?
    var changedFrom: ServiceTime? { lostReturn?.departure }
    private(set) var failure: BackendError?
    var isSearching: Bool { needsSearch && failure == nil }
    private(set) var receivedAt: Date
    private(set) var isIncomplete = false
    var showsChoices = false
    var isGuided = false

    @ObservationIgnored private let backend: BackendClient
    private let remember: (Visit) -> Void
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var nextCheck = Date.distantPast
    @ObservationIgnored private var lastSearch = Date.distantPast
    private var needsSearch = false

    init(_ visit: Visit, backend: BackendClient, remember: @escaping (Visit) -> Void) {
        self.visit = visit
        self.backend = backend
        self.remember = remember
        receivedAt = visit.choices.first?.legs.compactMap { $0.ride?.knownAt }.max() ?? .now
    }

    var selected: Journey? { isUncertain ? nil : visit.choices.first }

    /// The guide can lose the way, or go back to an earlier step after a correction.
    func follow(arrival: Date?, hasArrived: Bool) {
        if visit.hasArrived != hasArrived { visit.hasArrived = hasArrived }
        update(arrival: arrival)
    }

    func predict(arrival: Date?) {
        guard !visit.hasArrived else { return }
        update(arrival: arrival)
    }

    private func update(arrival: Date?) {
        guard let arrival else {
            guard !isUncertain else { return }
            isUncertain = true
            cancel()
            return
        }
        if isUncertain { isUncertain = false }
        guard visit.arrival.instant != arrival else { return }
        let previous = selected
        visit.arrival.instant = arrival
        if recovered {
            // The vehicle made up the delay before the replacement search completed.
            cancel()
            (lostReturn, needsSearch, failure) = (nil, false, nil)
            nextCheck = .distantPast
        } else if let previous, previous.departure.instant < visit.earliest.instant, previous.id != selected?.id {
            lost(previous)
        }
    }

    /// Two successive delays can hide two returns. Both may reappear, whichever the traveller now prefers.
    private var recovered: Bool {
        guard let lostReturn else { return false }
        return visit.choices.contains { $0.id == lostReturn.id }
    }

    private func lost(_ previous: Journey) {
        lostReturn = (previous.id, previous.departure)
        needsSearch = true
        // A vehicle can move its arrival every second. Invalid options disappear immediately, even during the pause.
        nextCheck = lastSearch + 15
    }

    func choose(_ journey: Journey) {
        guard visit.choose(journey) else { return }
        cancel()
        (showsChoices, needsSearch, lostReturn, failure) = (false, false, nil, nil)
        nextCheck = .distantPast
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    func search() {
        cancel()
        needsSearch = true
        nextCheck = .distantPast
        check(at: .now)
    }

    /// A valid return needs only the news of its rides, and only when departure is near. A change of arrival
    /// that still leaves enough time does not cause a search.
    func check(at now: Date) {
        guard !isUncertain else { return }
        if let moved = visit.leavingNow(at: now) { visit = moved }
        guard task == nil, now >= nextCheck else { return }
        if let journey = selected, !needsSearch {
            guard journey.departure.instant <= now + 3600 else {
                nextCheck = journey.departure.instant - 3600
                return
            }
            guard journey.arrival.map({ $0.instant > now }) == true, journey.legs.contains(where: { $0.ride != nil }) else {
                nextCheck = .distantFuture
                return
            }
            let request = visit.request(at: now)
            task = Task { [weak self, backend] in
                do {
                    let news = try await backend.news(of: journey, from: request, alternatives: false, at: now)
                    guard !Task.isCancelled, let self else { return }
                    finish(at: now)
                    if let news {
                        visit.update(journey, with: news)
                        if selected?.id != journey.id {
                            lost(journey)
                            check(at: .now)
                        }
                    }
                } catch { self?.failed(error) }
            }
        } else {
            lastSearch = now
            let request = visit.request(at: now)
            needsSearch = true
            task = Task { [weak self, backend] in
                do {
                    let plan = try await backend.journeys(request)
                    guard !Task.isCancelled, let self else { return }
                    isIncomplete = !plan.silentFeeds.isEmpty || !plan.expiredFeeds.isEmpty
                    // A delay during the request can put every answer before the new limit. Do not lose a later
                    // choice already in hand or claim that a search for the new limit found nothing.
                    var latest = visit
                    latest.replaceReturns(with: plan, for: request)
                    if latest.choices.isEmpty && isIncomplete {
                        failed(BackendError.timetablesUnavailable)
                        return
                    }
                    if latest.choices.isEmpty, case .departure(let asked) = request.time, asked < visit.earliest.instant {
                        task = nil
                        needsSearch = true
                        nextCheck = lastSearch + 15
                        return
                    }
                    finish(at: plan.receivedAt)
                    visit = latest
                    if recovered { lostReturn = nil }
                    needsSearch = false
                    if selected == nil { nextCheck = plan.receivedAt + Refresh.liveLimit }
                } catch { self?.failed(error) }
            }
        }
    }

    private func finish(at now: Date) {
        (failure, task) = (nil, nil)
        receivedAt = now
        nextCheck = now + 30
    }

    private func failed(_ error: Error) {
        guard !Task.isCancelled else { return }
        let problem = error as? BackendError ?? .broken("\(error)")
        (failure, task) = (problem, nil)
        nextCheck = Refresh.pause(after: problem).map { .now + Double($0.components.seconds) } ?? .distantFuture
    }
}
