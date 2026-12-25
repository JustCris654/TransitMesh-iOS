import ActivityKit
import Foundation
import Guidance
import UIKit

/// The guidance on the lock screen and in the island: one Live Activity from "Avvia" to the end. It changes in silence. What
/// must be heard is told by `GuidanceAlerts`, with the card or without it.
final class GuidanceCard {
    private typealias Content = GuidanceAttributes.ContentState

    /// Of its `Activity`. It stays when the traveller has removed that: a journey gets one card, and no second one.
    private(set) var id: String?
    private var shown: (content: Content, at: ContinuousClock.Instant)?
    /// One change after the other: an old one never comes last, and none after the end.
    private var work: Task<Void, Never>?

    /// `id`: the card that an earlier process has left for this guidance. Every other one ends.
    func begin(with id: String?) {
        after { [self] in
            (self.id, shown) = (id, nil)
            await Self.end(allBut: id)
        }
    }

    func end() { begin(with: nil) }

    /// After each event. A change wakes the extension and draws the lock screen, so only when there is another word. After a
    /// minute in any case: a card that nobody has changed for longer says that the guidance has stopped.
    func update(_ guide: Guide) {
        let content = Content(guide)
        if let shown, shown.content == content, shown.at.duration(to: .now) < .seconds(60) { return }
        // iOS lets only an app in front begin one.
        guard id != nil || UIApplication.shared.applicationState == .active else { return }
        shown = (content, .now)
        after { [self] in
            if let id { return await Self.show(content, on: id) }
            // Not allowed in the settings of iOS: tried again with the next change.
            id = await Self.request(content)
        }
    }

    private func after(_ change: @escaping () async -> Void) {
        work = Task { [work] in
            await work?.value
            await change()
        }
    }

    /// iOS does not call a card old earlier than two minutes after its last change.
    private nonisolated static func dated(_ content: Content) -> ActivityContent<Content> {
        ActivityContent(state: content, staleDate: .now + 150)
    }

    // Off the main thread: each of them waits for another process.

    @concurrent
    private nonisolated static func request(_ content: Content) async -> String? {
        try? Activity.request(attributes: GuidanceAttributes(stopped: .stopped), content: dated(content)).id
    }

    @concurrent
    private nonisolated static func show(_ content: Content, on id: String) async {
        guard let activity = Activity<GuidanceAttributes>.activities.first(where: { $0.id == id }) else { return }
        if activity.activityState == .ended {
            // By iOS, after eight hours. It would stay for hours with its last numbers, and is never called old.
            await activity.end(nil, dismissalPolicy: .immediate)
        } else {
            await activity.update(dated(content))
        }
    }

    @concurrent
    private nonisolated static func end(allBut id: String?) async {
        for activity in Activity<GuidanceAttributes>.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

nonisolated extension GuidanceAttributes.ContentState {
    fileprivate init(_ guide: Guide) {
        self = GuidanceTexts(guide: guide, now: guide.now).card
        spoken = GuidanceTexts(guide: guide, now: guide.now, isSpoken: true).card.whole
    }

    /// As the notification that comes then.
    fileprivate static var stopped: Self {
        var content = Self(
            title: String(localized: "La guida si è fermata"), detail: String(localized: "Apri TransitMesh per continuare."),
            symbol: "exclamationmark.circle")
        content.spoken = content.whole
        return content
    }

    private var whole: String {
        let instruction = [title, figure].compactMap(\.self).joined(separator: " ")
        return [context, instruction, clock, detail].compactMap(\.self).map(\.asSentence.asWholeSentence).joined(separator: " ")
    }
}

// MARK: The words

nonisolated extension GuidanceTexts {
    /// The instruction of the page without what changes every few seconds, such as metres, and without what is only of use
    /// with the page open. Everybody near the phone can read it: it never names the destination.
    fileprivate var card: GuidanceAttributes.ContentState {
        var words = words
        var details = words.details.map(\.text)
        var (clock, count): (String?, GuidanceAttributes.Count?)
        switch guide.screen.instruction {
        case _ where guide.isOver: break
        case _ where guide.question?.isClear == false && !words.isAlert:
            words = GuidanceWords(title: String(localized: "Dove sei adesso?"), symbol: "questionmark.circle")
            details = [String(localized: "Apri per rispondere")]
        case .leave(let leaving):
            words.context = time(of: leaving.ride)
            details = [walk(of: leaving), self.words(leaving.spare)?.asSentence].compactMap(\.self)
            count = leaving.minutes.map(self.count)
        case .walk(var walking):
            // A corner without its distance would lead into the wrong street.
            (walking.way, walking.street, walking.isQuiet) = (.ahead(nil), nil, false)
            words = self.words(walking)
            (words.context, words.figure) = (nil, nil)
            details = words.details.map(\.text)
            if case .stop(_, let ride, let minutes, _) = walking.goal {
                let time = details.removeFirst()
                if minutes == nil { words.context = time } else { (words.figure, clock) = (time, self.clock(of: ride)) }
            }
            // The page has a line of its own for it.
            details = warning(guide.lostRest).map(\.text) + details
        case .goBack(_, let ride, _, _):
            (words.context, words.figure) = (time(of: ride), nil)
            details = warning(guide.lostRest).map(\.text) + [words.details[0].text]
        case .wait(let waiting):
            words.title = [words.line.map { isSpoken ? $0.spokenName : $0.name }, words.trainNumber, words.title]
                .compactMap(\.self).joined(separator: " ")
            count = waiting.minutes.map(self.count)
            // Without a figure its time is past, and nobody has seen it: the two sentences of the page say so.
            if words.figure == nil {
                details = Array(details.prefix(2))
            } else {
                clock = self.clock(of: waiting.ride)
                details = platform(of: waiting.ride).map(\.text) + [text(waiting.exit)] + warning(waiting.change).map(\.text)
            }
        case .askAboard(let ride):
            words.context = wasDue(ride)
            details = [String(localized: "Apri per rispondere")]
        case .ride(let riding):
            words.context = words.context.map(byClock)
            clock = isSpoken ? riding.arrival.spokenClock : riding.arrival.clock
            count = .init(number: "\(riding.exit.stopsLeft)", unit: String(localized: "ferm."))
            details.removeFirst()
        case .getOff(var gettingOff):
            gettingOff.next?.turns = nil
            words = self.words(gettingOff)
            words.context = words.context.map(byClock)
            details = words.details.map(\.text)
        case .lost(.early, _): details.append(String(localized: "Apri per rispondere"))
        case .lost, .locating, .arrived: break
        }
        return .init(
            context: words.context, title: words.title, figure: words.figure, clock: clock, detail: sentences(details),
            symbol: words.symbol, count: count)
    }

    private func count(minutes: Int) -> GuidanceAttributes.Count {
        minutes == 0 ? .init(number: String(localized: "ora")) : .init(number: "\(minutes)", unit: String(localized: "min"))
    }

    /// "Bus 4L alle 16:58, +3 min".
    private func time(of ride: NamedRide) -> String {
        hasPassed(ride) ? passes(ride).text : "\(passes(ride).text), \(source(of: ride))"
    }

    /// "16:58, da orario": there is no room for a sign of what is live and what is not.
    private func clock(of ride: NamedRide) -> String {
        "\(isSpoken ? ride.departure.spokenClock : ride.departure.clock), \(source(of: ride))"
    }

    private func source(of ride: NamedRide) -> String {
        delay(of: ride).map { isSpoken ? $0.spoken : $0.text } ?? String(localized: "da orario")
    }

    /// Without a signal nobody has counted the stops.
    private func byClock(_ context: String) -> String {
        guide.notes.contains(.byClock) ? String(localized: "\(context), secondo l'orario") : context
    }
}
