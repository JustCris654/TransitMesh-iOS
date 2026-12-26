import Domain
import Foundation

@testable import Guidance

/// A traveller for the tests, who makes the journey of a real plan second by second. The same as in the web app, with the
/// same errors of the positions, so that the results of both can be compared.
struct Traveller {
    /// A way along a line, or a stay where it starts.
    private struct Move {
        var path: Path
        var from, to: Double
        var start, end: Date
    }

    let plan: Plan
    private(set) var now: Date
    private var moves: [Move] = []

    private static let speed = 1.3
    /// The timetable rounds the short hops of a town to zero minutes or one: no vehicle is faster than this there.
    private static let (townSpeed, townHop) = (9.0, 1000.0)

    init(_ plan: Plan, from start: Date) {
        (self.plan, now) = (plan, start)
    }

    /// On foot along the walk of a leg, or a part of it.
    func walk(_ leg: Int, speed: Double = speed, until: Double = .infinity) -> Traveller {
        let path = Path(plan.journey.legs[leg].path)
        let to = min(until, path.length)
        return moving(path, from: 0, to: to, seconds: to / speed)
    }

    /// On foot along the line of a ride, from its stop. Back along it with metres below zero.
    func walk(along leg: Int, _ metres: Double, speed: Double = speed) -> Traveller {
        let track = plan.track(leg)
        return moving(track.path, from: track.boardAlong, to: track.boardAlong + metres, seconds: abs(metres) / speed)
    }

    func walk(to point: Coordinate, speed: Double = speed) -> Traveller {
        let path = Path([position(at: now), point])
        return moving(path, from: 0, to: path.length, seconds: path.length / speed)
    }

    func stay(_ seconds: Double) -> Traveller {
        let place = position(at: now)
        return moving(Path([place, place]), from: 0, to: 0, seconds: seconds)
    }

    /// Waits for the vehicle of a leg and rides it, to the stop of the plan or to others after it. In a jam it moves at 1 m/s
    /// for the last metres before a stop.
    func ride(_ leg: Int, late: Double = 0, stopsMore: Int = 0, jam: (hop: Int, metres: Double)? = nil) -> Traveller {
        let track = plan.track(leg)
        // Boats stand longer at a pier, and are faster between two.
        let dwell = plan.journey.legs[leg].mode == .ferry ? 60.0 : 12
        let departure = track.stops[track.board].departure.instant + late
        var traveller = departure > now ? stay(departure.timeIntervalSince(now)) : self
        for index in track.board..<track.alight + stopsMore {
            let (from, to) = (track.stops[index], track.stops[index + 1])
            let hop = to.along - from.along
            let planned = to.arrival.instant.timeIntervalSince(from.departure.instant)
            let time = max(planned, hop < Self.townHop ? hop / Self.townSpeed + dwell : 0)
            let slow = jam.map { index == track.board + $0.hop ? $0.metres : 0 } ?? 0
            traveller =
                traveller
                .moving(track.path, from: from.along, to: to.along - slow, seconds: (time - dwell) * (hop - slow) / hop)
                .moving(track.path, from: to.along - slow, to: to.along, seconds: slow)
                .stay(dwell)
        }
        return traveller
    }

    /// Drops what was to come after a time: off the vehicle before the right stop.
    func leaving(at time: Date) -> Traveller {
        var traveller = self
        traveller.moves.removeAll { $0.start >= time }
        traveller.now = time
        return traveller
    }

    func position(at time: Date) -> Coordinate {
        guard let move = moves.last(where: { $0.start <= time }) ?? moves.first else {
            return plan.journey.legs[0].from.coordinate
        }
        let length = move.end.timeIntervalSince(move.start)
        let share = length == 0 ? 1 : min(1, max(0, time.timeIntervalSince(move.start) / length))
        return move.path.point(at: move.from + (move.to - move.from) * share)!
    }

    private func moving(_ path: Path, from: Double, to: Double, seconds: Double) -> Traveller {
        var traveller = self
        traveller.now = now + seconds
        traveller.moves.append(Move(path: path, from: from, to: to, start: now, end: traveller.now))
        return traveller
    }
}

/// What the guide did on a journey.
struct Played {
    var guide: Guide
    var phases: [(at: Date, phase: Guide.Phase, leg: Int)] = []
    var messages: [(at: Date, message: Message)] = []
    var searches: [JourneyRequest] = []

    /// Without the turns of the walks, that have their own tests.
    var ids: [String] { messages.map(\.message.id).filter { $0 != "turn" } }

    /// Those that are heard.
    var alerts: [String] { messages.filter { $0.message.level == .alert }.map(\.message.id) }

    func first(_ id: String) -> (at: Date, text: String)? {
        messages.first { $0.message.id == id }.map { ($0.at, $0.message.sentence) }
    }
}

struct Play {
    var plan: Plan
    var traveller: Traveller
    var start: Date
    /// Typical error of a position, that lasts some seconds as in a town. The phone says one to two times as much.
    var noise = 5.0
    /// Seconds from a position to the next.
    var every = 1
    /// `nil`: no signal at that second.
    var distort: (Position, Date) -> Position? = { position, _ in position }
    /// What the backend knows of the trips then. `nil` when it does not answer.
    var answer: ((Date) -> (trips: [Trip], vehicles: [Vehicle])?)?
    /// The answer to a new search.
    var find: (JourneyRequest) -> [Journey] = { _ in [] }
    /// Until then the clock of the phone is ahead by so many seconds.
    var clockAhead: (until: Date, by: TimeInterval)?
    /// Without any event: the app does not run.
    var pauses: [Range<Date>] = []
    var taps: [(at: Date, event: Event)] = []
    /// "Annulla", for the last tap before it.
    var undo: Date?
    /// Seconds from one time to the next at which the system stops the app, and it starts again with what was saved.
    var restarts: Int?
    /// Seconds to spare below which the backend calls a change tight. For a ride that seldom leaves up to 300.
    var tightBelow = 60.0

    init(_ plan: Plan, from start: Date, _ way: (Traveller) -> Traveller) {
        (self.plan, self.start) = (plan, start)
        traveller = way(Traveller(plan, from: start))
    }

    /// Runs the guide as the app does: positions, the clock every second, and the answers that it asks for.
    func run(until end: Date? = nil, _ inspect: (Guide) -> Void = { _ in }) -> Played {
        var played = Played(guide: Guide(plan.journey, from: plan.request, at: start)!)
        played.phases.append((start, played.guide.phase, played.guide.leg))
        var now = start
        func clock(_ time: Date) -> Date { time + (clockAhead.map { now < $0.until ? $0.by : 0 } ?? 0) }
        var uncorrected: Uncorrected?
        func note(_ messages: [Message]) {
            let last = played.phases[played.phases.count - 1]
            if (played.guide.phase, played.guide.leg) != (last.phase, last.leg) {
                played.phases.append((now, played.guide.phase, played.guide.leg))
            }
            played.messages += messages.map { (now, $0) }
        }
        func take(_ event: Event) {
            let messages = played.guide.take(event, at: clock(now))
            _ = uncorrected?.take(event, at: clock(now), told: messages)
            note(messages)
        }
        var random = Random()
        var error = (0.0, 0.0)
        var refresh = start
        var asksAlternatives = false
        var waiting = taps[...]
        while now + 1 <= end ?? traveller.now {
            now += 1
            while let next = waiting.first, next.at <= now {
                waiting.removeFirst()
                let guide = played.guide
                take(next.event)
                uncorrected = Uncorrected(guide, told: played.messages.filter { $0.at == now }.map(\.message))
            }
            if undo == now, let before = uncorrected {
                let messages: [Message]
                (played.guide, messages) = before.takingBack(played.guide)
                uncorrected = nil
                note(messages)
            }
            error.0 = error.0 * 0.9 + (random.next() + random.next() - 1) * noise
            error.1 = error.1 * 0.9 + (random.next() + random.next() - 1) * noise
            if pauses.contains(where: { $0.contains(now) }) { continue }
            let place = traveller.position(at: now)
            let position = distort(
                Position(
                    coordinate: Coordinate(
                        latitude: place.latitude + error.0 / 111_195, longitude: place.longitude + error.1 / 78_000),
                    accuracy: noise * (1 + random.next()), measuredAt: clock(now - 0.2)), now)
            if let position, Int(now.timeIntervalSince(start).rounded()) % every == 0 { take(.position(position)) }
            take(.tick)
            if let restarts, Int(now.timeIntervalSince(start)) % restarts == 0 {
                played.guide = try! Guide(saved: played.guide.saved(), at: now)!
            }
            inspect(played.guide)
            let needs = played.guide.needs
            if let search = needs.search {
                played.searches.append(search)
                take(.found(find(search), for: search))
            }
            // The other departures are wanted at once.
            guard now >= refresh || needs.asksAlternatives != asksAlternatives, !needs.rides.isEmpty else { continue }
            asksAlternatives = needs.asksAlternatives
            if let known = answer.map({ $0(now) }) ?? (plan.trips, []) {
                for run in needs.lines { if let trip = known.trips.first(where: { $0.run == run }) { take(.line(trip)) } }
                take(.news(news(for: needs, of: played.guide, known, at: now)))
            } else {
                take(.news(nil))
            }
            refresh = now + needs.interval
        }
        return played
    }

    /// `RefreshItinerary` of a backend that knows these trips, with the verdicts of its contract.
    func news(
        for needs: Needs, of guide: Guide, _ known: (trips: [Trip], vehicles: [Vehicle]), at now: Date
    ) -> JourneyNews {
        let others = plan.journey.legs.flatMap { $0.ride?.alternatives ?? [] }
            .filter { other in known.trips.first { $0.run == other.run }?.state != .canceled }
        let journey = guide.journey
        // Others are looked for until two hours after the journey.
        let latest = (needs.rides.last.map { journey.legs[$0].arrival.best.instant } ?? now) + 7200
        var ready = guide.readyAt
        var rides: [Ride.ID: JourneyNews.Answer] = [:]
        for index in needs.rides {
            guard let ride = journey.legs[index].ride else { continue }
            guard let trip = known.trips.first(where: { $0.run == ride.run }) else {
                rides[ride.id] = .unanswered
                ready = nil
                continue
            }
            // No alternatives for the ride the traveller is on, or for a ride after one that is unknown or cannot be taken.
            let findsOthers = needs.asksAlternatives && ready != nil
            let stops = trip.calls[ride.board...ride.alight].map {
                RideNews.Stop(arrival: $0.arrival.best, departure: $0.departure.best, state: $0.state, newPlatform: nil)
            }
            let planned = plan.trips.first { $0.run == ride.run }?.calls
            let canBeTaken = trip.state != .canceled && stops[0].state != .canceled && stops.last!.state != .canceled
            let spare = canBeTaken ? ready.map { stops[0].departure.instant.timeIntervalSince($0) } : nil
            let walk = journey.legs[(index + 1)...].prefix { $0.ride == nil }.map(\.duration).reduce(0, +)
            ready = canBeTaken ? stops.last!.arrival.instant + walk : nil
            rides[ride.id] = .ride(
                RideNews(
                    state: Ride.State(trip.state), scheduledDeparture: planned?[ride.board].departure.best,
                    scheduledArrival: planned?[ride.alight].arrival.best, stops: stops,
                    vehicle: known.vehicles.first { $0.run == ride.run }, alerts: [],
                    change: spare.map { .init(spare: $0, isTight: 0..<tightBelow ~= $0) },
                    alternatives: findsOthers
                        ? others.filter {
                            $0.from.kind == journey.legs[index].from.kind && $0.run != ride.run
                                && $0.departure.best.instant <= latest
                        } : []))
        }
        return JourneyNews(
            rides: rides, askedAt: now, hasAlternatives: needs.asksAlternatives,
            rideUnderWay: guide.readyAt == nil ? needs.rides.first.flatMap { journey.legs[$0].ride?.id } : nil)
    }
}

/// The same numbers at every run, and as in the web app.
private struct Random {
    private var seed = 7

    mutating func next() -> Double {
        seed = seed * 48_271 % 2_147_483_647
        return Double(seed) / 2_147_483_647
    }
}

extension Trip {
    /// With predictions, as many seconds late.
    func predicted(late seconds: TimeInterval) -> Trip {
        var trip = self
        trip.state = .live
        for index in calls.indices {
            trip.calls[index].arrival.best.instant += seconds
            trip.calls[index].departure.best.instant += seconds
            trip.calls[index].state = .live
        }
        return trip
    }
}

extension Leg {
    mutating func change(_ change: (inout Ride) -> Void) {
        guard case .ride(var ride) = kind else { return }
        change(&ride)
        kind = .ride(ride)
    }
}
