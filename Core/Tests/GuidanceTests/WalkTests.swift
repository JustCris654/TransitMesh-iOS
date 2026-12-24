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
