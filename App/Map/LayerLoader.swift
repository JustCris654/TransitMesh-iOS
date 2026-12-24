import Domain
import MapKit

/// Brings what a layer shows in the visible area and a margin around it, once the map rests, and again when it is old.
final class LayerLoader<Content: Sendable> {
    private let lifetime: Duration
    private let load: (Area) async throws -> Content

    private(set) var content: Content?
    /// Why there is no answer for what is in sight, or no new one.
    private(set) var failure: BackendError?
    var onChange: (() -> Void)?

    /// `nil`: nobody looks at the layer.
    private var visible: MKMapRect?
    private var held: (rect: MKMapRect, receivedAt: ContinuousClock.Instant)?
    private var asked: (rect: MKMapRect, task: Task<Void, Never>)?
    /// The map has just moved: nothing new is asked until this ends.
    private var rest: Task<Void, Never>?
    /// Until what is known is old, or can be asked again after a failure.
    private var renewal: Task<Void, Never>?

    init(lifetime: Duration, load: @escaping (Area) async throws -> Content) {
        self.lifetime = lifetime
        self.load = load
    }

    /// Whether something is known of what is in sight.
    var isHeld: Bool { visible.flatMap { held?.rect.contains($0) } == true }

    /// The same, and not from long ago: when it holds nothing, there is nothing.
    var isFresh: Bool { timeLeft != nil }

    private var timeLeft: Duration? {
        guard let held, isHeld, case let left = lifetime - held.receivedAt.duration(to: .now), left > .zero else { return nil }
        return left
    }

    /// To be called at each step of a move, and when the layer comes or goes. A map that follows the traveller never rests,
    /// and asks on its way.
    func mapShows(_ rect: MKMapRect?, isFollowing: Bool) {
        let isNew = visible == nil
        visible = rect
        guard rect != nil else {
            stop()
            return
        }
        if isNew { return ask() }
        guard !isHeld, !(isFollowing && rest != nil) else { return }
        rest?.cancel()
        rest = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            rest = nil
            ask()
        }
    }

    func retry() {
        if failure != nil { ask() }
    }

    func stop() {
        for task in [rest, renewal, asked?.task] { task?.cancel() }
        (visible, rest, asked) = (nil, nil, nil)
    }

    private func ask(after pause: Duration) {
        renewal?.cancel()
        renewal = Task {
            try? await Task.sleep(for: pause)
            if !Task.isCancelled { ask() }
        }
    }

    private func ask() {
        guard let visible, rest == nil else { return }
        if failure == nil, let timeLeft { return ask(after: timeLeft) }
        if let asked, asked.rect.contains(visible) { return }
        asked?.task.cancel()
        let rect = visible.grown(by: 0.5).intersection(.world)
        let task = Task {
            do {
                let new = try await load(Area(rect))
                try Task.checkCancellation()
                (content, held, failure, asked) = (new, (rect, .now), nil, nil)
                // The map can have moved out of it since the question.
                ask()
            } catch let error as BackendError where !Task.isCancelled {
                (failure, asked) = (error, nil)
                if let pause = Refresh.pause(after: error) { ask(after: pause) }
            } catch {
                return  // nobody waits for it
            }
            onChange?()
        }
        asked = (rect, task)
    }
}
