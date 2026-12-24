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
    private var next: Task<Void, Never>?
    private var isWaiting = false

    init(lifetime: Duration, load: @escaping (Area) async throws -> Content) {
        self.lifetime = lifetime
        self.load = load
    }

    /// Whether what is in sight is known.
    var isHeld: Bool { visible.flatMap { held?.rect.contains($0) } == true }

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
        guard !isHeld, !(isFollowing && isWaiting) else { return }
        isWaiting = true
        ask(after: .milliseconds(250))
    }

    func retry() {
        if failure != nil { ask() }
    }

    func stop() {
        (visible, isWaiting) = (nil, false)
        next?.cancel()
        asked?.task.cancel()
        asked = nil
    }

    private func ask(after pause: Duration) {
        next?.cancel()
        next = Task {
            try? await Task.sleep(for: pause)
            if !Task.isCancelled { ask() }
        }
    }

    private func ask() {
        isWaiting = false
        guard let visible else { return }
        if let held, isHeld, failure == nil, case let age = held.receivedAt.duration(to: .now), age < lifetime {
            return ask(after: lifetime - age)
        }
        if let asked, asked.rect.contains(visible) { return }
        asked?.task.cancel()
        let rect = visible.grown(by: 0.5).intersection(.world)
        let task = Task {
            do {
                let new = try await load(Area(rect))
                try Task.checkCancellation()
                (content, held, failure) = (new, (rect, .now), nil)
                ask(after: lifetime)
            } catch let error as BackendError where !Task.isCancelled {
                failure = error
                if let pause = Refresh.pause(after: error) { ask(after: pause) }
            } catch {
                return  // nobody waits for it
            }
            asked = nil
            onChange?()
        }
        asked = (rect, task)
    }
}
