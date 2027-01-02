import Backend
import Domain
import Foundation
import Guidance
import Observation

/// The one guidance of the app, over all its pages and its launches.
@Observable
final class GuidanceService {
    /// Stays after its end, because its page can still be open.
    private(set) var session: GuidanceSession?
    let alerts = GuidanceAlerts()
    private let card = GuidanceCard()
    /// After a tap on an alert or on the card, for an alert that iOS does not show, and at a launch when a guidance goes on, or
    /// cannot and its page says so. `RootView` opens the page and sets it back.
    var isPageWanted = false

    @ObservationIgnored private let file: GuidanceFile

    init(folder: URL) {
        file = GuidanceFile(folder: folder)
        alerts.openPage = { [weak self] in self?.isPageWanted = true }
    }

    var running: GuidanceSession? { session.flatMap { $0.isRunning ? $0 : nil } }
    var savedReturn: OpenJourney? { file.savedReturn }

    func expireReturn(at now: Date) {
        if let savedReturn, !savedReturn.isCurrent(at: now) { file.keepReturn(nil) }
    }

    func returnModel(for open: OpenJourney, backend: BackendClient) -> ReturnModel? {
        guard let visit = open.visit else { return nil }
        if let active = session?.returning, active.visit.id == visit.id { return active }
        if let saved = savedReturn?.visit, saved.id == visit.id { return ReturnModel(saved, backend: backend) }
        return ReturnModel(visit, backend: backend)
    }

    /// A later choice on the return page must also be the one on the home page.
    func remember(_ visit: Visit) {
        guard var open = savedReturn, open.visit?.id == visit.id, visit.hasArrived else { return }
        open.visit = visit
        file.keepReturn(open)
    }

    func start(_ model: JourneyModel) {
        let open = model.current
        let (journey, backend) = (open.journey, model.backend)
        guard let guide = Guide(journey, from: open.request, at: .now) else { return }
        let track = GuidanceTrack(guide, to: open.route.destination?.title)
        let source = GuidanceSession.Source(route: open.route, journey: journey.id, track: track?.name, visit: open.visit)
        end()
        if model.isReturnLine || open.visit != nil { file.keepReturn(nil) }
        file.begin(guide, from: source)
        run(guide, from: source, backend, track, card: nil, returning: model.returning)
    }

    func end() {
        session?.end()
    }

    func changeServer() {
        end()
        file.keepReturn(nil)
        session = nil
    }

    /// Goes on with what an earlier process left. From the start of the app, before anything asynchronous. And when the app
    /// comes to the front without a guidance: before the first unlock of the phone the file cannot be read.
    func resume(_ backend: BackendClient) {
        file.restoreReturn()
        guard let (head, state) = file.read() else {
            // One that cannot be read yet still has its card.
            if !file.exists { card.end() }
            return
        }
        guard let head, let guide = try? Guide(saved: state, at: .now) else {
            // The traveller can still be on the way, and count on it.
            isPageWanted = head.map { $0.arrival > .now } ?? true
            file.remove()
            card.end()
            // The system can have started the app, as after an update: then nobody sees the page.
            Task { await alerts.tellStopped() }
            return
        }
        // On a copy: the first second of the session brings the same messages, and gives them.
        var next = guide
        _ = next.take(.tick, at: .now)
        guard !next.isOver else {
            if let visit = head.source.visit, visit.hasArrived {
                file.keepReturn(OpenJourney(journey: next.journey, request: next.request, route: head.source.route, visit: visit))
            }
            file.remove()
            alerts.end()
            card.end()
            return
        }
        run(
            guide, from: head.source, backend, head.source.track.flatMap { GuidanceTrack($0, goingOn: guide) },
            card: head.card, returning: head.source.visit.map { ReturnModel($0, backend: backend) })
        isPageWanted = true
    }

    private func run(
        _ guide: Guide, from source: GuidanceSession.Source, _ backend: BackendClient, _ track: GuidanceTrack?,
        card id: String?, returning: ReturnModel?
    ) {
        end()
        alerts.begin(with: guide)
        card.begin(with: id)
        session = GuidanceSession(guide, from: source, backend, file, alerts, card, track, returning: returning)
    }
}
