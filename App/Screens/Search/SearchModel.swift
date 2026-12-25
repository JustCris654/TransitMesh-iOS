import Backend
import Domain
import Foundation
import Observation
import os

/// One text for stops and addresses, which two servers look for.
@Observable
final class SearchModel {
    enum Source {
        case stops, addresses
    }

    struct Result: Hashable, Identifiable {
        var end: JourneyEnd
        /// Of a stop.
        var place: Place?

        var id: JourneyEnd { end }
    }

    /// What the section of one server shows. Its rows stay until the next answer of the same server.
    struct Section: Hashable, Identifiable {
        static let fewRows = 5

        var source: Source
        /// `nil`: no answer yet.
        var results: [Result]?
        var failure: BackendError?
        /// The server runs without their stops.
        var missingFeeds: [String] = []
        /// The answer for the last text is late.
        var isLate = false
        var limit = fewRows
        /// Kept free, so that the section below stays where it is.
        var emptyRows = 0

        var id: Source { source }
        /// Nothing found, and nothing to say about it.
        fileprivate var isEmpty: Bool { results?.isEmpty == true && failure == nil && missingFeeds.isEmpty }
        var visible: ArraySlice<Result> { (results ?? []).prefix(limit) }
        var hiddenCount: Int { (results ?? []).count - visible.count }
        var failureTitle: String? {
            switch failure {
            case nil: nil
            case .offline: BackendError.offline.title
            default:
                source == .stops
                    ? String(localized: "Le fermate non rispondono") : String(localized: "Gli indirizzi non rispondono")
            }
        }

        private var rowCount: Int {
            guard results != nil else { return Self.fewRows }
            return max(1, visible.count + (hiddenCount > 0 ? 1 : 0)) + (missingFeeds.isEmpty ? 0 : 1)
        }

        /// Takes as many rows as the section that it replaces.
        fileprivate mutating func fit(into old: Section) {
            let place = old.rowCount + old.emptyRows
            while limit > 0, rowCount > place { limit -= 1 }
            emptyRows = max(0, place - rowCount)
        }
    }

    /// What is asked. A new value asks after a short rest.
    struct Query: Hashable {
        var text: String
        var attempt: Int
    }

    private struct Answer {
        var source: Source
        var places: [Place] = []
        var addresses: [Address] = []
        var missingFeeds: [String] = []
        var failure: BackendError?
    }

    var text = "" {
        didSet { if !isLongEnough { (sections, answered) = ([], nil) } }
    }
    /// Empty until there is something to say about the text.
    private(set) var sections: [Section] = []
    let feedNames: FeedNames

    private let goal: SearchGoal
    private var attempt = 0
    /// The sections with the answer for the last text.
    @ObservationIgnored private var settled: Set<Source> = []
    /// Coming back to the page must not ask again.
    @ObservationIgnored private var answered: Query?
    /// All those of the last answer.
    @ObservationIgnored private var stops: [Place] = []
    private let backend: BackendClient
    private let addresses: AddressClient

    private static let signposter = OSSignposter(subsystem: "TransitMesh", category: "Search")

    init(goal: SearchGoal, services: AppServices) {
        self.goal = goal
        backend = services.backend
        addresses = services.addresses
        feedNames = services.feedNames
    }

    var query: Query { Query(text: text, attempt: attempt) }

    /// Without the empty one when the other has something to show, unless its place would then move the other.
    var visibleSections: [Section] {
        sections.contains { !$0.isEmpty } ? sections.filter { !$0.isEmpty || $0.emptyRows > 0 } : []
    }

    var isNothingFound: Bool { !sections.isEmpty && visibleSections.isEmpty }

    /// From the second letter.
    private var isLongEnough: Bool { text.lazy.filter { $0.isLetter || $0.isNumber }.prefix(2).count == 2 }

    func retry() {
        attempt += 1
    }

    func showMore(of source: Source) {
        guard let index = sections.firstIndex(where: { $0.source == source }) else { return }
        sections[index].limit = .max
        sections[index].emptyRows = 0
    }

    // MARK: Search

    /// To be called for each `query`, in a task that the next one cancels.
    func search(near: Coordinate?) async {
        let query = query
        guard isLongEnough, query != answered else { return }
        answered = nil
        let interval = Self.signposter.beginInterval("Query to results")
        try? await Task.sleep(for: .milliseconds(200))
        // Told by the text alone: an answer never changes the order.
        let order: [Source] = query.text.looksLikeAddress ? [.addresses, .stops] : [.stops, .addresses]
        settled = []
        await ask(order, order: order, text: query.text, near: near)
        Self.signposter.endInterval("Query to results", interval)
        var isSaid = false
        while !Task.isCancelled {
            if sections.contains(where: { !$0.missingFeeds.isEmpty }) { await feedNames.load() }
            // What failed is asked again by itself, as in every list.
            let failed = sections.filter { $0.failure != nil }
            if failed.isEmpty, !Task.isCancelled { answered = query }
            if !isSaid {
                // Not while the traveller types: the next letter cancels it. To find a key by touch takes about two seconds.
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { VoiceOver.say(spokenAnswer, afterOthers: true) }
                isSaid = true
            }
            guard let pause = failed.compactMap({ Refresh.pause(after: $0.failure) }).min() else { return }
            try? await Task.sleep(for: pause)
            if !Task.isCancelled { await ask(failed.map(\.source), order: order, text: query.text, near: near) }
        }
    }

    private var spokenAnswer: String {
        let count = sections.reduce(0) { $0 + ($1.results ?? []).count }
        // Offline both servers say the same.
        var parts = Set(sections.compactMap(\.failureTitle)).sorted()
        if count > 0 { parts.append(String(localized: "\(count) risultati")) }
        return parts.isEmpty ? String(localized: "Nessun risultato") : parts.joined(separator: ", ")
    }

    private func ask(_ sources: [Source], order: [Source], text: String, near: Coordinate?) async {
        settled.subtract(sources)
        var answers: [Source: Answer] = [:]
        await withTaskGroup(of: Answer?.self) { tasks in
            for source in sources { tasks.addTask { await self.find(source, text: text, near: near) } }
            // For so long the second section waits for the first one: together they move the list only once.
            tasks.addTask {
                try? await Task.sleep(for: .milliseconds(200))
                return nil
            }
            var isPatient = sources.contains(order[0])
            for await answer in tasks {
                // The text can change before the task is cancelled.
                guard !Task.isCancelled, text == self.text else { return }
                if let answer { answers[answer.source] = answer } else { isPatient = false }
                if !isPatient || answers[order[0]] != nil { show(answers, order: order, isLate: !isPatient) }
                if answers.count == sources.count { tasks.cancelAll() }
            }
        }
    }

    private func show(_ answers: [Source: Answer], order: [Source], isLate: Bool) {
        var new = order.map { source in sections.first { $0.source == source } ?? Section(source: source) }
        for (index, source) in order.enumerated() where !settled.contains(source) {
            guard let answer = answers[source] else {
                new[index].isLate = isLate && new[index].failure == nil
                // Its rows need a place before those below are read.
                if isLate, index == 0, new[index].isEmpty { new[index].results = nil }
                continue
            }
            var section = Section(source: source, failure: answer.failure, missingFeeds: answer.missingFeeds)
            switch source {
            case .stops:
                stops = answer.places
                section.results = stops.map { Result(end: .stop(SavedStop($0)), place: $0) }
            case .addresses:
                // The stops can have come with an earlier question, when only the addresses had failed.
                let stops = answers[.stops]?.places ?? (settled.contains(.stops) ? stops : [])
                section.results = answer.addresses.without(stops).map { Result(end: .address($0)) }
            }
            section.results?.removeAll { goal.hasOther($0.end) }
            // The rows below are already there for a finger to find.
            if index == 0, settled.contains(order[1]) { section.fit(into: new[0]) }
            new[index] = section
            settled.insert(source)
        }
        sections = new
    }

    private func find(_ source: Source, text: String, near: Coordinate?) async -> Answer? {
        do {
            switch source {
            case .stops:
                let (places, missingFeeds) = try await backend.places(named: text, near: near, limit: 20)
                return Answer(source: source, places: places, missingFeeds: missingFeeds)
            case .addresses:
                return Answer(
                    source: source, addresses: try await addresses.addresses(named: text, near: near, within: feedNames.area))
            }
        } catch is CancellationError {
            return nil
        } catch {
            return Answer(source: source, failure: error as? BackendError ?? .broken("\(error)"))
        }
    }
}
