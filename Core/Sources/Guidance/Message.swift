import Domain
import Foundation

/// What the guidance says by itself, once each time that it happens. The app writes the sentences.
///
/// A new phase does not make it untrue: on a ride of one stop the alert to get off comes before it is sure that the traveller
/// is on board.
public enum Message: Hashable, Codable, Sendable {
    /// Time to leave for the ride.
    case leaveNow(NamedRide)
    /// The walk could be too long for the ride, that leaves in so many minutes.
    case lateRisk(NamedRide, minutes: Int, metres: Int)
    /// The ride cannot be taken. `next`: when the same line leaves again, and takes its place. `nil`: another way is looked
    /// for.
    case givenUp(NamedRide, GivingUp, next: ServiceTime?)
    /// A new path to the same place. `isBehind`: it begins where the traveller comes from.
    case rerouted(isBehind: Bool)
    case turn(Turns)
    case atStop(LegEnd, NamedRide)
    /// The vehicle is about to be at the stop.
    case arriving(NamedRide)
    /// The ride has another departure than the one last told.
    case delay(NamedRide)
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
    case offRoute
    case arrived

    public enum GivingUp: String, Codable, Sendable {
        /// The walk is too long.
        case missed
        /// The vehicle has left, or did not come.
        case gone
        case canceled
        /// The vehicle that the traveller is on arrives too late for it.
        case changeLost
    }
}

/// A ride as people call it: by its line, its number and its departure.
public struct NamedRide: Hashable, Codable, Sendable {
    public var line: Line
    public var trainNumber: String?
    public var headsign: String?
    /// Where the traveller gets on, as far as is known now.
    public var departure: ServiceTime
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
            line: ride.line, trainNumber: ride.trainNumber, headsign: ride.headsign, departure: leg.departure.best, leg: index)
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
    /// What is heard and felt.
    public struct Signal: Hashable, Sendable {
        public var hasSound = false
        /// The one that wakes who reads or sleeps.
        public var hasLongVibration = false
        /// The traveller has to do something now.
        public var isUrgent = false
        /// The instruction on the screen does not say it.
        public var isNews = false
        /// So often that where it is heard, it is one tone over the music, and not instead of it.
        public var isFrequent = false
    }

    public var signal: Signal {
        switch self {
        case .leaveNow, .arriving, .lastStop, .passed, .offRoute: Signal(hasSound: true, isUrgent: true)
        case .nextOff: Signal(hasSound: true, hasLongVibration: true, isUrgent: true)
        case .givenUp(_, .canceled, _), .givenUp(_, .changeLost, _): Signal(hasSound: true, isUrgent: true, isNews: true)
        case .givenUp(_, .missed, _): Signal(isUrgent: true, isNews: true)
        case .givenUp(_, .gone, _), .lateRisk, .rerouted, .delay, .changeRisk, .stayOn: Signal(isNews: true)
        case .turn: Signal(isUrgent: true, isFrequent: true)
        case .offHere: Signal(isUrgent: true)
        case .atStop, .boarded, .arrived: Signal()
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

    /// Said again for another stop to get off at of the same ride.
    struct StopKey: Hashable, Codable, Sendable {
        var ride: RideKey
        var stop: StopID?
    }

    case leaveNow(TimeKey), lateRisk(TimeKey), arriving(TimeKey)
    case givenUp(RideKey), boarded(RideKey), changeRisk(RideKey), stayOn(RideKey)
    case atStop(leg: Int, StopID?)
    case nextOff(StopKey, isSure: Bool), lastStop(StopKey, isSure: Bool), offHere(StopKey)
}

extension Guide {
    /// For what happens once each time.
    mutating func say(_ message: Message) { outbox.append(message) }

    /// For what stays true for a while.
    mutating func say(_ message: Message, once topic: Said) {
        if said.insert(topic).inserted { outbox.append(message) }
    }

    func rideKey(_ index: Int) -> Said.RideKey { Said.RideKey(leg: index, run: journey.legs[index].ride?.run) }

    func timeKey(_ index: Int) -> Said.TimeKey { Said.TimeKey(ride: rideKey(index), departure: toldDeparture) }

    /// Of the ride under way.
    var stopKey: Said.StopKey { Said.StopKey(ride: rideKey(leg), stop: currentLeg.to.stop) }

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
