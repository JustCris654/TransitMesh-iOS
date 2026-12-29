/// Every threshold of the guidance, with its reason. Metres, seconds, and metres a second.
///
/// What the web app has too has the same value, so that both behave alike. The values were tuned with simulated travellers
/// on real plans, and are to be tuned again with tracks from the street.
enum Settings {
    // MARK: Which positions count

    /// A system gives the last position that it knows first, and that one can be minutes old.
    static let maxPositionAge = 10.0
    /// A coarser one, of the cells or of a wireless network, can be in another street.
    static let maxAccuracy = 100.0
    /// Worse than this, a position shows on the map but decides nothing on foot.
    static let goodAccuracy = 30.0
    /// A faster move is a jump, unless `agreeingPositions` in a row say the same.
    static let maxFootSpeed = 3.0
    /// Trains run at 300 km/h.
    static let maxVehicleSpeed = 95.0
    static let agreeingPositions = 3
    /// After so long without a position the clock tells where a vehicle is.
    static let noSignal = 20.0
    /// After a longer pause between two positions the speed is measured anew.
    static let gap = 30.0
    /// How long positions are kept: longer than every window of time below.
    static let trail = 90.0
    /// A clock that goes back by more was set by somebody.
    static let clockSetBack = 60.0

    // MARK: Where on a line

    /// A position is looked for on the line this far before and after the last one, and further after a pause.
    static let follow = 300.0
    /// Farther back than this from the furthest point, a road that the line uses twice is the later one.
    static let followBack = 80.0
    /// Positions go back and forth by so much while somebody goes on. Farther back they have turned round, on a line that
    /// goes back over itself.
    static let wobble = 10.0
    /// On foot first only as far as somebody can have walked since the last position, so much further and so much back, and
    /// this near the path: a path often comes back close beside itself.
    static let reach = 15.0
    static let reachBack = 30.0
    static let reachFirst = 45.0
    static let reachBeside = 20.0
    /// Beside the path, and beside the line of a ride, by so much they are not on it any more.
    static let offPath = 35.0
    static let besideLine = 40.0
    /// Or by so many times the error of the position, and some metres of the road.
    static let besideAccuracy = 1.5
    static let besideRoad = 15.0
    /// Of two passes on one road the one ahead of the furthest point.
    static let ahead = 10.0

    // MARK: Speeds

    static let speedWindow = 10.0
    /// For what must not depend on a vehicle that brakes.
    static let longSpeedWindow = 30.0
    /// Nobody walks this fast.
    static let vehicleSpeed = 4.0
    /// So many positions in a row must be as fast: one can be wrong.
    static let fastPositions = 2
    static let trainSpeed = 8.0
    /// The boats of the Grand Canal are little faster than a walker: only a longer time tells the two apart.
    static let boatSpeed = 1.7
    static let boatWindow = 45.0
    static let stillSpeed = 0.5
    static let footWindow = 20.0
    /// A vehicle in a jam goes on over a minute. In less time the positions of who stands still wander as far.
    static let jamWindow = 60.0
    static let minWalkSpeed = 0.5
    static let maxWalkSpeed = 2.5
    /// Of who hurries, for what can still be reached.
    static let hurrySpeed = 2.0
    static let minPace = 0.7

    // MARK: Leaving

    /// To spare at the stop. More at a station, which has platforms to find.
    static let busMargin = 120.0
    static let trainMargin = 240.0
    /// "Parti ora" and "sta arrivando" stand while it is time, or will be so soon: a prediction goes back and forth by half a
    /// minute. When it has not been time for so long, they are heard again.
    static let notYet = 60.0
    /// Farther than this from the stop where the plan starts, nobody comes on foot.
    static let startMax = 2000.0
    static let started = 30.0
    static let startedAlong = 25.0
    static let startedTime = 8.0
    /// The same for who was told to leave: their first corner can be near.
    static let leavingAlong = 15.0
    static let leavingTime = 3.0
    /// Who stands this near the start for some seconds has not left yet: the first positions wander.
    static let notLeft = 60.0
    static let notLeftTime = 20.0

    // MARK: On foot

    /// From this far on, and after this long, the pace is the traveller's and not the plan's.
    static let paceAfter = 100.0
    static let paceWindow = 60.0
    /// Length of a walk that has no path, for each metre of straight line.
    static let detour = 1.3
    static let atStop = 30.0
    /// This near, there is nothing between the traveller and the stop.
    static let atStopSure = 15.0
    static let nearStop = 50.0
    static let nearStopStillTime = 10.0
    /// Farther from the stop only a longer time tells who stands with wandering positions from who walks slowly.
    static let standingWindow = 45.0
    /// "Sono alla fermata" stays this long after its reason: it does not vanish under a finger, nor flicker with the error of
    /// the positions.
    static let atStopOffered = 20.0
    static let offPathTime = 10.0
    static let rerouteEvery = 30.0
    /// A minute less to spare than there was is news, a plan with little to spare is not.
    static let lateRisk = 60.0
    /// The pace wavers with the positions: a warning needs some time, and the screen a change of so much.
    static let lateRiskTime = 30.0
    static let marginStep = 20.0
    /// A walk that takes this much longer than there is time for misses the ride.
    static let missedGrace = 30.0
    static let missedFrom = 100.0
    /// From the point of a station to the far end of its platforms: who waits there is at the station.
    static let platform = 300.0
    /// Two rides in a row on trains of the same number are one train when it stands no longer than this between them.
    static let stayOnTime = 600.0
    /// Two feeds place one station up to so far apart.
    static let sameStation = 1000.0
    static let arrived = 25.0
    static let arrivedStill = 40.0
    static let arrivedStillTime = 20.0
    /// So many times as much way still to go as there is distance is a way round something.
    static let wayRound = 2.5

    // MARK: Turns

    /// A turn is told this long before it at the pace of the traveller, within these distances.
    static let turnTime = 25.0
    static let turnMin = 20.0
    static let turnMax = 60.0
    /// Nearer than this, no distance is said.
    static let turnNow = 15.0
    /// Positions run ahead: a turn stays until this far after it, but not beyond half of the way to the next one.
    static let turnPassed = 10.0
    /// Turns closer than this to each other are told together: there is no time to look at the phone again.
    static let turnJoin = 20.0
    /// More than three nobody remembers.
    static let maxJoinedTurns = 3
    /// The turns this near the stop are told before getting off: they are over before it is sure that somebody got off.
    static let firstTurns = 50.0
    /// A new walk whose first metres go back by more than this begins behind the traveller, who has turned round after as
    /// many.
    static let turnBackDegrees = 135.0
    static let turnBack = 15.0
    /// After so many new walks in so long, the traveller knows better: no more signals on foot.
    static let quietAfter = 3
    static let quietWithin = 600.0

    // MARK: At the stop

    /// This far from where they waited, for so long, they went away.
    static let away = 80.0
    static let awayTime = 20.0
    /// So long before its time a vehicle arrives.
    static let arriving = 60.0
    /// A smaller change of the departure, or of the arrival, is no news.
    static let delay = 180.0
    /// Between an answer and the next position a vehicle can seem to be minutes away from its time, and one bad position does
    /// the same.
    static let newArrivalTime = 30.0
    /// Still at the stop so long after the departure: the ride counts as overdue.
    static let goneAfter = 300.0
    /// A ride that only the timetable knows does not come any more so long after its time.
    static let latest = 1200.0
    /// What leaves so much later is no next departure: after the last bus of the evening it is the first one of tomorrow.
    static let longestWait = 7200.0
    /// The vehicle is this far past the stop, and the traveller is not.
    static let vehicleGone = 100.0
    static let maxVehicleAge = 120.0
    /// A line with fewer points than one in so many metres is no line to follow: some feeds draw a railway with a few,
    /// kilometres away from it.
    static let sketch = 500.0
    /// The real line is off such a one by less than this part of the way to the nearest stop.
    static let sketchBeside = 0.5
    /// The vehicle is looked for on its line where it is due, or behind and ahead of that by so much.
    static let vehicleLate = 1200.0
    static let vehicleEarly = 300.0
    /// Farther than this from the line, the vehicle is not on its way: at the depot, or a wrong position.
    static let vehicleBeside = 100.0
    /// A vehicle does not leave this early: until then the one that comes is the ride given up as gone.
    static let earlyDeparture = 60.0

    // MARK: Boarding

    /// Before the departure nobody is farther than this along the line.
    static let boardingReach = 1000.0
    static let leftStop = 80.0
    static let boarded = 150.0
    static let boardedWindow = 15.0
    /// Boats of the Grand Canal reach 2 to 3 m/s between two piers, who walks along it 1.4. Without what the error of the
    /// positions can add.
    static let boardedBoatSpeed = 1.8
    static let boardedBoatWindow = 60.0
    /// Coarse positions that are away from the line of a train for so long are not of somebody on it.
    static let absentTime = 60.0
    /// Not on the move for so long: it was a bad position, or a walk.
    static let boardingTime = 60.0
    /// So long for who is well past the stop: a vehicle can stand, as the signal comes back.
    static let boardingFarTime = 300.0

    // MARK: On board

    static let passedStop = 30.0
    /// On a train that stands at a stop, the traveller is no farther than this from the point of the stop.
    static let standing = 150.0
    /// Less than this is the rounding of a timetable.
    static let lag = 120.0
    static let offRouteTime = 20.0
    /// So many positions must say that the traveller is off the path or the line.
    static let offPositions = 3
    /// Nothing is said about the route so soon after boarding.
    static let offRouteAfter = 60.0
    static let backwards = 150.0
    /// Nearer than this to a stop, it is too late to press the button.
    static let button = 100.0
    static let leftEarlyTime = 45.0
    static let leftEarlyWay = 60.0
    static let leftEarlyBeside = 25.0
    static let leftEarlyStop = 150.0

    // MARK: Getting off

    /// The alert comes at most so long before the stop. Earlier for trains and boats, where people need longer to the door.
    static let nextOff = 120.0
    static let nextOffSlow = 240.0
    /// A last hop shorter than this is too short for an alert: it comes a stop earlier.
    static let shortHop = 65.0
    /// Between two close stops no vehicle is faster than this.
    static let shortHopSpeed = 7.0
    static let offHere = 40.0
    /// Farther than this from the stop, "here" is wrong.
    static let hereMax = 70.0
    static let passed = 150.0
    static let passedTime = 5.0
    static let boatPassedTime = 30.0
    /// The line is looked at this far beyond the stop for who is past it.
    static let passedReach = 2000.0
    static let atDoor = 20.0
    static let gotOff = 30.0
    static let gotOffAsideTime = 3.0
    static let gotOffWalkTime = 10.0
    static let gotOffStillTime = 60.0
    /// The next ride leaves from the same stop, or from one beside it: who changes stands there, and is off sooner.
    static let sameStop = 30.0
    static let sameStopTime = 20.0

    // MARK: After a pause

    /// Without an event for so long the app did not run, and no position was measured.
    static let pause = 20.0
    /// Without a position by then, the clock alone says where the traveller is.
    static let placeWithoutPosition = 10.0
    /// What weighs as much as one point in the search of the most likely phase.
    static let placePoint = 50.0
    static let placePointTime = 120.0
    /// With less than this between the best two, the traveller is asked.
    static let placeClear = 1.0
    /// With less than this they count as equal.
    static let placeSame = 0.4
    /// A guess that nobody corrects in this time is taken as right.
    static let question = 30.0

    // MARK: Changes

    /// Less than this between the arrival at the stop and the departure is little, as in a plan.
    static let tight = 60.0
    /// The backend also calls a change tight up to this, when the next departure arrives much later.
    static let tightRare = 300.0
    /// Shortly before getting off the times are good. Until then a change counts as lost only when `lostFar` is missing. On
    /// board, one that was lost can be made again only with `lostFar` to spare.
    static let changeSoon = 600.0
    static let lostFar = 180.0
    /// An answer that comes so soon after another has the same data: as soon as a change is in doubt, the app asks for the
    /// other departures too.
    static let sameAnswer = 10.0

    // MARK: What to ask

    static let refreshWaiting = 20.0
    static let refresh = 30.0
    static let refreshFar = 60.0
    static let soon = 600.0
    static let far = 1200.0
    /// Without an answer for so long, a search is made anew: the first vehicles of another journey have left.
    static let searchOld = 60.0
    static let staleNews = 90.0
    /// So old, other journeys are looked for again: their times count as live for two minutes.
    static let proposalsOld = 90.0
    /// So long after the end of the journey, nobody needs the times and the screen any more.
    static let forgotten = 1800.0
    /// Nobody is followed who is so much later than the best known times.
    static let maxLag = 7200.0
    /// What another journey must save to be proposed when the next departure is taken.
    static let better = 300.0
    /// Those that arrive no earlier any more go away again.
    static let stillBetter = 60.0
    static let maxProposals = 3
    /// How long before the departure a guidance can start: earlier it would be hours of positions for nothing.
    static let opens = 3600.0
    /// How long a saved one is worth something.
    static let keep = 43200.0

    // MARK: The traveller on the map

    /// The course is that of the last seconds, when they are far enough apart.
    static let courseWindow = 15.0
    static let courseMin = 10.0
    /// On foot, of these so many must be along the path, or there must be more of them: positions wander while somebody
    /// stands.
    static let courseAlong = 8.0
    static let courseSure = 15.0
    /// The way to go is that of so much of the path ahead: the map turns smoothly around a corner.
    static let lookAhead = 15.0
    /// Off the path it is where they have walked in the last seconds. The middles of the first and the last third of that
    /// time must be at least so far apart, which a slow walker makes, and more than the errors of the positions explain.
    /// But no more than a walker makes: a phone can report a large error for a whole walk.
    static let walkedWindow = 40.0
    static let walkedLeast = 20.0
    static let walkedMost = 25.0
    static let walkedErrors = 1.25
    /// Degrees.
    static let courseSway = 10.0
    /// Two points nearer to each other tell no direction.
    static let courseLeast = 5.0
}
