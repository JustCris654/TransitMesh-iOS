import Domain
import Foundation
import Testing

@testable import Guidance

// The next change, judged on board: the bus 4L, five minutes on foot, and the boat 2 at 17:22.

/// The bus is late, and its source says so from 17:00 on.
private func latePlay(_ plan: Plan, _ late: Double, _ after: (Traveller) -> Traveller = { $0 }) throws -> Play {
    var play = try busPlay(plan) { after($0.stay(80).walk(0).ride(1, late: late)) }
    play.answer = { now in
        now < at("17:00:00") ? (plan.trips, []) : ([plan.trips[0].predicted(late: late)] + plan.trips.dropFirst(), [])
    }
    return play
}

private func withoutOtherBoats(_ plan: Plan) -> Plan {
    var plan = plan
    plan.journey.legs[3].change { $0.alternatives = [] }
    return plan
}

private let last = RunID(feed: "", trip: "last", serviceDate: "")

/// The same journey with a second boat after the first one, an hour later.
private func withLastBoat(_ plan: Plan) throws -> Plan {
    var plan = withoutOtherBoats(plan)
    var trip = try #require(plan.trips.first { $0.run == plan.journey.legs[3].ride?.run }).predicted(late: 3600)
    trip.run = last
    plan.trips.append(trip)
    var leg = plan.journey.legs[3]
    leg.change { $0.run = last }
    plan.journey.legs += Journey(legs: [leg]).moved(byLater: 3600).legs
    return plan
}

@Test func theNextChange() throws {
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    let enough = try latePlay(plan, 180).run()
    #expect(!enough.ids.contains { $0.hasPrefix("change") } && enough.searches.isEmpty)

    // It becomes tight: told once, on board, and on the screen since then.
    let play = try latePlay(plan, 300)
    let tight = play.run()
    #expect(tight.ids.filter { $0.hasPrefix("change") } == ["change_risk"])
    #expect(tight.first("change_risk")!.text == "Al cambio hai 6 min, 5 min di cammino: scendi pronto")
    let words = play.run(until: tight.first("change_risk")!.at).guide.words
    #expect(words.title == "Scendi a VENEZIA" && words.details.last == "Al cambio hai 6 min, 5 min di cammino.")

    // The backend also calls it tight with more time when no boat leaves soon after it. The prediction moves with each answer.
    var rare = try latePlay(plan, 200)
    rare.tightBelow = 300
    var answers = 0.0
    rare.answer = { _ in
        answers += 1
        return (
            [plan.trips[0].predicted(late: 200 + answers.truncatingRemainder(dividingBy: 3) * 5)] + plan.trips.dropFirst(), []
        )
    }
    #expect(rare.run(until: at("17:06:00")).ids.contains("change_risk"))

    // It is lost: the next departure of the same line takes its place, although another line leaves at 17:32.
    let lost = try latePlay(plan, 420) { $0.walk(2).ride(3, late: 720).walk(4).stay(60) }.run()
    #expect(
        lost.ids.drop { $0 != "boarded" } == [
            "boarded", "change_lost", "next_off", "last_stop", "off_here", "at_stop", "arriving", "boarded", "next_off",
            "off_here", "arrived",
        ])
    #expect(lost.first("change_lost")!.text == "Perdi il battello 2 delle 17:22. Il prossimo passa alle 17:34")

    // The boat comes so late that they take it after all, also when the phone was locked on the way to it.
    var caught = try latePlay(plan, 420) { $0.walk(2).ride(3, late: 300).walk(4).stay(60) }
    caught.pauses = [at("17:13:00")..<at("17:13:30")]
    let onIt = caught.run()
    #expect(onIt.ids.contains("change_lost"))
    #expect(onIt.guide.journey.legs[3].ride?.run == plan.journey.legs[3].ride?.run)

    // Nothing leaves after it: who was told that they lose it does not wait for it when they come to the stop.
    let last = try latePlay(withoutOtherBoats(plan), 420) { $0.walk(2).stay(300) }.run()
    #expect(last.ids.suffix(4) == ["change_lost", "next_off", "last_stop", "off_here"])
    #expect(last.guide.phase == .wait && last.guide.loss == .missed && last.guide.isWayNeeded)

    // Known before the bus is there: they wait for it all the same, and read which ride is lost.
    let early = try latePlay(withoutOtherBoats(plan), 600)
    let waits = early.run(until: at("17:07:30")).guide
    guard case .wait(let waiting) = waits.screen.instruction, case .lost(let boat, .nothingFound) = waiting.change else {
        Issue.record("not waiting with a change that is lost")
        return
    }
    #expect(waiting.minutes == 0 && waiting.otherWays == nil && boat.departure.instant == at("17:22:00"))
    #expect(waits.screen.answers == [.aboard, .search])

    // One answer can be wrong.
    var wrong = try latePlay(plan, 0)
    wrong.answer = { now in
        let isWrong = (at("17:04:00")..<at("17:04:30")).contains(now)
        return ([plan.trips[0].predicted(late: isWrong ? 900 : 0)] + plan.trips.dropFirst(), [])
    }
    #expect(!wrong.run().ids.contains("change_lost"))
}

/// A jam before the last stop makes them lose the boat. It is late too, and they get on it all the same.
@Test func aLostRideThatTheyGetOn() throws {
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    let play = try busPlay(plan) {
        $0.stay(80).walk(0).ride(1, late: 120, jam: (hop: 6, metres: 280)).walk(2).ride(3, late: 400).walk(4).stay(60)
    }
    var alerts: [Guide.Phase: Set<String?>] = [:]
    let played = play.run { if $0.leg == 3 { alerts[$0.phase, default: []].insert($0.alert?.sentence) } }
    #expect(alerts[.wait] == ["Perdi il battello 2 delle 17:22. Il prossimo passa alle 17:34"])
    #expect(alerts[.board] == [nil])
    #expect(played.guide.journey.legs[3].ride?.run == plan.journey.legs[3].ride?.run && played.guide.phase == .done)
}

/// Something wrong is said once of a ride, and then its feed is silent. The answers about the other ride confirm nothing.
@Test func onlyNewsOfTheSameRideConfirm() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let (bus, boat) = (try #require(plan.journey.legs[1].ride), try #require(plan.journey.legs[3].ride))
    let wrong: [(run: RunID, from: String, change: (inout Trip) -> Void)] = [
        (bus.run, "17:02:00", { $0.calls[bus.alight].state = .canceled }), (boat.run, "17:02:00", { $0.state = .canceled }),
        (bus.run, "16:50:00", { $0 = $0.predicted(late: 900) }),
    ]
    for (run, start, change) in wrong {
        var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(2).ride(3).walk(4).stay(60) }
        play.answer = { now in
            var trips = plan.trips
            if (at(start)..<at(start) + 30).contains(now) {
                for index in trips.indices where trips[index].run == run { change(&trips[index]) }
            } else if (at(start) + 30..<at(start) + 150).contains(now) {
                trips.removeAll { $0.run == run }
            }
            return (trips, [])
        }
        let played = play.run()
        #expect(Set(played.alerts).isDisjoint(with: ["canceled", "change_lost", "exit_skipped"]))
        #expect(played.guide.journey.legs[1].to == plan.journey.legs[1].to)
    }
}

/// One answer has wrong times, and its feed has nothing after it. The boat is not lost, whatever comes later.
@Test func oneAnswerWithWrongTimes() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let (bus, boat) = (try #require(plan.journey.legs[1].ride).run, try #require(plan.journey.legs[3].ride).run)
    func alerts(_ wrong: RunID, _ time: String, by seconds: Double, busLate late: Double = 0, beside: Double = 0) throws
        -> [String]
    {
        var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: late).walk(2).ride(3).walk(4).stay(60) }
        var saidAt: Date?
        play.answer = { now in
            var trips = plan.trips
            if now >= at("16:59:00") { trips[0] = trips[0].predicted(late: late) }
            if now >= at(time) {
                saidAt = saidAt ?? now
                trips = trips.compactMap { $0.run != wrong ? $0 : now == saidAt ? $0.predicted(late: seconds) : nil }
            }
            return (trips, [])
        }
        play.distort = { position, now in
            var position = position
            if at("16:59:00")..<at("17:03:00") ~= now { position.coordinate.latitude += beside / 111_195 }
            return position
        }
        return play.run().alerts
    }
    // There is little time at first, and too little for it when they are ten minutes from the change.
    #expect(try !alerts(boat, "16:57:00", by: -360).contains("change_lost"))
    // Too little only with the three minutes that the bus is late, which its feed says later, and again and again.
    #expect(try !alerts(boat, "16:56:00", by: -240, busLate: 180).contains("change_lost"))
    // Beside the line the position measures no delay. What it has measured before that answer does not count.
    #expect(try !alerts(bus, "17:01:00", by: 600, beside: 60).contains("change_lost"))
}

/// The boat is really lost, and one of the two feeds is silent after its first answer.
@Test func aLostChangeWithASilentFeed() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let boat = try #require(plan.journey.legs[3].ride).run
    func played(_ answer: @escaping (Date) -> [Trip]) throws -> Played {
        var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 600).walk(2).stay(60) }
        play.answer = { (answer($0), []) }
        return play.run()
    }
    // That of the bus tells the delay once, at the stop. On board the position does.
    let others = Array(plan.trips.dropFirst())
    for silence in [plan.trips, others] {
        let onBoard = try played { now in
            if now < at("16:57:00") { return plan.trips }
            return now < at("16:57:20") ? [plan.trips[0].predicted(late: 600)] + others : silence
        }
        let lost = try #require(onBoard.first("change_lost"))
        #expect(at("17:08:00")..<at("17:09:00") ~= lost.at && onBoard.alerts.filter { $0 == "change_lost" }.count == 1)
    }
    // That of the boat has moved it by ten seconds when the delay came. Without them it is as lost.
    let atHome = try played { now in
        let isLate = now >= at("16:55:00")
        let boats = others.filter { $0.run == boat }.map { $0.predicted(late: isLate ? 10 : 0) }
        return [plan.trips[0].predicted(late: isLate ? 600 : 0)] + (now < at("16:55:20") ? boats : [])
    }
    #expect(try #require(atHome.first("change_lost")).at < at("16:56:00"))
}

/// The bus is ten minutes late and the connection is missed. On board, only the feed of the boat can restore it.
@Test func aMissedConnectionIsRestoredOnBoard() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let boat = try #require(plan.journey.legs[3].ride).run
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, late: 600).walk(2).ride(3, late: 900).walk(4).stay(60) }
    func answer(_ change: @escaping (inout Trip) -> Void) -> (Date) -> (trips: [Trip], vehicles: [Vehicle])? {
        { now in
            var trips = plan.trips
            if now >= at("17:00:00") { trips[0] = trips[0].predicted(late: 600) }
            if now >= at("17:10:00") { for index in trips.indices { change(&trips[index]) } }
            return (trips, [])
        }
    }
    play.answer = answer { if $0.run == boat { $0 = $0.predicted(late: 900) } }
    let restored = play.run()
    let changes = restored.messages.filter { ["change_lost", "restored"].contains($0.message.id) }
    #expect(
        changes.map(\.message.sentence) == [
            "Perdi il battello 2 delle 17:22. Cerco un altro percorso", "Il battello 2 delle 17:37 passa, puoi prenderlo",
        ])
    #expect(try at("17:10:00")..<at("17:11:00") ~= #require(changes.last).at)
    let after = play.run(until: at("17:12:00")).guide
    #expect(after.phase == .ride && !after.isWayNeeded && after.words.details.allSatisfy { !$0.contains("Perdi") })

    // The bus is reported as canceled, with its scheduled times. The position shows that it is as late as before.
    play.answer = answer { if $0.run == plan.trips[0].run { ($0.state, $0.calls) = (.canceled, plan.trips[0].calls) } }
    #expect(play.run(until: at("17:19:00")).alerts.filter { ["change_lost", "restored"].contains($0) } == ["change_lost"])
}

/// The line of the boat is suspended while the feed of the bus is down, so the backend returns no alternative departures. Those
/// of the plan are not announced one after the other.
@Test func aSuspendedLineAfterASilentFeed() throws {
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    let boat = try #require(plan.journey.legs[3].ride)
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(2).stay(60) }
    play.answer = { now in
        if now < at("17:00:00") { return (plan.trips, []) }
        let boats = ([boat.run] + boat.alternatives.map(\.run)).map { run in
            var trip = plan.trips.first { $0.run == boat.run }!
            (trip.run, trip.state) = (run, .canceled)
            return trip
        }
        return (boats, [])
    }
    let canceled = play.run().messages.filter { $0.message.id == "canceled" }
    #expect(canceled.map(\.message.sentence) == ["Il battello 2 delle 17:22 è soppresso. Cerco un altro percorso"])
}

/// Later than told, on board: once, and only on the screen.
@Test func theArrivalChanges() throws {
    // The bus loses minutes in a jam. The boat after it leaves as planned, and so the journey ends as planned.
    let plan = try Plan(named: "mestre-rialto-4l-boat")
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1, jam: (hop: 2, metres: 240)).walk(2).ride(3).walk(4).stay(60) }
    let jam = play.run()
    #expect(jam.ids.filter { $0 == "new_arrival" }.count == 1 && !jam.alerts.contains("new_arrival"))
    #expect(jam.first("new_arrival")!.text == "Ora arrivi a VENEZIA alle 17:14")

    // The boat is late, and its source says so while they are still on the bus. At its stop that is no news any more.
    let boat = plan.journey.legs[3].ride?.run
    func times(from time: String) -> (Date) -> (trips: [Trip], vehicles: [Vehicle])? {
        { now in (plan.trips.map { $0.run == boat && now >= at(time) ? $0.predicted(late: 300) : $0 }, []) }
    }
    play.traveller = Traveller(plan, from: play.start).stay(80).walk(0).ride(1).walk(2).ride(3, late: 300).walk(4).stay(60)
    play.answer = times(from: "17:03:00")
    let late = play.run()
    #expect(late.ids.filter { $0 == "new_arrival" || $0 == "delay" } == ["new_arrival"])
    #expect(late.first("new_arrival")!.text == "Ora arrivi alle 17:47")

    // The other way round, the delay at the stop has said it already.
    play.answer = times(from: "17:18:00")
    #expect(play.run().ids.filter { $0 == "new_arrival" || $0 == "delay" } == ["delay"])
}

/// On board, and nothing leaves after it: the way that was looked for is not needed any more.
@Test func aNextRideThatIsNotCanceledAnyMore() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(2).ride(3).walk(4).stay(60) }
    play.answer = { now in
        var boat = plan.trips.first { $0.run == plan.journey.legs[3].ride?.run }!
        if at("17:00:00")...at("17:04:00") ~= now { boat.state = .canceled }
        return (plan.trips.filter { $0.run != boat.run } + [boat], [])
    }
    let bad = play.run(until: at("17:04:00")).guide
    #expect(bad.isWayNeeded && bad.proposals == [])
    // It has the timetable again, which counts after two minutes.
    let good = play.run(until: at("17:07:00")).guide
    guard case .ride(let riding) = good.screen.instruction, case .restored = good.alert else {
        Issue.record("not on the way to a ride that can be taken")
        return
    }
    #expect(riding.change == nil && !good.isWayNeeded && good.proposals == nil)
    #expect(good.alert?.sentence == "Il battello 2 delle 17:22 passa, puoi prenderlo")
    // It leaves a little earlier, which is no news: the lock screen has the time of the page.
    var moved = play
    moved.answer = { now in
        let known = play.answer!(now)!
        return (now < at("17:07:00") ? known.trips : known.trips.map { $0.predicted(late: -120) }, [])
    }
    #expect(moved.run(until: at("17:08:00")).guide.alert?.sentence == "Il battello 2 delle 17:20 passa, puoi prenderlo")
    let played = play.run()
    #expect(played.alerts.filter { ["canceled", "restored"].contains($0) } == ["canceled", "restored"])
    #expect(played.guide.phase == .done)
}

/// The boat is lost while they are still at home, and nothing leaves after it: nobody is sent off for the bus.
@Test func aLaterRideIsLostBeforeTheyLeave() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let boat = plan.journey.legs[3].ride?.run
    // The bus is said to be late, and is on time again. One answer can be wrong, also when the app asks twice at once.
    for (end, before) in [("16:38:00", ["change_lost", "restored"]), ("16:35:30", [])] {
        var late = Play(plan, from: at("16:30:00")) { $0.stay(1260) }
        late.answer = { now in
            let isLate = at("16:35:00")..<at(end) ~= now
            return ([plan.trips[0].predicted(late: isLate ? 900 : 0)] + plan.trips.dropFirst(), [])
        }
        let onTime = late.run()
        #expect(onTime.alerts == before + ["leave_now"] && !onTime.guide.isWayNeeded)
    }

    func times(_ canceled: @escaping (Trip, Date) -> Bool) -> (Date) -> (trips: [Trip], vehicles: [Vehicle])? {
        { now in
            var trips = plan.trips
            for index in trips.indices where canceled(trips[index], now) { trips[index].state = .canceled }
            return (trips, [])
        }
    }
    let other = plan.journey.moved(byLater: 3600)
    var play = Play(plan, from: at("16:35:00")) { $0.stay(1200) }
    play.find = { _ in [other] }
    play.answer = times { trip, now in trip.run == boat && at("16:40:00")..<at("16:49:00") ~= now }
    let lost = play.run(until: at("16:50:50")).guide
    #expect(lost.words.title == "Serve un altro percorso" && !lost.words.isAlert && lost.proposals == [other])
    #expect(lost.phase == .ready && lost.screen.answers == [.search, .alreadyAboard])
    // It runs again, and it is time. Its timetable counts after two minutes.
    let played = play.run(until: at("16:53:00"))
    #expect(played.alerts == ["canceled", "restored", "leave_now"])
    #expect(played.guide.words.title == "Parti ora" && played.guide.words.isAlert && played.guide.proposals == nil)

    // The next bus replaces the canceled one, because the boat is ten minutes late. The boat is then canceled and
    // reinstated on time, too early for that connection.
    let bus = plan.journey.legs[1].ride?.run
    let canceled = times { trip, now in
        trip.run == bus ? now >= at("16:40:00") : trip.run == boat && at("16:45:00")..<at("16:50:00") ~= now
    }
    play.answer = { now in
        let trips = canceled(now)?.trips ?? []
        return (trips.map { $0.run == boat && now < at("16:45:00") ? $0.predicted(late: 600) : $0 }, [])
    }
    var titles: Set<String> = []
    let late = play.run { if $0.now > at("16:47:00") { titles.insert($0.words.title) } }
    #expect(late.guide.journey.legs[1].departure.best.instant == at("17:08:00"))
    #expect(late.alerts == ["canceled", "canceled"] && titles == ["Serve un altro percorso"])
    guard late.guide.isWayNeeded, case .lost(let ride, .found) = late.guide.lostRest else {
        Issue.record("they do not hear why")
        return
    }
    #expect(ride.leg == 3)
}

/// The bus can be taken after all, and the boat after it still cannot: nobody hears that the journey goes on.
@Test func whatIsLeftOfTwoLosses() throws {
    var plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let (bus, boat) = (plan.journey.legs[1].ride?.run, plan.journey.legs[3].ride?.run)
    func times(
        late: @escaping (Date) -> TimeInterval, _ canceled: @escaping (Trip, Date) -> Bool
    ) -> (Date) -> (trips: [Trip], vehicles: [Vehicle])? {
        { [plan] now in
            var trips = plan.trips.map { $0.run == bus ? $0.predicted(late: late(now)) : $0 }
            for index in trips.indices where canceled(trips[index], now) { trips[index].state = .canceled }
            return (trips, [])
        }
    }
    let other = plan.journey.moved(byLater: 3600)

    // The boat is canceled, they miss the bus, and then that is late.
    var play = Play(plan, from: at("16:35:00")) { $0.stay(1860) }
    play.find = { _ in [other] }
    play.answer = times(late: { $0 < at("17:01:00") ? 0 : 900 }) { trip, now in trip.run == boat && now >= at("16:40:00") }
    let missed = play.run(until: at("17:01:00"))
    #expect(missed.alerts == ["canceled", "missed"] && missed.guide.loss == .missed)
    var withoutWays = 0
    let late = play.run {
        if $0.now >= at("16:41:00"), $0.proposals?.isEmpty ?? true, $0.needs.search == nil { withoutWays += 1 }
    }
    #expect(late.alerts == ["canceled", "missed"] && late.guide.loss == nil && withoutWays == 0)
    #expect(late.guide.words.title == "Serve un altro percorso" && late.guide.isWayNeeded)
    guard case .givenUp(let ride, .canceled, next: nil) = late.guide.alert else {
        Issue.record("the lock screen has the wrong reason")
        return
    }
    #expect(ride.leg == 3)

    // A bus that is said to be late makes them lose the boat, and hides that the ride after it is canceled. On time again,
    // that is what they hear.
    plan = try withLastBoat(plan)
    play = Play(plan, from: at("16:30:00")) { $0.stay(1300) }
    play.answer = times(late: { at("16:35:00")..<at("16:45:00") ~= $0 ? 900 : 0 }) { trip, now in
        trip.run == last && now >= at("16:40:00")
    }
    let hidden = play.run()
    #expect(hidden.alerts == ["change_lost", "canceled"] && hidden.guide.isWayNeeded)
    // The boat is canceled too when it is time to leave. There is no moment without a loss, in which they would be sent off.
    play.answer = times(late: { _ in 0 }) { trip, now in
        now >= at("16:40:00") && trip.run == last || now >= at("16:50:00") && trip.run == boat
    }
    #expect(play.run().alerts == ["canceled", "canceled"])
}

/// The last boat is canceled, and then the bus and the one after it while the traveller waits. When the first bus is
/// reinstated, the canceled boat is the only problem left.
@Test func whatIsLeftOfThreeLosses() throws {
    let plan = try withLastBoat(try Plan(named: "mestre-rialto-4l-boat")).withBusAmongOthers
    let (bus, next) = (plan.trips[0].run, try #require(plan.journey.legs[1].ride?.alternatives[1].run))
    let boat = plan.journey.legs[3].ride?.run
    var play = try busPlay(plan) { $0.stay(20).walk(0).stay(200) }
    play.answer = { now in
        // The first boat is ten minutes late, so the next bus also makes the connection.
        let boats = plan.trips.filter { $0.run == boat }.map { $0.predicted(late: 600) } + plan.trips.filter { $0.run == last }
        var trips = [plan.trips[0].predicted(late: 0), plan.trips[0].predicted(late: 600)] + boats
        trips[1].run = next
        for index in trips.indices {
            let isCanceled =
                switch trips[index].run {
                case bus: at("16:54:40")..<at("16:55:40") ~= now
                case next: now >= at("16:55:10")
                case last: true
                default: false
                }
            if isCanceled { trips[index].state = .canceled }
        }
        return (trips, [])
    }
    let played = play.run(until: at("16:56:30"))
    #expect(played.alerts == ["canceled", "canceled", "canceled"] && played.guide.isWayNeeded && played.guide.loss == nil)
    #expect(played.guide.journey.legs[1].ride?.run == bus)
    #expect(played.guide.alert?.sentence == "Il battello 2 delle 18:22 è soppresso. Cerco un altro percorso")
    // Neither do the last news on the page say of a bus that it is canceled.
    let current = played.messages.filter { $0.message.id == "canceled" }.map { played.guide.current($0.message)?.sentence }
    #expect(current == [played.guide.alert?.sentence, nil, nil])
}

/// There is little time for the boat. That does not hide that the ride after it is canceled.
@Test func aLostRideAfterATightChange() throws {
    var plan = try withLastBoat(try Plan(named: "mestre-rialto-4l-boat"))
    plan.trips[plan.trips.count - 1].state = .canceled
    var play = Play(plan, from: at("16:35:00")) { $0.stay(1400) }
    play.answer = { [plan] _ in ([plan.trips[0].predicted(late: 300)] + plan.trips.dropFirst(), []) }
    let played = play.run()
    #expect(played.alerts == ["canceled"] && played.guide.words.title == "Serve un altro percorso")
}

/// The bus stands on its line until the last boat is gone for more than half an hour. The app must not end the guidance: the
/// alert to get off is still to come.
@Test func aVehicleThatIsLaterThanTheRest() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let track = plan.track(1)
    var play = try busPlay(plan) {
        let held = $0.stay(80).walk(0).ride(1).leaving(at: at("17:03:00")).stay(4200)
        let along = track.path.nearest(to: held.position(at: held.now)).along
        return stride(from: along, to: track.alightAlong, by: 80).reduce(held) {
            $0.walk(to: track.path.point(at: $1)!, speed: 9)
        }.stay(120)
    }
    play.every = 5
    var over: Date?
    let played = play.run { if $0.isOver { over = over ?? $0.now } }
    let nextOff = try #require(played.first("next_off"))
    #expect(nextOff.at > plan.journey.legs[4].arrival.best.instant + 1800 && over == nil)

    // A phone that lies beside the line is not followed for ever.
    play.traveller = play.traveller.leaving(at: at("17:03:00")).stay(4 * 3600)
    _ = play.run { if $0.isOver { over = over ?? $0.now } }
    #expect(over != nil)
}

/// On in the bus from one of its stops to another one, and on foot from there, as the backend finds it.
private func onTheSameBus(_ plan: Plan, from board: Int, to alight: Int) -> Journey {
    let calls = plan.trips[0].calls
    var first = plan.journey.legs[1]
    (first.from, first.to, first.arrival) = (LegEnd(calls[board].stop), LegEnd(calls[alight].stop), calls[alight].arrival)
    first.change {
        ($0.board, $0.alight) = (board, alight)
        $0.passes = calls[(board + 1)..<alight].map {
            .init(stop: $0.stop, arrival: $0.arrival.best, departure: $0.departure.best, isSkipped: false)
        }
    }
    return Journey(legs: [first, plan.journey.legs[4]])
}

/// The boat is canceled, and what they choose instead goes on in the bus. What they have heard of its stop is not said again,
/// but another stop is.
@Test func aChoiceAfterTheAlertToGetOff() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let (alight, boat) = (try #require(plan.journey.legs[1].ride).alight, try #require(plan.journey.legs[3].ride).run)
    var play = try busPlay(plan) { $0.stay(80).walk(0).ride(1).walk(4).stay(60) }
    play.answer = { now in
        (
            plan.trips.map { trip in
                var trip = trip
                if trip.run == boat, now >= at("17:02:00") { trip.state = .canceled }
                return trip
            }, []
        )
    }
    let whole = play.run()
    #expect(whole.alerts == ["leave_now", "arriving", "canceled", "next_off", "last_stop"])
    /// Chosen four seconds after an alert. The backend has them on board from the stop that the bus has left.
    func chosen(after id: String, to alight: Int) throws -> (play: Play, time: Date) {
        let time = try #require(whole.first(id)).at + 4
        var play = play
        play.find = { request in
            request.onBoard.map { [onTheSameBus(plan, from: min($0.nextStop, alight) - 1, to: alight)] } ?? []
        }
        play.taps = [(time, .choose(onTheSameBus(plan, from: alight - 1, to: alight)))]
        return (play, time)
    }
    for id in ["next_off", "last_stop"] {
        let (same, time) = try chosen(after: id, to: alight)
        #expect(same.run(until: time).guide.leg == 0 && same.run().alerts == whole.alerts)
        #expect(same.run(until: time).guide.alert?.sentence == same.run(until: time - 1).guide.alert?.sentence)
    }
    let (other, time) = try chosen(after: "next_off", to: alight - 1)
    #expect(
        other.run(until: time + 1).messages.last?.message.sentence
            == "Scendi alla prossima: \(plan.trips[0].calls[alight - 1].stop.name)")
}

@Test func aNewWayFromOnBoard() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    // Off at the third stop, and on foot from there.
    let calls = plan.trips[0].calls
    let other = onTheSameBus(plan, from: 4, to: 7)
    var play = try latePlay(plan, 420)
    play.find = { _ in [other] }
    // To unlock the phone is what one does to read the proposals.
    play.pauses = [at("17:11:00")..<at("17:11:30")]
    let played = play.run(until: at("17:12:00"))
    #expect(played.first("change_lost")!.text == "Perdi il battello 2 delle 17:22. Cerco un altro percorso")
    #expect(Set(played.searches.map(\.onBoard?.run)) == [plan.trips[0].run])
    var guide = played.guide
    #expect(guide.phase == .ride && guide.loss == nil && guide.isWayNeeded && guide.proposals == [other])
    #expect(guide.words.details.suffix(2) == ["Perdi il battello 2 delle 17:22.", "Scegli come proseguire:"])

    // The ride goes on, to another stop, and nobody is asked where they are.
    let along = guide.progress.along
    _ = guide.take(.choose(other), at: guide.now + 1)
    #expect(guide.phase == .ride && guide.leg == 0 && guide.progress.along == along)
    #expect(guide.proposals == nil && guide.question == nil)
    #expect(guide.words.title == "Scendi a \(calls[7].stop.name)")

    // It gets old. What was found stays until the new answer is there, however long that takes.
    guide = play.run(until: played.first("change_lost")!.at + 5).guide
    for _ in 1...200 { _ = guide.take(.tick, at: guide.now + 1) }
    #expect(guide.proposals == [other])
    var later = other
    later.legs[1].arrival.best.instant += 60
    _ = guide.take(.found([later], for: try #require(guide.needs.search)), at: guide.now + 1)
    #expect(guide.proposals == [later] && guide.needs.search == nil)
    // Who was reading the one before chooses this one.
    _ = guide.take(.choose(other), at: guide.now + 1)
    #expect(guide.proposals == nil && guide.journey.legs.last?.arrival == later.legs[1].arrival)

    // Who does nothing until that stop needs another way again.
    play.pauses = []
    let late = play.run(until: calls[7].arrival.best.instant + 540)
    #expect(late.guide.proposals == [])
}

/// An answer that was asked for before the ride got another stop to get off at has the times of the old one.
@Test func aLateAnswerForTheJourneyOfBefore() throws {
    let plan = withoutOtherBoats(try Plan(named: "mestre-rialto-4l-boat"))
    let boat = try #require(plan.journey.legs[3].ride).run
    var play = try busPlay(plan)
    let before = plan.trips.map { trip in
        var trip = trip.predicted(late: 60)
        if trip.run == boat { trip.state = .canceled }
        return trip
    }
    play.answer = { _ in (before, []) }
    // Off two stops earlier, and on foot from there.
    var other = plan.journey
    other.legs[1] = plan.journey.legs[1].cut(at: plan.track(1).alight - 2, of: plan.track(1))
    other.legs = [other.legs[0], other.legs[1], plan.journey.legs[4]]
    play.find = { [other] _ in [other] }
    var guide = play.run(until: at("16:51:50")).guide
    let late = play.news(for: guide.needs, of: guide, (before, []), at: guide.now)
    _ = guide.take(.choose(other), at: guide.now + 1)
    let chosen = guide.journey
    #expect(chosen.legs[1].to == other.legs[1].to)
    _ = guide.take(.news(late), at: guide.now + 1)
    #expect(guide.journey.legs[1].arrival == chosen.legs[1].arrival)
    _ = guide.take(.news(play.news(for: guide.needs, of: guide, (before, []), at: guide.now)), at: guide.now + 1)
    #expect(guide.journey.legs[1].arrival.best.instant == chosen.legs[1].arrival.best.instant + 60)
}

/// Without real-time data only the phone knows how late the bus is. The backend has it at no stop before now, so what it
/// finds from on board has the delay already.
@Test func aDelayCountsOnce() throws {
    let plan = try Plan(named: "rovereto-marco-1")
    var play = Play(plan, from: at("16:28:00")) { $0.stay(150).walk(0).ride(1, late: 240) }
    var other = Journey(legs: Array(plan.journey.legs[1...]))
    other.legs[0].departure.best.instant = at("16:46:00")
    other.legs[0].arrival.best.instant += 240
    other.legs[0].change { ride in
        for index in ride.passes.indices {
            ride.passes[index].arrival.instant += 240
            ride.passes[index].departure.instant += 240
        }
    }
    play.find = { [other] _ in [other] }
    play.taps = [(at("16:46:00"), .tap(.search)), (at("16:46:05"), .choose(other))]
    let before = play.run(until: at("16:46:04")).guide
    let after = play.run(until: at("16:46:05")).guide
    #expect(before.leg == 1 && after.leg == 0)
    #expect(abs(after.arrival(of: 0).timeIntervalSince(before.arrival(of: 1))) < 60)
}
