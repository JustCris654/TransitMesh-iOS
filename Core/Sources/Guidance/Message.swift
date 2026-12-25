import Domain
import Foundation

/// What the guidance says by itself, once each time that it happens. The app writes the sentences. How long an alert stays
/// true says `Guide.alert`.
public enum Message: Hashable, Codable, Sendable {
    /// Time to leave for the ride.
    case leaveNow(NamedRide)
    /// The walk could be too long for the ride, that leaves in so many minutes.
    case lateRisk(NamedRide, minutes: Int, metres: Int)
    /// The ride cannot be taken. `next`: when the same line leaves again, and takes its place. `nil`: another way is looked
    /// for.
    case givenUp(NamedRide, GivingUp, next: ServiceTime?)
    /// A ride that was given up can be taken after all: it is not canceled any more, calls at the stop again, or has other
    /// times.
    case restored(NamedRide)
    /// A new path to the same place. `isBehind`: it begins where the traveller comes from.
    case rerouted(isBehind: Bool)
    case turn(Turns)
    case atStop(LegEnd, NamedRide)
    /// The vehicle is about to be at the stop.
    case arriving(NamedRide)
    /// The ride has another departure than the one last told.
    case delay(NamedRide)
    /// The journey ends at another time than the one last told. `at`: only the ride under way does, at the stop to get off at.
    case newArrival(ServiceTime, at: LegEnd?)
    case boarded(NamedRide, Exit)
    /// There is little time for the next change.
    case changeRisk(ChangeTime)
    /// The train goes on as the next ride, to this stop.
    case stayOn(LegEnd)
    /// The alert to get off. `isSure`: the position says it, not the clock.
    case nextOff(Exit, isSure: Bool)
    /// Again at the last stop before, when `nextOff` came earlier.
    case lastStop(Exit, isSure: Bool)
    /// The stop is here. `turns`: the first ones of the walk from there.
    case offHere(LegEnd, turns: Turns?)
    /// The traveller has passed their stop. `next`: where to get off, `nil` when it is only the next one.
    case passed(next: String?)
    /// The vehicle under way does not call at the stop to get off at any more. `instead`: where to get off, `nil` when nobody
    /// knows it.
    case exitSkipped(LegEnd, instead: String?)
    case offRoute
    case arrived

    public enum GivingUp: String, Codable, Sendable {
        /// The walk is too long.
        case missed
        /// The vehicle was seen beyond the stop.
        case gone
        /// Its time is long past and nobody has seen it: it can still come.
        case overdue
        case canceled
        /// The vehicle runs, but without the stop to get on at, or without the one to get off at.
        case startSkipped, endSkipped
        /// The vehicle that the traveller is on arrives too late for it.
        case changeLost

        /// It can still be taken, if it is later than anybody knows.
        var isByTime: Bool { self == .missed || self == .gone || self == .overdue }
    }
}

/// A ride as people call it: by its line, its number and its departure.
public struct NamedRide: Hashable, Codable, Sendable {
    public var line: Line
    public var trainNumber: String?
    public var headsign: String?
    /// Where the traveller gets on, as far as is known now.
    public var departure: ServiceTime
    var run: RunID
    /// Its position in the legs of `Guide.journey`, where the rest is: whether it is live, how late, on which platform. Of a
    /// ride that was given up, the one that has taken its place.
    public var leg: Int

    /// No feed says where a train stops. An underground has no number, and no boards.
    public var hasPlatformOnBoards: Bool { line.mode == .rail && trainNumber != nil }
}

extension NamedRide {
    init?(_ leg: Leg, at index: Int) {
        guard let ride = leg.ride else { return nil }
        self.init(
            line: ride.line, trainNumber: ride.trainNumber, headsign: ride.headsign, departure: leg.departure.best,
            run: ride.run, leg: index)
    }
}

/// Where to get off the vehicle under way.
public struct Exit: Hashable, Codable, Sendable {
    public var stop: LegEnd
    /// With that one.
    public var stopsLeft: Int
}

/// What there is between getting off and the next departure.
public struct ChangeTime: Hashable, Codable, Sendable {
    public var minutes: Int
    /// Of those, on foot. `nil`: less than a minute.
    public var walking: Int?
}

extension Message {
    /// How a message reaches the traveller.
    public enum Level: Sendable {
        /// Heard with the phone in the pocket: they have to do something now, or the journey does not go on as planned.
        case alert
        /// Felt by who has the phone in the hand.
        case touch
        /// Only on the screen.
        case written
    }

    public var level: Level {
        switch self {
        case .leaveNow, .restored, .arriving, .nextOff, .lastStop, .passed, .exitSkipped, .offRoute: .alert
        // The next departure is on the screen already.
        case .givenUp(_, let reason, let next): next == nil || !reason.isByTime ? .alert : .written
        case .turn, .boarded, .offHere, .rerouted: .touch
        case .atStop, .delay, .newArrival, .lateRisk, .changeRisk, .stayOn, .arrived: .written
        }
    }

    /// The instruction on the screen does not say it.
    public var isNews: Bool {
        switch self {
        case .givenUp, .restored, .exitSkipped, .lateRisk, .rerouted, .delay, .newArrival, .changeRisk, .stayOn: true
        case .leaveNow, .turn, .atStop, .arriving, .boarded, .nextOff, .lastStop, .offHere, .passed, .offRoute, .arrived: false
        }
    }
}

/// What a message was about. The same is not said twice.
enum Said: Hashable, Codable, Sendable {
    /// Another departure that takes the place of a ride is another one.
    struct RideKey: Hashable, Codable, Sendable {
        var leg: Int
        var run: RunID?
    }

    /// Said again when its time has changed.
    struct TimeKey: Hashable, Codable, Sendable {
        var ride: RideKey
        var departure: Date?
    }

    /// Of a stop to get off at: said again for another one of the same ride. In another journey it is still the same.
    struct StopKey: Hashable, Codable, Sendable {
        var run: RunID?
        var stop: StopID?
    }

    case leaveNow(TimeKey), lateRisk(TimeKey), arriving(TimeKey)
    case givenUp(RideKey), restored(RideKey), boarded(RideKey), changeRisk(RideKey), stayOn(RideKey)
    case atStop(leg: Int, StopID?)
    case nextOff(StopKey, isSure: Bool), lastStop(StopKey, isSure: Bool), offHere(StopKey), passed(StopKey)
    /// `nextOff` came a stop earlier, and `lastStop` is still to come.
    case early(StopKey)

    /// The ride that it is time for.
    var timed: RideKey? {
        switch self {
        case .leaveNow(let time), .arriving(let time): time.ride
        case .lateRisk, .givenUp, .restored, .boarded, .changeRisk, .stayOn, .atStop, .nextOff, .lastStop, .offHere, .passed,
            .early:
            nil
        }
    }

    /// The stop to get off at that it is about.
    var exit: StopKey? {
        switch self {
        case .nextOff(let stop, _), .lastStop(let stop, _), .offHere(let stop), .passed(let stop), .early(let stop): stop
        case .leaveNow, .lateRisk, .arriving, .givenUp, .restored, .boarded, .changeRisk, .stayOn, .atStop: nil
        }
    }
}

/// The last alert that was given, while it is true.
struct StandingAlert: Codable, Equatable, Sendable {
    var message: Message
    /// `nil` for one that is not said once.
    var topic: Said?
}

extension Guide {
    /// The last message of level `alert` that is still true, for the lock screen. It can change without a message, and then
    /// nothing is heard: the next stop to get off at after `passed`, or an alert that was taken back by mistake.
    public var alert: Message? { standing.flatMap { current($0.message) } }

    /// A message of before with the times that the instruction has now: another one is told only when it is some minutes later.
    /// `nil`: a ride that was given up can be taken again. While another one is lost, no message says that.
    public func current(_ message: Message) -> Message? {
        func current(_ ride: NamedRide) -> NamedRide {
            var ride = ride
            ride.departure = journey.legs[ride.leg].departure.best
            return ride
        }
        return switch message {
        case .leaveNow(let ride): .leaveNow(current(ride))
        case .arriving(let ride): .arriving(current(ride))
        case .delay(let ride): .delay(current(ride))
        case .restored(let ride): .restored(current(ride))
        // Another one can take its place in the journey also long after that was told, without a word.
        case .givenUp(let ride, _, let next) where isTakenBack(ride, next: next): nil
        case .givenUp(let ride, let reason, _) where isReplaced(ride):
            .givenUp(ride, reason, next: current(ride).departure)
        case .givenUp(let ride, let reason, _): .givenUp(current(ride), reason, next: nil)
        case .newArrival(_, let stop): .newArrival(arrival(at: stop), at: stop)
        case .lateRisk, .rerouted, .turn, .atStop, .boarded, .changeRisk, .stayOn, .nextOff, .lastStop, .offHere, .passed,
            .exitSkipped, .offRoute, .arrived:
            message
        }
    }

    private func isReplaced(_ ride: NamedRide) -> Bool { journey.legs[ride.leg].ride?.run != ride.run }

    /// They wait for that ride again, or for the one before it. Or the `next` one has given the place back: they are about to
    /// get on this one after all.
    private func isTakenBack(_ ride: NamedRide, next: ServiceTime?) -> Bool {
        if !said.contains(.givenUp(Said.RideKey(leg: ride.leg, run: ride.run))) { return true }
        return isReplaced(ride) ? departure(of: ride.leg) < ride.departure.instant : next != nil
    }

    /// For what happens once each time.
    mutating func say(_ message: Message) {
        outbox.append(message)
        if message.level == .alert { standing = StandingAlert(message: message) }
    }

    /// For what stays true for a while.
    mutating func say(_ message: Message, once topic: Said) {
        let isNew = said.insert(topic).inserted
        if isNew { outbox.append(message) }
        if message.level == .alert, isNew || standing == nil { standing = StandingAlert(message: message, topic: topic) }
    }

    /// The same for what is said when it is time. `left`: seconds until then, by the departure of now. When that has moved, it
    /// was said too early, and is said again.
    mutating func say(_ message: Message, once topic: Said, after left: TimeInterval) {
        // Also of the times told before: a delay can be taken back.
        if holds(.notYet, left > 0, for: Settings.notYet) { said = said.filter { $0.timed != topic.timed } }
        if left <= 0 { say(message, once: topic) }
    }

    mutating func renewAlert() {
        guard let alert = standing else { return }
        if case .passed = alert.message, case .passed(let next) = loss {
            standing?.message = .passed(next: next?.name)
        } else if !isTrue(alert) {
            // Back at the stop: they had not left with the vehicle that seemed to be theirs.
            if phase == .wait || phase == .walk { takeBackExit() }
            standing = nil
        }
    }

    /// The alert to get off was wrong. It is given again when it is time.
    mutating func takeBackExit() {
        said.subtract([
            .nextOff(stopKey, isSure: true), .nextOff(stopKey, isSure: false), .lastStop(stopKey, isSure: true),
            .lastStop(stopKey, isSure: false), .offHere(stopKey), .passed(stopKey), .early(stopKey),
        ])
        endExitAlert()
    }

    mutating func endExitAlert() {
        switch standing?.message {
        case .nextOff, .lastStop: standing = nil
        default: break
        }
    }

    private func isTrue(_ alert: StandingAlert) -> Bool {
        switch alert.message {
        // Until they have left, as long as it is time.
        case .leaveNow:
            guard phase == .ready, let index = rideIndex, alert.topic == .leaveNow(timeKey(index)) else { return false }
            return seconds(until: leaveAt(for: index)) <= Settings.notYet
        case .arriving:
            return (phase == .wait || phase == .board) && alert.topic == .arriving(timeKey(leg))
                && untilArrival(of: leg) <= Settings.notYet
        // On a ride of one stop from before it is sure that they are on board, also of one that was given up.
        case .nextOff(let exit, _), .lastStop(let exit, _):
            return (phase == .board || isAboard) && (loss == nil || loss == .missed) && exit.stop.stop == currentLeg.to.stop
        case .passed: return loss?.isPassed == true
        case .exitSkipped: return isAboard && (skippedExit != nil || loss == .missed)
        case .offRoute: return loss == .offRoute
        case .givenUp(let ride, let reason, let next):
            if isAboard && leg >= ride.leg || isTakenBack(ride, next: next) { return false }
            // At the stop the ride can come after all.
            return next != nil || !reason.isByTime || loss == .missed
        // Until the vehicle comes, or it is given up again.
        case .restored(let ride):
            return (isAboard ? leg < ride.leg : leg <= ride.leg) && loss == nil && now < departure(of: ride.leg)
                && alert.topic == .restored(rideKey(ride.leg))
        case .lateRisk, .rerouted, .turn, .atStop, .delay, .newArrival, .boarded, .changeRisk, .stayOn, .offHere, .arrived:
            return false
        }
    }

    func rideKey(_ index: Int) -> Said.RideKey { Said.RideKey(leg: index, run: journey.legs[index].ride?.run) }

    func timeKey(_ index: Int) -> Said.TimeKey { Said.TimeKey(ride: rideKey(index), departure: toldDeparture) }

    /// Of the ride under way.
    var stopKey: Said.StopKey { Said.StopKey(run: currentLeg.ride?.run, stop: currentLeg.to.stop) }

    func named(_ index: Int) -> NamedRide {
        guard let name = NamedRide(journey.legs[index], at: index) else { preconditionFailure("only a ride has a name") }
        return name
    }
}

/// The length of a walk or of a change in minutes, as it is said: anything is at least one.
func minutes(_ seconds: TimeInterval) -> Int { seconds > 0 ? max(1, Int((seconds / 60).rounded())) : 0 }

/// The time until something happens, cut as on the page of a stop: with 100 seconds left there is one minute, not two.
func wholeMinutes(_ seconds: TimeInterval) -> Int { max(0, Int(seconds / 60)) }

/// Metres as they are said on the way: by tens.
func tens(_ metres: Double) -> Int { Int((metres / 10).rounded()) * 10 }
