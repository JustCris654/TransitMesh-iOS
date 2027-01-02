import Backend
import Domain
import Foundation
import Guidance
import Observation

/// One journey with its traveller. Feeds the guide with the positions, the clock and the answers of the backend, and has the
/// words that the page shows.
///
/// Its state is here and not in the page, because turning the phone makes all the views again.
@Observable
final class GuidanceSession {
    nonisolated struct Source: Codable {
        /// For the name of the destination.
        var route: Route
        /// As it was started, or chosen on the way: the guide can have another departure now.
        var journey: Journey.ID
        /// The name of its `GuidanceTrack`, to go on with it after a new launch.
        var track: String?
        var visit: Visit?
    }

    /// What the page reads. Set only when it differs: most seconds draw nothing.
    struct Shown: Equatable {
        struct Asked: Equatable {
            var text: String
            /// Empty: the guide has guessed, and only a yes is missing.
            var options: [Option]
        }

        struct Option: Hashable {
            var placement: Placement
            var text: String
        }

        /// What the guide cannot do now.
        struct Limit: Hashable {
            var text: String
            var symbol: String
            /// Without the permission, that is what the page says.
            var isAboutPosition: Bool
        }

        /// What has changed without the traveller.
        struct LastNews: Equatable {
            var words: MessageWords
            var spoken: MessageWords
            var at: Date
        }

        var words: GuidanceWords
        /// The same for VoiceOver.
        var spoken: GuidanceWords
        /// `nil` on foot, and when it is not sure.
        var lineAboard: Line?
        var answers: [Answer]
        var asked: Asked?
        /// What the instruction does not say: only its numbers are others. Until the next step of the journey.
        var lastNews: LastNews?
        var limits: [Limit]
        /// Other journeys to go on with.
        var ways: GuidanceWays?
        /// One is needed, and the guide has none to offer.
        var offersSearch: Bool
        var stops: GuidanceStops?
        var phase: Guide.Phase
        var isOver: Bool
    }

    /// For who has the page in sight: something to hear with VoiceOver, and to feel.
    struct Told: Equatable {
        var text: String
        /// `nil`: the answer to a tap, or a choice to make.
        var level: Message.Level?
        var at: Date
    }

    /// The last message that is news: see `Shown.lastNews`.
    fileprivate struct News {
        var message: Message
        var at: Date
        var phase: Guide.Phase
    }

    /// What "Annulla" goes back to. It goes on with all that comes after the correction.
    private struct Before {
        var guide: Uncorrected
        var source: Source
        var lastNews: News?
        var at = ContinuousClock.now

        mutating func take(_ event: Event, at time: Date, told: [Message]) {
            let own = guide.take(event, at: time, told: told)
            lastNews = guide.guide.news(own, after: lastNews)
        }
    }

    private(set) var source: Source
    let returning: ReturnModel?
    /// Keeps the other returns and the actual arrival together after guidance has stopped tracking the traveller.
    var returnJourney: OpenJourney? {
        guard let visit = returning?.visit, visit.hasArrived else { return nil }
        return OpenJourney(journey: guide.journey, request: guide.request, route: source.route, visit: visit)
    }
    private(set) var isRunning = true
    private(set) var shown: Shown
    private(set) var paths: [MapPath]
    let map = GuidanceMap()
    private(set) var told: Told?
    /// The last correction, for a minute: a tap can be a mistake.
    private(set) var canUndo = false
    /// How often the traveller has changed the guide: the instruction can be another one each time.
    private(set) var corrections = 0
    var showsAllStops = false

    @ObservationIgnored private var guide: Guide
    @ObservationIgnored private let backend: BackendClient
    @ObservationIgnored private let file: GuidanceFile
    @ObservationIgnored private let alerts: GuidanceAlerts
    @ObservationIgnored private let card: GuidanceCard
    @ObservationIgnored private let track: GuidanceTrack?
    @ObservationIgnored private var lastNews: News?
    @ObservationIgnored private var before: Before? {
        didSet { if canUndo != (before != nil) { canUndo = before != nil } }
    }
    @ObservationIgnored private var saved: (step: Step, at: ContinuousClock.Instant)?
    @ObservationIgnored private var arrivedAt: ContinuousClock.Instant?

    @ObservationIgnored private var positions: GuidancePositions?
    @ObservationIgnored private var clock: Task<Void, Never>?
    // The running questions, never two of a kind.
    @ObservationIgnored private var news: Task<Void, Never>?
    @ObservationIgnored private var lines: Task<Void, Never>?
    @ObservationIgnored private var search: (request: JourneyRequest, task: Task<Void, Never>)?
    @ObservationIgnored private var newsAsked: (about: Subject, at: ContinuousClock.Instant)?
    /// Of the last news of the rides, and of the search under way.
    @ObservationIgnored private var newsFailure: BackendError?
    @ObservationIgnored private var searchFailure: BackendError?
    /// Runs that the server does not have any more.
    @ObservationIgnored private var linesWithoutAnswer: Set<RunID> = []

    init(
        _ guide: Guide, from source: Source, _ backend: BackendClient, _ file: GuidanceFile, _ alerts: GuidanceAlerts,
        _ card: GuidanceCard, _ track: GuidanceTrack?, returning: ReturnModel?
    ) {
        (self.guide, self.source, self.backend, self.file) = (guide, source, backend, file)
        self.returning = returning
        returning?.isGuided = true
        returning?.follow(arrival: guide.visitArrival, hasArrived: guide.phase == .done)
        (self.alerts, self.card, self.track) = (alerts, card, track)
        shown = Shown(guide, lastNews: nil, news: nil, search: nil)
        paths = guide.journey.mapPaths
        map.show(guide)
        positions = GuidancePositions { [weak self] in self?.take(.position($0)) }
        clock = Task { [weak self] in
            await alerts.compare()
            while !Task.isCancelled {
                self?.passSecond()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func end() {
        guard isRunning else { return }
        isRunning = false
        before = nil
        positions?.stop()
        returning?.isGuided = false
        returning?.cancel()
        if let returnJourney { file.keepReturn(returnJourney) }
        for task in [clock, news, lines, search?.task] { task?.cancel() }
        track?.end()
        file.remove()
        alerts.end()
        card.end()
    }

    // MARK: The traveller corrects

    func tap(_ answer: Answer) { correct(.tap(answer.tap)) }
    func confirm() { take(.tap(.confirm)) }
    func place(_ placement: Placement) { correct(.place(placement)) }

    /// One of `shown.ways` takes the place of the journey under way.
    func choose(_ way: GuidanceWays.Way) {
        // It can have gone while the page asked.
        if guide.proposals?.contains(where: { $0.id == way.id }) == true { correct(.choose(way.journey)) }
    }

    private func correct(_ event: Event) {
        // Its page can still be open.
        guard isRunning else { return }
        corrections += 1
        let (guide, source, lastNews) = (guide, source, lastNews)
        before = nil
        if case .choose(let journey) = event {
            // The last news speak of the rides of the one before, and its page has "Avvia" again.
            (self.source.journey, self.lastNews) = (journey.id, nil)
            map.beginAnew()
        }
        let messages = take(event)
        before = Before(guide: Uncorrected(guide, told: messages), source: source, lastNews: lastNews)
        if case .choose = event { askAnew() }
        told = Told(text: shown.spoken.whole, at: .now)
    }

    /// The guide goes on as if there had been no answer.
    func undo() {
        guard let before else { return }
        corrections += 1
        if source.journey != before.source.journey { map.beginAnew() }
        let old = guide.journey
        let messages: [Message]
        (guide, messages) = before.guide.takingBack(guide)
        (source, lastNews) = (before.source, before.lastNews)
        self.before = nil
        track?.add(.undo, at: .now, guide, messages)
        show(messages, after: old)
        askAnew()
        if messages.isEmpty { told = Told(text: shown.spoken.whole, at: .now) }
    }

    // MARK: Events

    /// The only place where the guide changes, but for "Annulla".
    @discardableResult
    private func take(_ event: Event) -> [Message] {
        guard isRunning else { return [] }
        let (old, now) = (guide.journey, Date.now)
        let messages = guide.take(event, at: now)
        before?.take(event, at: now, told: messages)
        track?.add(.init(event), at: now, guide, messages)
        lastNews = guide.news(messages, after: lastNews)
        show(messages, after: old)
        return messages
    }

    /// `messages`: what the guide says now. `old`: its journey until now.
    private func show(_ messages: [Message], after old: Journey) {
        let hadArrived = returning?.visit.hasArrived == true
        returning?.follow(arrival: guide.visitArrival, hasArrived: guide.phase == .done)
        if let returning, hadArrived != returning.visit.hasArrived { file.keepReturn(returnJourney) }
        let isAlert = messages.contains { $0.level == .alert }
        card.update(guide)
        let isPageInSight = alerts.update(guide, isNew: isAlert)
        let shown = Shown(guide, lastNews: lastNews.map { ($0.message, $0.at) }, news: newsFailure, search: searchFailure)
        let isNewChoice = shown.ways?.areNeeded == true && self.shown.ways?.areNeeded != true
        if shown != self.shown { self.shown = shown }
        if guide.journey != old {
            let paths = guide.journey.mapPaths
            if paths != self.paths { self.paths = paths }
        }
        map.show(guide)
        // Not for later: who comes back to the page would hear what is over.
        if isPageInSight, let message = messages.last(where: { $0.level == (isAlert ? .alert : .touch) }) {
            let words = GuidanceTexts(guide: guide, now: guide.now, isSpoken: true).words(of: message)
            let text = [words?.whole, isAlert ? nil : shown.spoken.headline].compactMap(\.self).joined(separator: " ")
            told = Told(text: text, level: message.level, at: .now)
        } else if isPageInSight, isNewChoice, let ways = shown.ways {
            told = Told(text: ways.announcement, at: .now)
        }
        save()
    }

    private func passSecond() {
        take(.tick)
        if let before, before.at.duration(to: .now) > .seconds(60) { self.before = nil }
        arrivedAt = guide.phase == .done ? arrivedAt ?? .now : nil
        // For a minute after the arrival a wrong "Sono sceso" can be taken back, with the positions still on.
        if guide.isOver, arrivedAt.map({ $0.duration(to: .now) > .seconds(60) }) ?? true { return end() }
        if guide.isOver { alerts.cancelStopped() } else { alerts.postponeStopped() }
        ask()
    }

    // MARK: Saving

    private struct Step: Equatable {
        var phase: Guide.Phase
        var leg: Int
        var loss: Loss?
        /// Else it would be given again after a restart.
        var alert: Message?
        var journey: Journey.ID
        var card: String?
        var returning: Journey.ID?
    }

    /// At each step, and every ten seconds: the guide takes more than twenty without an event for a pause.
    private func save() {
        let step = Step(
            phase: guide.phase, leg: guide.leg, loss: guide.loss, alert: guide.alert, journey: guide.journey.id,
            card: card.id, returning: returning?.selected?.id)
        if let saved, saved.step == step, saved.at.duration(to: .now) < .seconds(10) { return }
        saved = (step, .now)
        var snapshot = source
        snapshot.visit = returning?.visit
        file.write(guide, from: snapshot, card: card.id)
    }

    // MARK: Questions to the backend

    private struct Subject: Equatable {
        var rides: [Ride.ID]
        var asksAlternatives: Bool
    }

    private func ask() {
        returning?.check(at: guide.now)
        let needs = guide.needs
        let about = Subject(
            rides: needs.rides.compactMap { guide.journey.legs[$0].ride?.id }, asksAlternatives: needs.asksAlternatives)
        let isDue = news == nil && newsAsked.map { $0.at.duration(to: .now) >= .seconds(needs.interval) } ?? true
        if !about.rides.isEmpty, isDue || about != newsAsked?.about {
            news?.cancel()
            newsAsked = (about, .now)
            news = Task { [guide] in await askNews(of: guide) }
            if lines == nil, needs.lines.contains(where: { !linesWithoutAnswer.contains($0) }) {
                lines = Task { await askLines(needs.lines) }
            }
        }
        if needs.search != search?.request {
            search?.task.cancel()
            searchFailure = nil
            search = needs.search.map { request in (request, Task { await find(request) }) }
        }
    }

    /// For another journey than before, now: what is still to come was asked for that one.
    private func askAnew() {
        news?.cancel()
        newsAsked = nil
        ask()
    }

    /// `guide`: as it was when the question came up. A tap can change the journey before the task starts.
    private func askNews(of guide: Guide) async {
        let needs = guide.needs
        do {
            let answer = try await backend.news(
                of: guide.journey, rides: needs.rides, readyAt: guide.readyAt, from: guide.request,
                alternatives: needs.asksAlternatives, at: .now)
            try Task.checkCancellation()
            newsFailure = nil
            take(.news(answer))
        } catch {
            // Another question has taken its place.
            if Task.isCancelled { return }
            newsFailure = error as? BackendError ?? .broken("\(error)")
            take(.news(nil))
        }
        news = nil
    }

    /// Those without an answer are asked for again with the next news.
    private func askLines(_ runs: [RunID]) async {
        for run in runs where !linesWithoutAnswer.contains(run) && !Task.isCancelled {
            do {
                take(.line(try await backend.trip(run)))
            } catch BackendError.notFound {
                linesWithoutAnswer.insert(run)
            } catch {}
        }
        lines = nil
    }

    /// Tries until the guide wants to know something else.
    private func find(_ request: JourneyRequest) async {
        while !Task.isCancelled {
            do {
                let plan = try await backend.journeys(request)
                try Task.checkCancellation()
                searchFailure = nil
                take(.found(plan.journeys, for: request))
                return
            } catch {
                if Task.isCancelled { return }
                let failure = error as? BackendError ?? .broken("\(error)")
                if Refresh.pause(after: failure) == nil {
                    take(.found([], for: request))
                    return
                }
                searchFailure = failure
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
}

extension Guide {
    /// The last message that is news, after an event that has made `messages`.
    fileprivate func news(_ messages: [Message], after last: GuidanceSession.News?) -> GuidanceSession.News? {
        let texts = GuidanceTexts(guide: self, now: now)
        let new = messages.filter { $0.isNews && $0.level != .touch && texts.words(of: $0) != nil }
        // A ride that runs again can have another time too.
        if let message = new.last(where: { $0.level == .alert }) ?? new.last {
            return .init(message: message, at: now, phase: phase)
        }
        guard let last, last.phase == phase, let current = current(last.message) else { return nil }
        if texts.words(of: current) == texts.words(of: last.message) { return last }
        // An arrival goes to the next minute and back with each position of the vehicle: that is not new.
        let at = if case .newArrival = current { last.at } else { now }
        return .init(message: current, at: at, phase: phase)
    }
}

extension GuidanceSession.Shown {
    /// With the failures of the last questions.
    fileprivate init(_ guide: Guide, lastNews: (message: Message, at: Date)?, news: BackendError?, search: BackendError?) {
        let texts = GuidanceTexts(guide: guide, now: guide.now)
        let spokenTexts = GuidanceTexts(guide: guide, now: guide.now, isSpoken: true)
        let words = texts.words
        self.words = words
        spoken = spokenTexts.words
        lineAboard = texts.lineAboard
        let screen = guide.screen
        // The guide looks by itself, or has looked. Else only once the traveller wants it.
        let isAsked = if case .lost(_, nil) = screen.instruction { false } else { true }
        answers = guide.isOver ? [] : screen.answers.filter { $0 != .search || !isAsked }
        ways = texts.ways
        offersSearch = guide.isWayNeeded && (guide.proposals?.isEmpty == true || search != nil)
        stops = texts.stops
        asked = guide.question.map { question in
            .init(
                text: texts.text(question),
                options: question.isClear ? [] : question.options.map { .init(placement: $0, text: texts.text($0)) })
        }
        self.lastNews = lastNews.flatMap { message, at in
            guard let news = texts.words(of: message), let spoken = spokenTexts.words(of: message) else { return nil }
            // What was canceled stands under the instruction as long as it matters.
            let isSaid = words.details.contains {
                $0.text.hasPrefix(news.title) || news.body?.hasPrefix($0.text) == true
            }
            return isSaid ? nil : LastNews(words: news, spoken: spoken, at: at)
        }
        limits = guide.notes.map { note in
            if case .oldTimes = note {
                return .init(
                    text: texts.text(note, news), symbol: (news ?? .unreachable).symbol, isAboutPosition: false)
            }
            return .init(text: texts.text(note, news), symbol: "location.slash", isAboutPosition: true)
        }
        if let search {
            limits.append(
                .init(
                    text: String(localized: "Non riesco a cercare un altro percorso: riprovo da solo."), symbol: search.symbol,
                    isAboutPosition: false))
        }
        phase = guide.phase
        isOver = guide.isOver
    }
}
