import Domain
import SwiftUI

nonisolated enum Refresh {
    /// After this age a prediction is no longer live.
    static let liveLimit: TimeInterval = 120

    /// Whether a prediction still counts when a new answer has none for the run, nor says that it has left: feeds lose the
    /// real-time data of a run for a while. After the limit the timetable comes back, but alone it never decides that a
    /// late run has left, nor that an early one is still to come.
    static func keeps(_ time: RunTime, seenAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(seenAt) < liveLimit || min(time.best, time.scheduled ?? time.best).instant < now
    }

    /// How long to wait before asking again. `nil`: the answer will not change.
    static func pause(after failure: BackendError?) -> Duration? {
        switch failure {
        case nil, .unreachable, .timetablesUnavailable, .broken: .seconds(30)
        // Neither costs the server anything.
        case .offline, .starting: .seconds(5)
        case .outsideCoverage, .dateOutOfRange, .notFound, .unsupported: nil
        }
    }
}

extension View {
    /// Runs `work` while the view is visible and the app is in front: at once, then again after the pause that it
    /// returns, until that is `nil`. A new `id` starts again.
    func whileVisible(id: some Hashable = 0, _ work: @escaping () async -> Duration?) -> some View {
        modifier(WhileVisible(id: id, work: work))
    }
}

private struct WhileVisible<ID: Hashable>: ViewModifier {
    struct Trigger: Hashable {
        var id: ID
        var isInFront: Bool
    }

    let id: ID
    let work: () async -> Duration?
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content.task(id: Trigger(id: id, isInFront: phase != .background)) {
            guard phase != .background else { return }
            while !Task.isCancelled, let pause = await work() {
                try? await Task.sleep(for: pause)
            }
        }
    }
}
