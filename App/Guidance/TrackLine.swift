import Domain
import Foundation
import Guidance

/// A line of a track: one event as the guide got it, with what came out of it. All of a guidance can be played again from
/// them, also with a guide that was changed since.
nonisolated struct TrackLine: Codable {
    /// Before all the others: what the list of the tracks shows, without reading them.
    struct Head: Codable {
        var startedAt: ServiceTime
        var destination: String?
        /// The version of the app.
        var app: String
    }

    enum Input: Codable {
        /// The guidance begins with these. For the guide no event.
        case start(Journey, JourneyRequest)
        /// The app has started again, with the guide as it was at that time. For the guide no event.
        case resume(from: Date)
        case position(Position)
        case news(JourneyNews?)
        case trip(Trip)
        case found([Journey], for: JourneyRequest)
        case choose(Journey)
        case tap(Tap)
        case place(Placement)
        /// The guide is again the one before the last correction, that has got every event since then: see `Uncorrected`.
        case undo
    }

    struct Said: Codable {
        var level: String
        var message: Message
    }

    struct Step: Codable, Equatable {
        var phase: Guide.Phase
        var leg: Int
        var loss: Loss?
    }

    struct Battery: Codable {
        /// From 0 to 1, below 0 when the phone does not tell.
        var level: Float
        var isLowPowerMode: Bool
    }

    /// The time that the guide got with the event.
    var at: Date
    /// `nil`: a tick. There is one every second, and none can be left out: what lasts for some seconds counts.
    var input: Input?
    var said: [Said]?
    /// Where the guide is now, when it was somewhere else before.
    var step: Step?
    /// Every five minutes.
    var battery: Battery?
}

nonisolated extension TrackLine.Input {
    /// `nil` for a tick.
    init?(_ event: Event) {
        switch event {
        case .tick: return nil
        case .position(let position): self = .position(position)
        case .news(let news): self = .news(news)
        case .line(let trip): self = .trip(trip)
        case .found(let journeys, let request): self = .found(journeys, for: request)
        case .choose(let journey): self = .choose(journey)
        case .tap(let tap): self = .tap(tap)
        case .place(let placement): self = .place(placement)
        }
    }
}
