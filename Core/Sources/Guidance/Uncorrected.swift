import Domain
import Foundation

/// The guidance as it would be without the last answer of the traveller, for "Annulla". It gets every event after that one
/// too: only the answer is taken back, not what the backend has told of the rides since then, nor where the traveller is.
public struct Uncorrected: Sendable {
    public private(set) var guide: Guide
    /// What the traveller was told since then, by the guide with the answer.
    private var heard: Set<Message>
    /// The last alert of this one since then.
    private var given: StandingAlert?

    /// `guide`: before the answer. `messages`: what came out of it.
    public init(_ guide: Guide, told messages: [Message]) { (self.guide, heard) = (guide, Set(messages)) }

    /// After each event. Returns what this guide says of it. `messages`: what the traveller was told.
    public mutating func take(_ event: Event, at time: Date, told messages: [Message]) -> [Message] {
        heard.formUnion(messages)
        let own = guide.take(event, at: time)
        if own.contains(where: { $0.level == .alert }) { given = guide.standing }
        return own
    }

    /// The guide to go on with, and what to say with it: an alert that is still true, and that nobody has heard because of the
    /// answer. `corrected`: the guide with the answer.
    public func takingBack(_ corrected: Guide) -> (guide: Guide, messages: [Message]) {
        var guide = guide
        // This one can still wait for a second answer about it. Heard is heard.
        if let change = guide.change, isTold(change, by: corrected) {
            guide.change?.isSure = true
            guide.tellChange()
            guide.outbox = []
        }
        guard let given, given.topic == guide.standing?.topic, !heard.contains(given.message), let alert = guide.alert else {
            return (guide, [])
        }
        return (guide, [alert])
    }

    private func isTold(_ change: ChangeProblem, by corrected: Guide) -> Bool {
        switch change.kind {
        case .lost, .canceled: corrected.said.contains(.givenUp(guide.rideKey(change.ride)))
        case .exitSkipped: corrected.skippedExit == guide.currentLeg.to
        case .tight: false
        }
    }
}
