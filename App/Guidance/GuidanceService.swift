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
    /// At a launch: a guidance goes on, or cannot and its page says so. `RootView` opens the page and sets it back.
    var isPageWanted = false

    @ObservationIgnored private let file: GuidanceFile

    init(folder: URL) {
        file = GuidanceFile(folder: folder)
    }

    var running: GuidanceSession? { session.flatMap { $0.isRunning ? $0 : nil } }

    func start(_ journey: Journey, of open: OpenJourney, _ backend: BackendClient) {
        guard let guide = Guide(journey, from: open.request, at: .now) else { return }
        let track = GuidanceTrack(guide, to: open.route.destination?.title)
        run(guide, from: .init(route: open.route, journey: journey.id, track: track?.name), backend, track)
    }

    func end() {
        session?.end()
    }

    /// Goes on with what an earlier process left. From the start of the app, before anything asynchronous.
    func resume(_ backend: BackendClient) {
        guard let (head, state) = file.read() else { return }
        guard let head, var guide = try? Guide(saved: state, at: .now) else {
            // The traveller can still be on the way, and count on it.
            isPageWanted = head.map { $0.arrival > .now } ?? true
            file.remove()
            return
        }
        let savedAt = guide.now
        _ = guide.take(.tick, at: .now)
        guard !guide.isOver else {
            file.remove()
            return
        }
        run(guide, from: head.source, backend, head.source.track.flatMap { GuidanceTrack($0, goingOn: guide, from: savedAt) })
        isPageWanted = true
    }

    private func run(
        _ guide: Guide, from source: GuidanceSession.Source, _ backend: BackendClient, _ track: GuidanceTrack?
    ) {
        end()
        session = GuidanceSession(guide, from: source, backend, file, track)
    }
}
