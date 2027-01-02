import Domain
import SwiftUI

/// What a row says of a journey: six facts, and the reason to choose it when there is one.
nonisolated struct JourneySummary: Hashable {
    struct End: Hashable {
        /// Only when it is not today, and for the arrival when it is not the day of the departure.
        var day: String?
        var clock: String
    }

    enum Step: Hashable {
        case walk(minutes: Int)
        case shared(Mode, minutes: Int)
        case own(Mode, minutes: Int)
        case ride(Line)
        /// Between two vehicles, without a walk.
        case wait
    }

    /// A part of the bar.
    struct Segment: Hashable {
        var step: Step
        /// Minutes, for its width. That of a walk has the wait after it too.
        var length: Int
    }

    enum State: Hashable {
        case left
        /// It gets there after the latest arrival of the search.
        case late(String)
        /// It cannot be made any more, and why.
        case broken(String)
        case tightChange(String)
        /// A vehicle that the traveller may have missed.
        case unsure(String)
        /// `line`: of which ride, when there are several.
        case live(Delay, line: String?)
        case alerts(Int)
    }

    var departure: End
    /// `nil` when it cannot be made any more.
    var arrival: End?
    var duration: String?
    var bar: [Segment]
    /// "2 cambi", "9 min a piedi".
    var facts: [String]
    var label: String?
    var states: [State]
    /// What VoiceOver says before the states.
    private var sentences: [String]
    private var isFromTimetable: Bool

    var spoken: String {
        // What makes it useless comes first: who listens to a list goes on at once.
        let ordered = states.filter(\.isUseless).map(\.spoken) + sentences + states.filter { !$0.isUseless }.map(\.spoken)
        return (ordered + (isFromTimetable ? [String(localized: "Da orario")] : [])).filter { !$0.isEmpty }
            .joined(separator: ". ")
    }

    /// `time`: of the search, for a list that goes on after the latest arrival.
    init(_ journey: Journey, label: Journey.Label?, hasLeft: Bool, time: JourneyRequest.Time = .now, now: Date) {
        let day = journey.departure.day(from: now)
        departure = End(day: day, clock: journey.departure.clock)
        arrival = journey.arrival.map { arrival in
            let own = arrival.day(from: now)
            return End(day: own == day ? nil : own, clock: arrival.clock)
        }
        duration = journey.minutes.map { Texts.duration(.seconds($0 * 60)) }
        bar = journey.bar
        facts = journey.facts
        self.label = label?.text
        states = journey.states(hasLeft: hasLeft, now: now)
        if !hasLeft, time.isMissed(by: journey) {
            states.insert(.late(String(localized: "Arrivi dopo le \(ServiceTime(chosen: time.date).clock)")), at: 0)
        }

        // The times first, as in the row: who listens to a list goes on as soon as they do not fit.
        func moment(_ time: ServiceTime, _ day: String?) -> String {
            [day, time.spokenClock].compactMap(\.self).joined(separator: " ")
        }
        var times = [String(localized: "Parti \(moment(journey.departure, day))")]
        if let end = journey.arrival, let minutes = journey.minutes {
            times.append(String(localized: "arrivi \(moment(end, arrival?.day))"))
            times.append(Texts.spokenDuration(minutes: minutes))
        }
        if let label { times.append(label.text) }
        let vehicles = bar.compactMap(\.step.spoken).joined(separator: String(localized: ", poi "))
        let walk = journey.minutesOnFoot
        // Not what has just been said: a shared vehicle by its name, and the minutes of who only walks.
        let details = [
            vehicles.isEmpty ? nil : vehicles, journey.changeFact.flatMap { vehicles.contains($0) ? nil : $0 },
            journey.use == .onBoard ? journey.ownFact : nil,
            journey.distance.map { Texts.distance($0, isSpoken: true) }, journey.traffic,
            walk > 0 && !vehicles.isEmpty ? String(localized: "\(Texts.spokenDuration(minutes: walk)) a piedi") : nil,
        ]
        sentences = [times.joined(separator: ", "), details.compactMap(\.self).joined(separator: ", ")]
        isFromTimetable = journey.isFromTimetable
    }
}

nonisolated extension JourneySummary {
    /// The shape of a row while the journeys are on their way.
    static let placeholder = JourneySummary()

    private init() {
        (departure, arrival, duration) = (End(clock: "00:00"), End(clock: "00:00"), "00 min")
        let line = Line(id: LineID(feed: "", route: ""), shortName: "00", mode: .bus, routeType: 3)
        bar = [Segment(step: .walk(minutes: 5), length: 5), Segment(step: .ride(line), length: 30)]
        (facts, states, sentences, isFromTimetable) = (["Una riga di testo"], [], [], false)
    }
}

nonisolated extension JourneySummary.Step {
    /// `nil` for some steps between two platforms.
    fileprivate init?(_ leg: Leg) {
        let minutes = leg.minutes
        switch leg.kind {
        case .walk:
            guard minutes > 0 else { return nil }
            self = .walk(minutes: minutes)
        case .ride(let ride): self = .ride(ride.line)
        case .shared(let rental): self = .shared(rental.mode, minutes: minutes)
        case .own(let ride): self = .own(ride.mode, minutes: minutes)
        }
    }

    fileprivate var spoken: String? {
        switch self {
        case .walk, .wait: nil
        case .shared(let mode, let minutes): String(localized: "\(mode.sharedName) per \(Texts.spokenDuration(minutes: minutes))")
        case .own(let mode, let minutes): String(localized: "\(mode.ownName) per \(Texts.spokenDuration(minutes: minutes))")
        case .ride(let line): line.spokenName
        }
    }
}

nonisolated extension Leg {
    /// From one clock to the other, so that the parts of a journey are never longer than the whole.
    var minutes: Int { arrival.best.minutes(from: departure.best) }
}

nonisolated extension Journey {
    /// From the departure to the arrival, without a gap. By the best known times, as the clocks of the row.
    fileprivate var bar: [JourneySummary.Segment] {
        var bar: [JourneySummary.Segment] = []
        var end = departure
        for leg in legs {
            guard let step = JourneySummary.Step(leg) else { continue }
            // None when the vehicle is to leave before the traveller is there.
            let wait = max(0, leg.departure.best.minutes(from: end))
            if wait > 0 {
                if case .walk = bar.last?.step {
                    bar[bar.count - 1].length += wait
                } else {
                    bar.append(.init(step: .wait, length: wait))
                }
            }
            let length = max(0, leg.minutes)
            switch (bar.last?.step, step) {
            case (.walk(let before), .walk(let minutes)):
                // One walk after another: to a stop, and from there to the stop of another departure.
                bar[bar.count - 1] = .init(step: .walk(minutes: before + minutes), length: bar[bar.count - 1].length + length)
            case (.wait, .walk):
                bar[bar.count - 1] = .init(step: step, length: bar[bar.count - 1].length + length)
            default:
                bar.append(.init(step: step, length: length))
            }
            end = leg.arrival.best
        }
        return bar
    }

    /// No ride of it has real-time data: a row says so by having no wave.
    fileprivate var isFromTimetable: Bool { !rides.isEmpty && rides.allSatisfy { $0.state == .timetable } }

    var minutesOnFoot: Int { legs.filter { $0.mode == .walk }.map(\.minutes).reduce(0, +) }

    fileprivate var facts: [String] {
        let walk = minutesOnFoot
        let onFoot = String(localized: "\(Texts.duration(.seconds(walk * 60))) a piedi")
        var facts = [changeFact, ownFact, distance.map(Texts.distance), traffic, walk > 0 && !isOnFoot ? onFoot : nil]
            .compactMap(\.self)
        if let first = facts.first { facts[0] = first.asSentence }
        return facts
    }

    /// Metres of who goes all the way by themselves, on foot or on their own vehicle: no stop tells how far it is.
    fileprivate var distance: Double? {
        if isOnFoot { return Double(legs.map(\.distance).reduce(0, +)) }
        return use == .wholeWay ? legs.first(where: \.isOnOwnVehicle).map { Double($0.distance) } : nil
    }

    private var ownRide: OwnRide? { legs.lazy.compactMap { if case .own(let ride) = $0.kind { ride } else { nil } }.first }

    /// By name, because the symbol of the row is that of a shared one too. On board it can be there without a way on it: it
    /// is pushed to the station then.
    fileprivate var ownFact: String? {
        use == .onBoard
            ? String(localized: "con \(Mode.bicycle.ownName) a bordo")
            : ownRide.map { String(localized: "con \($0.mode.ownName)") }
    }

    /// What the time of a car does not count.
    fileprivate var traffic: String? { ownRide?.mode == .car ? String(localized: "tempo senza traffico") : nil }

    /// How many changes, or that no vehicle leaves at a fixed time. `nil` with the own vehicle alone.
    fileprivate var changeFact: String? {
        let vehicles = legs.filter { $0.mode != .walk && !$0.isOnOwnVehicle }
        let shared = vehicles.first { $0.ride == nil }?.mode
        if vehicles.isEmpty { return ownRide == nil ? String(localized: "Tutto a piedi") : nil }
        if !changes.isEmpty { return String(localized: "\(changes.count) cambi") }
        // With a shared vehicle and a bus there is no change, but it is not a direct journey either.
        return shared.map(\.sharedName) ?? String(localized: "Senza cambi")
    }

    private var isOnFoot: Bool { legs.allSatisfy { $0.mode == .walk } }

    fileprivate func states(hasLeft: Bool, now: Date) -> [JourneySummary.State] {
        var states: [JourneySummary.State] = []
        if hasLeft { states.append(.left) }
        if let text = obstacleText(\.name) { states.append(.broken(text)) }
        if let tight = changes.filter({ $0.verdict == .tight }).min(by: { $0.spare < $1.spare }) {
            // Eight minutes do not look tight to who does not know that five of them are on foot.
            let (minutes, walk) = minutes(of: tight)
            let text =
                walk == 0
                ? String(localized: "\(minutes) min")
                : walk != minutes
                    ? String(localized: "\(minutes) min, \(walk) a piedi") : String(localized: "\(minutes) min, tutti a piedi")
            states.append(.tightChange(String(localized: "Cambio stretto: \(text)")))
        }
        if let ride = doubtfulRide(at: now) {
            let isFirst = legs[..<ride].allSatisfy { $0.ride == nil }
            states.append(.unsure(isFirst ? String(localized: "Partenza incerta") : String(localized: "Cambio incerto")))
        }
        // The one that is late the most: the times of the row count them all.
        let delays = legs.compactMap { leg in
            leg.ride.flatMap { ride in
                ride.delay(of: leg.departure, seenAt: ride.departureKnownAt, now: now).map { ($0, ride.line.shortLabel) }
            }
        }
        if let (delay, line) = delays.max(by: { abs($0.0.minutes ?? 0) < abs($1.0.minutes ?? 0) }) {
            states.append(.live(delay, line: rides.count > 1 ? line : nil))
        }
        if !alerts.isEmpty { states.append(.alerts(alerts.count)) }
        return states
    }

    private var rides: [Ride] { legs.compactMap(\.ride) }

    /// Why it cannot be made any more. `name`: how to call the line, by its number alone where there is little room.
    func obstacleText(_ name: KeyPath<Line, String> = \.spokenName) -> String? {
        obstacle.flatMap { obstacle in
            legs[obstacle.ride].ride.map { obstacle.text(line: $0.line[keyPath: name], isFirst: rides.first?.id == $0.id) }
        }
    }

    /// As the clocks of the page say, and how many of them are on foot. None when the vehicle is to leave first.
    func minutes(of change: Change) -> (all: Int, walk: Int) {
        let before = legs[..<change.ride].lastIndex { $0.ride != nil } ?? 0
        return (
            max(0, legs[change.ride].departure.best.minutes(from: legs[before].arrival.best)),
            legs[before..<change.ride].filter { $0.mode == .walk }.map(\.minutes).reduce(0, +)
        )
    }

    /// The position in `legs` of the ride that the traveller may have missed, for as long as it helps to say so: after a
    /// quarter of an hour they know.
    func doubtfulRide(at now: Date) -> Int? {
        maybeMissedRide.flatMap { index in
            let leg = legs[index]
            return now < min(leg.arrival.best.instant, leg.departure.best.instant + 900) ? index : nil
        }
    }
}

nonisolated extension Ride {
    /// Its operator has not answered for a while: all that the page says of it is older than the rest.
    var isUnanswered: Bool { if case .unanswered = state { true } else { false } }

    /// `nil` for a time of the timetable, which a live run can have too. `seenAt`: when it was last predicted.
    func delay(of time: RunTime, seenAt: Date, now: Date) -> Delay? { Delay(time, state: state, knownAt: seenAt, now: now) }
}

nonisolated extension Ride.Alternative {
    /// Of its departure. `nil` for one of the timetable.
    func delay(at now: Date) -> Delay? { Delay(departure, state: state, knownAt: knownAt, now: now) }
}

nonisolated extension Delay {
    fileprivate init?(_ time: RunTime, state: Ride.State, knownAt: Date, now: Date) {
        switch state {
        case .live, .unanswered(wasLive: true):
            if knownAt == .distantPast { return nil }
            self.init(time, state: .live, seenAt: knownAt, now: now)
        case .timetable, .canceled, .unknown, .unanswered: return nil
        }
    }
}

nonisolated extension Journey.Obstacle {
    fileprivate func text(line: String, isFirst: Bool) -> String {
        switch reason {
        case .canceled: String(localized: "\(line): corsa cancellata")
        case .unknown: String(localized: "\(line): corsa non più negli orari")
        case .startSkipped, .endSkipped: String(localized: "\(line): salta la fermata")
        case .missed:
            isFirst ? String(localized: "\(line): troppo tardi per prenderlo") : String(localized: "Coincidenza persa: \(line)")
        }
    }
}

nonisolated extension JourneySummary.State {
    /// Nobody can make the journey any more, or it is not what they need.
    fileprivate var isUseless: Bool {
        switch self {
        case .left, .late, .broken: true
        case .tightChange, .unsure, .live, .alerts: false
        }
    }

    fileprivate var spoken: String {
        switch self {
        case .left: String(localized: "Troppo tardi")
        case .late(let text), .broken(let text), .tightChange(let text), .unsure(let text): text
        case .live(let delay, let line): [line, delay.spoken].compactMap(\.self).joined(separator: " ")
        case .alerts(let count): String(localized: "\(count) avvisi")
        }
    }
}

nonisolated extension Journey.Label {
    var text: String {
        switch self {
        case .fastest: String(localized: "più veloce")
        case .fewestChanges: String(localized: "meno cambi")
        case .leastWalking: String(localized: "meno a piedi")
        }
    }
}

struct JourneyRow: View {
    let journey: JourneySummary
    /// Its path is the one on the map.
    var isOnMap = false
    /// The updates have failed for so long that the bar loses its tints.
    var isOld = false
    /// In a pair the direction takes the place of the duration.
    var direction: LocalizedStringKey?

    @Environment(\.isMapInSight) private var isMapInSight
    @Environment(\.dynamicTypeSize) private var textSize

    private var isOver: Bool { journey.states.contains(.left) || journey.arrival == nil }
    /// Without one nothing in the bar has a ground, and the width of its parts would say nothing.
    private var hasRide: Bool { journey.bar.contains { if case .ride = $0.step { true } else { false } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Never wider than the row: a list cuts both sides of what is, and "11 h" reads as "1 h".
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    times().fixedSize()
                    Spacer(minLength: 12)
                    duration.fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) { times() }.fixedSize()
                    Spacer(minLength: 12)
                    duration.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    times(isNarrow: true)
                    duration
                }
            }
            JourneyBar(wraps: textSize.isAccessibilitySize || !hasRide) {
                ForEach(journey.bar.indices, id: \.self) { index in
                    let segment = journey.bar[index]
                    StepView(step: segment.step, isOld: isOld).layoutValue(key: SegmentLength.self, value: segment.length)
                }
            }
            Group {
                PairLayout(alignment: .top) {
                    FlowLayout(spacing: 10) {
                        if !journey.facts.isEmpty { Text(journey.facts.joined(separator: " · ")) }
                        if journey.label == nil { states }
                    }
                } trailing: {
                    HStack(spacing: 6) {
                        if let label = journey.label { ReasonLabel(text: label) }
                        if isMarked { Image(systemName: "map.fill") }
                    }
                    .layoutPriority(1)
                }
                // Beside the reason they would break inside.
                if journey.label != nil, !journey.states.isEmpty { FlowLayout(spacing: 10) { states } }
            }
            .font(.detail)
        }
        .foregroundStyle(isOver ? Color.quiet : .primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(journey.spoken)
        .accessibilityValue(isMarked ? Text("Sulla mappa") : Text(verbatim: ""))
    }

    private var isMarked: Bool { isOnMap && isMapInSight }

    private var states: some View { ForEach(journey.states, id: \.self) { StateView(state: $0) } }

    @ViewBuilder private func times(isNarrow: Bool = false) -> some View {
        clock(journey.departure, isNarrow: isNarrow)
        if let arrival = journey.arrival {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "arrow.right").font(.row, weight: .semibold)
                clock(arrival, isNarrow: isNarrow)
            }
        }
    }

    @ViewBuilder private var duration: some View {
        if let direction {
            Text(direction).font(.row, weight: .semibold)
        } else if let duration = journey.duration {
            Text(duration).font(.direction)
        }
    }

    /// `isNarrow`: the day goes over its clock when they do not fit side by side. Not inside a `fixedSize`: there the width that
    /// a `ViewThatFits` has asked for can come back a hair smaller, and it draws its high form in the place of its low one.
    @ViewBuilder private func clock(_ end: JourneySummary.End, isNarrow: Bool) -> some View {
        let parts = Group {
            if let day = end.day { Text(day).font(.detail) }
            Text(end.clock).font(.journeyClock).strikethrough(journey.arrival == nil)
        }
        let line = HStack(alignment: .firstTextBaseline, spacing: 4) { parts }
        if isNarrow {
            ViewThatFits(in: .horizontal) {
                line
                VStack(alignment: .leading, spacing: 0) { parts }
            }
        } else {
            line
        }
    }
}

/// Why to choose it. In the colour of the text: the accent colour on this ground is a button.
struct ReasonLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.detail, weight: .semibold)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .background(.accentGround, in: .rect(cornerRadius: 7))
    }
}

private nonisolated struct SegmentLength: LayoutValueKey {
    static let defaultValue = 0
}

/// The parts of a journey side by side, each as wide as it is long and never narrower than its content. When they do not fit,
/// or when it `wraps` anyway, one after the other on more lines, as wide as their content.
private struct JourneyBar: Layout {
    private static let spacing: CGFloat = 4

    let wraps: Bool
    private let lines = FlowLayout()

    init(wraps: Bool) { self.wraps = wraps }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width.isFinite, let widths = widths(of: subviews, in: width) else {
            return lines.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
        }
        let height = zip(subviews, widths).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max()
        return CGSize(width: width, height: height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let widths = widths(of: subviews, in: bounds.width) else {
            return lines.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        }
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: nil))
            x += width + Self.spacing
        }
    }

    /// `nil` when they do not fit side by side.
    private func widths(of subviews: Subviews, in width: CGFloat) -> [CGFloat]? {
        if wraps || subviews.isEmpty { return nil }
        let lengths = subviews.map { CGFloat($0[SegmentLength.self]) }
        var widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        var rest = width - Self.spacing * CGFloat(subviews.count - 1)
        // Half a point: a size that was rounded must not start a new line.
        guard widths.reduce(0, +) <= rest + 0.5 else { return nil }
        // Who needs more than its share keeps its content, and the others share what is left.
        var sharing = Array(subviews.indices)
        while !sharing.isEmpty {
            let share = rest / max(1, sharing.map { lengths[$0] }.reduce(0, +))
            let narrow = sharing.filter { widths[$0] > share * lengths[$0] }
            if narrow.isEmpty {
                for index in sharing { widths[index] = share * lengths[index] }
                break
            }
            rest -= narrow.map { widths[$0] }.reduce(0, +)
            sharing.removeAll(where: narrow.contains)
        }
        return widths
    }
}

private struct StepView: View {
    let step: JourneySummary.Step
    let isOld: Bool

    @Environment(\.redactionReasons) private var redaction

    var body: some View {
        switch step {
        case .ride(let line):
            let isPlaceholder = !redaction.isEmpty
            LineBadge(line: line)
                // Its colour is not a text: it would stay.
                .opacity(isPlaceholder ? 0 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    isPlaceholder ? AnyShapeStyle(.primary.opacity(0.08)) : AnyShapeStyle(line.tint.row.opacity(isOld ? 0 : 1))
                )
                .clipShape(.rect(cornerRadius: 8))
                // The grey tint of a line without a colour is nearly that of a neutral row.
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(isPlaceholder ? 0 : 0.15)) }
        case .walk(let minutes): own(symbol: "figure.walk", minutes: minutes)
        case .shared(let mode, let minutes), .own(let mode, let minutes): own(symbol: mode.vehicleSymbol, minutes: minutes)
        case .wait: Color.clear.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, idealHeight: 0, maxHeight: 0)
        }
    }

    private func own(symbol: String, minutes: Int) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
            Text(minutes, format: .number)
        }
        .font(.detail)
        .fixedSize()
        .frame(maxWidth: .infinity)
    }
}

private struct StateView: View {
    let state: JourneySummary.State

    var body: some View {
        switch state {
        case .left: Text("Troppo tardi").font(.detail, weight: .semibold)
        case .broken(let text): Text(text).inLabel(.canceled)
        case .late(let text), .tightChange(let text), .unsure(let text): Text(text).inLabel(.late)
        case .live(let delay, let line):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if let line { Text(line) }
                DelayText(delay: delay, hasSymbol: true)
            }
        case .alerts(let count):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("\(count) avvisi")
            }
        }
    }
}
