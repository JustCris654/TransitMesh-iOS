import Domain
import Foundation
import Testing

@testable import Guidance

// On foot: the turns, a new walk, and the time that is left.

private func walkPlay(_ plan: Plan) -> Play {
    Play(plan, from: plan.journey.departure.instant) { $0.walk(0).stay(40) }
}

/// Points in metres to the east and north of the start, and the turn at each corner.
private func plan(through points: [(east: Double, north: Double)], _ turns: [WalkStep.Direction]) throws -> Plan {
    var plan = try Plan(named: "rovereto-rosmini-walk")
    let start = plan.journey.legs[0].from.coordinate
    let path = points.map {
        Coordinate(latitude: start.latitude + $0.north / 111_195, longitude: start.longitude + $0.east / 77_400)
    }
    plan.journey.legs[0].path = path
    plan.journey.legs[0].to.coordinate = path.last!
    plan.journey.legs[0].kind = .walk(
        turns.enumerated().map {
            WalkStep(
                action: .turn, direction: $1, way: nil, name: "Via \($0 + 1)", isNameOfStreetAlongside: false,
                crossedStreet: nil, hasTrafficLights: false, start: $0 + 1, distance: 0)
        })
    return plan
}

@Test(arguments: [1, 5]) func turnsAreToldOnceBeforeTheCorner(every seconds: Int) throws {
    let plan = try Plan(named: "rovereto-rosmini-walk")
    var play = walkPlay(plan)
    play.every = seconds
    let turns = play.run().messages.filter { $0.message.id == "turn" }
    // Without the distances, that change with the positions.
    #expect(
        turns.map { $0.message.sentence.replacing(#/^Tra \d+ m /#, with: "").lowercased() } == [
            "prendi il sottopasso",
            "gira leggermente a destra, poi subito a sinistra",
            "prendi il sottopasso a destra, poi subito a destra",
            "prendi il sottopasso",
            "gira a sinistra, poi subito a sinistra",
            "gira tutto a destra lungo strada statale 12 del brennero, poi subito tutto a destra, poi prendi le scale a sinistra",
            "gira a destra lungo via delle grazie",
            "gira leggermente a sinistra in borgo santa caterina",
            "gira a destra in via dante alighieri",
        ])
    // The last one, at 1.3 m a second.
    guard case .walk(let steps) = plan.journey.legs[0].kind else { return }
    let corner = play.start + plan.track(0).path.alongs[steps[15].start] / 1.3
    #expect((15...35).contains(corner.timeIntervalSince(turns[8].at)))
}

@Test func cornersThatAreOverStayOver() throws {
    var play = walkPlay(try Plan(named: "rovereto-rosmini-walk"))
    play.noise = 12
    var shown: [Int] = []
    _ = play.run { if $0.phase == .walk { shown.append($0.nextCorners.first?.index ?? .max) } }
    #expect(Set(shown).count > 8)
    #expect(shown == shown.sorted())

    // Where the path comes back beside itself, the corners are those ahead.
    var loop = walkPlay(try plan(through: [(0, 0), (110, 0), (110, 10), (30, 10), (30, 200)], [.left, .left, .right]))
    loop.noise = 10
    #expect(
        loop.run().messages.map(\.message.sentence)
            == ["Tra 30 m gira a sinistra in Via 1, poi subito a sinistra", "Tra 30 m gira a destra in Via 3", "Sei arrivato"])

    // To the end of a street and back over the same points: only the way so far tells the two apart.
    let spur = walkPlay(try plan(through: [(0, 0), (60, 0), (0, 0), (0, 150)], [.sharpLeft, .right]))
    #expect(
        spur.run().messages.map(\.message.sentence)
            == ["Tra 30 m gira tutto a sinistra in Via 1", "Tra 30 m gira a destra in Via 2", "Sei arrivato"])
}

@Test func aNewWalk() throws {
    // Off the path and straight to the stop: a new walk, asked for once.
    let bus = try Plan(named: "mestre-venezia-4l")
    let stop = bus.journey.legs[1].from.coordinate
    var play = try busPlay(bus) { $0.stay(80).walk(0, until: 60).walk(to: stop) }
    play.find = { [bus.journey.walk(from: $0.origin, to: $0.destination)] }
    let played = play.run()
    #expect(played.ids == ["leave_now", "rerouted", "at_stop"])
    #expect(played.searches.map(\.options.avoided) == [Set(Mode.transit)])
    #expect(played.searches.map(\.destination) == [stop])

    // It begins behind the traveller, who has walked past the corner.
    let plan = try plan(through: [(0, 0), (100, 0), (100, 200)], [.left])
    let back = try GuidanceTests.plan(through: [(170, 0), (100, 0), (100, 200)], [.right]).journey
    let (corner, end) = (plan.journey.legs[0].path[1], plan.journey.legs[0].path[2])
    var behind = Play(plan, from: plan.journey.departure.instant) {
        $0.walk(0, until: 100).walk(to: Coordinate(latitude: corner.latitude, longitude: corner.longitude + 0.0009))
            .walk(to: corner).walk(to: end).stay(30)
    }
    behind.noise = 3
    behind.find = { _ in [back] }
    let turned = behind.run()
    #expect(
        turned.messages.map(\.message.sentence) == [
            "Tra 30 m gira a sinistra in Via 1", "Nuovo percorso: torna indietro", "Tra 30 m gira a destra in Via 1",
            "Sei arrivato",
        ])
    #expect(behind.run(until: turned.first("rerouted")!.at).guide.words.title == "Torna indietro")
}

@Test func theWayAhead() throws {
    var plan = try plan(through: [(0, 0), (100, 0), (100, 200)], [.left])
    let path = plan.journey.legs[0].path
    let (corner, end) = (path[1], path[2])
    func metres(east: Double, north: Double) -> Coordinate {
        Coordinate(latitude: path[0].latitude + north / 111_195, longitude: path[0].longitude + east / 77_400)
    }
    // The door is away from the path: nobody has arrived before its end.
    plan.journey.legs[0].to.coordinate = metres(east: 145, north: 200)
    /// From -180 to 180, by the seconds since the start.
    func courses(_ play: Play) -> [(second: Double, course: Double)] {
        var courses: [(second: Double, course: Double)] = []
        _ = play.run { guide in
            guard let course = guide.courseAhead else { return }
            courses.append((guide.now.timeIntervalSince(play.start), course > 180 ? course - 360 : course))
        }
        return courses
    }

    var walk = Play(plan, from: plan.journey.departure.instant) {
        $0.walk(0, until: 40).stay(40).walk(to: corner).walk(to: end).stay(10)
    }
    walk.noise = 3
    let onPath = courses(walk)
    func between(_ from: Double, _ to: Double) -> [Double] {
        onPath.filter { (from...to).contains($0.second) }.map(\.course)
    }
    // At 1.3 m a second: they stand from second 31 to 71, are at the corner at 117, and at the end at 271.
    #expect(between(1, 31).count == 31)
    #expect(between(1, 90).allSatisfy { abs($0 - 90) <= 10 })
    #expect(Set(between(51, 70)).count == 1)
    #expect(between(150, 280).allSatisfy { abs($0) <= 10 })
    #expect(between(255, 280).count == 26)
    var least = 180.0
    for course in between(90, 150) {
        #expect(course <= least + 10)
        least = min(least, course)
    }

    // A slow walker with few positions.
    var slow = Play(plan, from: plan.journey.departure.instant) { $0.walk(to: corner, speed: 0.8).walk(to: end, speed: 0.8) }
    (slow.noise, slow.every) = (3, 8)
    #expect(courses(slow).filter { $0.second > 145 }.allSatisfy { abs($0.course) <= 10 })

    // Who waits just before the corner, with bad positions, sees the next street too early at most. It does not turn back.
    var light = Play(plan, from: plan.journey.departure.instant) { $0.walk(0, until: 89).stay(120) }
    light.noise = 8
    let waiting = courses(light).filter { $0.second > 60 }.map(\.course)
    #expect(waiting.count > 120 && zip(waiting, waiting.dropFirst()).allSatisfy { $1 <= $0 + 10 })

    // To the end of a street and back over the same points: it turns round once, and then into the next street.
    let there = try GuidanceTests.plan(through: [(0, 0), (60, 0), (0, 0), (0, 150)], [.sharpLeft, .right])
    var spur = Play(there, from: there.journey.departure.instant) { $0.walk(0) }
    spur.noise = 3
    let turning = courses(spur).map(\.course)
    #expect(zip(turning, turning.dropFirst()).count { abs($0 - $1) > 30 } == 1)
    #expect(turning.suffix(60).allSatisfy { abs($0) <= 10 })

    // Straight on past the corner: into the next street, and back when it is sure. Not to and fro at the edge of the path.
    var past = Play(plan, from: plan.journey.departure.instant) { $0.walk(to: corner).walk(to: metres(east: 260, north: 0)) }
    past.noise = 5
    let missing = courses(past).map(\.course).drop { $0 > 45 }.drop { $0 < 45 }
    #expect(missing.count > 60)
    #expect(missing.allSatisfy { abs($0 - 90) <= 45 })

    // Off the path only the movement tells, until there is a new one: that counts at once, also for who stands.
    let (aside, back) = (metres(east: 220, north: 60), metres(east: 220, north: 260))
    var off = Play(plan, from: plan.journey.departure.instant) {
        $0.walk(to: corner).walk(to: metres(east: 100, north: 60)).walk(to: aside).stay(60)
    }
    off.noise = 3
    let astray = courses(off).filter { $0.second > 180 }
    #expect(astray.count > 60)
    #expect(astray.allSatisfy { abs($0.course - 90) <= 15 })
    // It does not sway with each position.
    #expect(Set(astray.map(\.course)).count <= 5)
    // They stand from second 215.
    #expect(Set(astray.filter { $0.second > 235 }.map(\.course)).count == 1)
    // Neither do bad positions turn the map of who stands there for minutes.
    var lost = Play(plan, from: plan.journey.departure.instant) {
        $0.walk(to: corner).walk(to: metres(east: 100, north: 60)).walk(to: aside).stay(300)
    }
    lost.noise = 8
    let standing = courses(lost).filter { $0.second > 250 }.map(\.course)
    #expect(standing.count > 250)
    #expect(standing.allSatisfy { abs($0 - standing[0]) <= 20 })

    // A phone that reports a large error all the time still tells the direction.
    var coarse = Play(plan, from: plan.journey.departure.instant) {
        $0.walk(to: corner).walk(to: metres(east: 220, north: 0)).walk(to: metres(east: 220, north: -200))
    }
    coarse.distort = { position, _ in Position(coordinate: position.coordinate, accuracy: 20, measuredAt: position.measuredAt) }
    // They turn at second 169.
    let south = courses(coarse).filter { $0.second > 220 }.map(\.course)
    #expect(south.count > 90)
    #expect(south.allSatisfy { abs($0) >= 155 })

    off.find = { [plan] request in
        // Looked for on the way, and found only once they stand.
        request.origin.distance(to: aside) < 15 ? [plan.journey.walk(from: aside, to: back)] : []
    }
    var found: [Double] = []
    _ = off.run { if $0.track.path.points.first == aside { found.append($0.courseAhead ?? .nan) } }
    #expect(found.count > 5)
    #expect(found.allSatisfy { min($0, 360 - $0) <= 10 })
}

/// Whoever goes another way three times in a few minutes does not want to hear about it.
@Test func aTravellerWhoKnowsBetter() throws {
    let plan = try Plan(named: "rovereto-rosmini-walk")
    let leg = plan.journey.legs[0]
    let beside = Coordinate(latitude: leg.from.coordinate.latitude - 0.004, longitude: leg.to.coordinate.longitude + 0.002)
    var play = Play(plan, from: plan.journey.departure.instant) { $0.walk(to: beside) }
    play.find = { request in
        var walk = plan.journey.walk(from: request.origin, to: request.destination)
        walk.legs[0].kind = leg.kind
        return [walk]
    }
    let played = play.run()
    #expect(played.guide.reroutes.count > 3)
    #expect(played.ids.filter { $0 == "rerouted" }.count == 2)
    let quiet = played.guide.reroutes[2]
    #expect(!played.messages.contains { $0.message.id == "turn" && $0.at > quiet })
    #expect(played.guide.words.details.contains("Ti seguo in silenzio."))
}

@Test func theTimeToSpare() throws {
    // The bus leaves at 16:58, and the walk takes 344 s at the pace of the plan.
    func ids(from start: String, _ way: (Traveller) -> Traveller) throws -> [String] {
        try busPlay(from: start, way).run(until: at("16:57:00")).ids
    }
    // A plan with little to spare is no news.
    #expect(try !ids(from: "16:51:40") { $0.walk(0).stay(60) }.contains("late_risk"))
    // Less time than there was is, and so is a pace that does not make it.
    #expect(
        try ids(from: "16:51:00") { $0.walk(0, until: 200).stay(60).walk(to: $0.plan.journey.legs[1].from.coordinate) }
            .contains("late_risk"))
    #expect(try ids(from: "16:51:50") { $0.walk(0, speed: 1.15) }.contains("late_risk"))

    // Who leaves the stop for a while finds it again.
    let away = try busPlay(from: "16:40:00") {
        let stop = $0.plan.journey.legs[1].from.coordinate
        return $0.walk(0).stay(60)
            .walk(to: Coordinate(latitude: stop.latitude + 0.0012, longitude: stop.longitude + 0.0012)).stay(120)
            .walk(to: stop).ride(1).walk(2).stay(60)
    }.run()
    #expect(away.ids == Array(whole.dropFirst()))
    #expect(away.phases.map(\.phase).filter { $0 != .board }.prefix(5) == [.ready, .walk, .wait, .walk, .wait])
}

/// "Sono alla fermata" is there only for who the guide may not see arrive.
@Test func atTheStopIsOfferedOnlyWhenNeeded() throws {
    /// The seconds from the start on foot or before it, and at which of them the answer was offered.
    func offers(_ play: Play) -> (offered: [Int], all: [Int], played: Played) {
        var (offered, all): ([Int], [Int]) = ([], [])
        let played = play.run { guide in
            guard guide.phase == .ready || guide.phase == .walk else { return }
            let second = Int(guide.now.timeIntervalSince(play.start))
            all.append(second)
            if guide.screen.answers.contains(.atStop) { offered.append(second) }
        }
        return (offered, all, played)
    }
    let normal = try busPlay { $0.stay(80).walk(0).stay(60) }
    let seen = offers(normal)
    #expect(seen.offered.isEmpty && seen.played.guide.phase == .wait)

    // Indoors: the first position can take some seconds.
    var indoors = try busPlay { $0.stay(60) }
    indoors.distort = { _, _ in nil }
    #expect(offers(indoors).offered == Array(21...60))

    // The signal is lost on the way, and comes back.
    let (lost, back) = (normal.start + 150, normal.start + 210)
    var tunnel = normal
    tunnel.distort = { $1 >= lost && $1 < back ? nil : $0 }
    let unseen = offers(tunnel).offered
    #expect((169...174).contains(try #require(unseen.first)))
    #expect((225...235).contains(try #require(unseen.last)))
    #expect(unseen == Array(unseen[0]...unseen[unseen.count - 1]))

    // An error that goes back and forth around the limit does not make it flicker.
    var coarse = normal
    coarse.distort = { position, time in
        guard time >= lost else { return position }
        var position = position
        position.accuracy = Int(time.timeIntervalSince(lost)) % 2 == 0 ? 25 : 40
        return position
    }
    let wavering = offers(coarse)
    #expect(wavering.offered == Array(151...(try #require(wavering.all.last))))

    // Standing where the guide does not take them as at the stop, but they may well be: the first time it is offered.
    func offer(toWhoStands play: Play) throws -> Int {
        let standing = offers(play)
        #expect(standing.played.guide.phase == .walk)
        let since = Int(play.traveller.now.timeIntervalSince(play.start)) - 120
        return try #require(standing.offered.first) - since
    }
    let bus = normal.plan
    let length = Path(bus.journey.legs[0].path).length
    #expect((0...60).contains(try offer(toWhoStands: busPlay { $0.stay(80).walk(0, until: length - 65).stay(120) })))

    // Back towards a stop that they went away from: there is no path.
    func beside(_ stop: Coordinate, north: Double, east: Double) -> Coordinate {
        Coordinate(latitude: stop.latitude + north / 111_195, longitude: stop.longitude + east / 78_000)
    }
    let stop = bus.journey.legs[1].from.coordinate
    let returning = try busPlay(from: "16:40:00") {
        $0.walk(0).stay(60).walk(to: beside(stop, north: 160, east: 0)).walk(to: beside(stop, north: 65, east: 0)).stay(120)
    }
    #expect((0...60).contains(try offer(toWhoStands: returning)))

    // On a platform, off the path and with bad positions.
    let train = try Plan(named: "trento-rovereto-train")
    let leaves = train.journey.departure.instant
    var platform = Play(train, from: leaves - 280) {
        $0.stay(80).walk(0, until: 600)
            .walk(to: beside(train.journey.legs[1].from.coordinate, north: -85, east: -85)).stay(120)
    }
    platform.noise = 8
    #expect((0...60).contains(try offer(toWhoStands: platform)))

    // Without a signal for a while, it stays until the positions tell again that they stand there.
    let (hidden, seenAgain) = (platform.traveller.now - 60, platform.traveller.now - 20)
    var hall = platform
    hall.traveller = hall.traveller.stay(60)
    hall.distort = { $1 >= hidden && $1 < seenAgain ? nil : $0 }
    let kept = offers(hall)
    #expect(kept.offered == Array(kept.offered[0]...(try #require(kept.all.last))))

    // A slow walk through the whole surroundings of a station.
    #expect(offers(Play(train, from: leaves - 200) { $0.stay(150).walk(0, speed: 0.9) }).offered.isEmpty)

    // The same where the path turns back on the other side of a road: in a straight line they get nowhere.
    var turning = train
    turning.journey.legs[0].path = [(165, -100), (165, 100), (150, 100), (150, -50), (0, 0)].map {
        beside(train.journey.legs[1].from.coordinate, north: $0, east: $1)
    }
    let turned = offers(Play(turning, from: leaves - 200) { $0.walk(0, speed: 0.9) })
    #expect(turned.offered.isEmpty && turned.played.guide.phase == .wait)
}

extension Journey {
    /// What the backend answers when all vehicles are avoided: here in a straight line.
    func walk(from start: Coordinate, to end: Coordinate) -> Journey {
        var leg = legs[0]
        leg.kind = .walk([])
        (leg.from.coordinate, leg.to.coordinate, leg.path) = (start, end, [start, end])
        leg.distance = Int(start.distance(to: end).rounded())
        leg.arrival.best.instant = leg.departure.best.instant + (Double(leg.distance) / 1.3).rounded()
        return Journey(legs: [leg])
    }
}
