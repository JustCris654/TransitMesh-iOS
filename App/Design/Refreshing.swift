import Domain
import SwiftUI

nonisolated enum Refresh {
    /// After this age the predictions of a list are no longer worth more than its timetable.
    static let liveLimit: TimeInterval = 120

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

nonisolated extension RunState {
    /// What to say of a time that is `isOld`: a prediction becomes the time of the timetable, a cancellation stays.
    func shown(_ time: RunTime, isOld: Bool) -> (RunTime, RunState) {
        guard isOld, isLive else { return (time, self) }
        return (RunTime(best: time.scheduled ?? time.best, scheduled: time.scheduled), .timetable)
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
