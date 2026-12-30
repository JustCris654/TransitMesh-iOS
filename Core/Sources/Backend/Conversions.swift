import Domain
import Foundation
import SwiftProtobuf
import os

/// The items that keep the contract. A bad one is left out and logged, so that it does not take the others away.
func kept<Item, Result>(_ items: [Item], _ convert: (Item) throws -> Result) -> [Result] {
    assert(!Thread.isMainThread, "the question is not @concurrent")
    return items.compactMap { item in
        do {
            return try convert(item)
        } catch {
            log.error("left out a \(Item.self, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}

/// As `kept`, for what the app asked. All of them bad is a failure: an empty list says that there is nothing.
func answered<Item, Result>(_ items: [Item], _ convert: (Item) throws -> Result) throws -> [Result] {
    let results = kept(items, convert)
    guard !results.isEmpty || items.isEmpty else { throw BackendError.broken("no good \(Item.self)") }
    return results
}

func required<Value>(_ value: Value?, _ name: String) throws -> Value {
    guard let value else { throw BackendError.broken("no \(name)") }
    return value
}

extension String {
    /// A field that is not set reads as an empty text.
    var orNil: String? { isEmpty ? nil : self }

    /// Where a vehicle goes. The app puts its own "per" or "verso" before it, and Alilaguna has one in its data.
    var destination: String? { (prefix(4).lowercased() == "per " ? String(dropFirst(4)) : self).orNil }

    /// Some operators write a sentence in the field of a link, which `URL` would take as a path.
    var link: URL? { URL(string: self).flatMap { $0.scheme == nil ? nil : $0 } }
}

// MARK: Network

extension Mode {
    init(_ wire: Transitmesh_V1_Mode) throws {
        switch wire {
        case .walk: self = .walk
        case .bus: self = .bus
        case .tram: self = .tram
        case .rail: self = .rail
        case .ferry: self = .ferry
        case .bicycle: self = .bicycle
        case .scooter: self = .scooter
        case .moped: self = .moped
        case .car: self = .car
        case .unspecified, .UNRECOGNIZED: throw BackendError.broken("mode \(wire.rawValue)")
        }
    }

    var wire: Transitmesh_V1_Mode {
        switch self {
        case .walk: .walk
        case .bus: .bus
        case .tram: .tram
        case .rail: .rail
        case .ferry: .ferry
        case .bicycle: .bicycle
        case .scooter: .scooter
        case .moped: .moped
        case .car: .car
        }
    }
}

extension Area {
    init(_ wire: Transitmesh_V1_BoundingBox) throws {
        let southWest = try Coordinate(lat: wire.minLat, lon: wire.minLon)
        let northEast = try Coordinate(lat: wire.maxLat, lon: wire.maxLon)
        self.init(
            south: southWest.latitude, west: southWest.longitude, north: northEast.latitude, east: northEast.longitude)
    }

    var wire: Transitmesh_V1_BoundingBox {
        .with {
            $0.minLat = south
            $0.minLon = west
            $0.maxLat = north
            $0.maxLon = east
        }
    }
}

extension Coordinate {
    var wire: Transitmesh_V1_LatLon {
        .with {
            $0.lat = latitude
            $0.lon = longitude
        }
    }
}

extension StopID {
    var wire: Transitmesh_V1_StopRef {
        .with {
            $0.feedID = feed
            $0.stopID = stop
        }
    }
}

extension Stop {
    init(_ wire: Transitmesh_V1_Stop) throws {
        self.init(
            id: StopID(feed: wire.feedID, stop: wire.stopID), name: wire.name,
            coordinate: try Coordinate(lat: wire.lat, lon: wire.lon), code: wire.code.orNil)
    }
}

extension Place {
    init(_ wire: Transitmesh_V1_StopPlace) throws {
        let stops = try wire.stops.map(Stop.init)
        guard !stops.isEmpty, wire.hasPosition else { throw BackendError.broken("place without stops or position") }
        self.init(
            name: wire.name, locality: wire.locality.orNil,
            coordinate: try Coordinate(lat: wire.position.lat, lon: wire.position.lon),
            modes: kept(wire.modes, Mode.init), stops: stops, lineCount: Int(wire.routeCount))
    }
}

extension Line {
    init(_ wire: Transitmesh_V1_Route) throws {
        self.init(
            id: LineID(feed: wire.feedID, route: wire.routeID), shortName: wire.shortName.orNil, longName: wire.longName.orNil,
            mode: try Mode(wire.mode), routeType: Int(wire.routeType), operatorName: wire.agencyName.orNil,
            color: LineColor(hex: wire.color), textColor: LineColor(hex: wire.textColor))
    }
}

extension Licence {
    init(_ wire: Transitmesh_V1_Licence) {
        let url = wire.url.link.flatMap { url in
            ["https", "http"].contains(url.scheme?.lowercased() ?? "") && url.host != nil
                && url.user == nil && url.password == nil ? url : nil
        }
        self.init(name: wire.name, url: url, attribution: wire.attribution)
    }
}

extension Coverage {
    init(_ wire: Transitmesh_V1_GetInfoResponse) throws {
        guard wire.hasBbox else { throw BackendError.broken("no area") }
        self.init(
            area: try Area(wire.bbox), timeZone: try required(TimeZone(identifier: wire.timezone), "time zone"),
            feeds: wire.feeds.map { feed in
                Feed(
                    id: feed.feedID, name: feed.name, validFrom: feed.validFrom, validTo: feed.validTo,
                    area: feed.hasBbox ? try? Area(feed.bbox) : nil, licence: feed.hasLicence ? Licence(feed.licence) : nil,
                    modes: kept(feed.modes, Mode.init))
            },
            missingFeeds: wire.unavailableFeeds, attributions: wire.attributions, ownVehicles: [Mode: Set<OwnVehicle.Use>](wire))
    }
}

// MARK: Departures

extension RunState {
    init(_ wire: Transitmesh_V1_RealtimeState) {
        switch wire {
        case .updated: self = .live
        case .canceled: self = .canceled
        case .added: self = .added
        case .unspecified, .UNRECOGNIZED: self = .timetable
        }
    }
}

extension Departure {
    init(_ wire: Transitmesh_V1_StopDeparture, stop: StopID, lines: [LineID: Line]) throws {
        self.init(
            run: RunID(feed: stop.feed, trip: wire.tripID, serviceDate: try required(wire.serviceDate.orNil, "service date")),
            stop: stop, line: try required(lines[LineID(feed: stop.feed, route: wire.routeID)], "route \(wire.routeID)"),
            headsign: wire.headsign.destination, trainNumber: wire.tripShortName.orNil,
            time: RunTime(
                best: try ServiceTime(rfc3339: wire.departure),
                scheduled: try wire.scheduledDeparture.orNil.map(ServiceTime.init(rfc3339:))),
            state: RunState(wire.realtimeState))
    }
}

extension DepartureBoard {
    init(_ wire: Transitmesh_V1_ListDeparturesResponse) throws {
        let lines = Dictionary(kept(wire.routes, Line.init).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let calls = wire.stops.flatMap { stop in
            stop.departures.map { (StopID(feed: stop.stop.feedID, stop: stop.stop.stopID), $0) }
        }
        var departures = try answered(calls) { try Departure($1, stop: $0, lines: lines) }
        var returns: [Departure.ID: Int] = [:]
        for index in departures.indices.reversed() where departures[index].time.scheduled == nil {
            let id = departures[index].id
            departures[index].returns = returns[id, default: 0]
            returns[id, default: 0] += 1
        }
        self.init(
            departures: departures,
            alerts: kept(wire.alerts, Alert.init),
            silentFeeds: wire.warnings.filter { $0.code == .graphUnavailable }.compactMap(\.feedID.orNil),
            expiredFeeds: wire.warnings.filter { $0.code == .graphOutOfRange }.compactMap(\.feedID.orNil),
            receivedAt: Date())
    }
}

extension DepartureBoard {
    init(merging boards: [DepartureBoard]) {
        func each<Item: Hashable>(_ items: [Item]) -> [Item] {
            var seen: Set<Item> = []
            return items.filter { seen.insert($0).inserted }
        }
        self.init(
            departures: boards.flatMap(\.departures).sorted { $0.time.best < $1.time.best },
            alerts: each(boards.flatMap(\.alerts)), silentFeeds: each(boards.flatMap(\.silentFeeds)),
            expiredFeeds: each(boards.flatMap(\.expiredFeeds)), receivedAt: boards.map(\.receivedAt).min() ?? Date())
    }
}

extension Alert {
    init(_ wire: Transitmesh_V1_Alert) throws {
        self.init(
            id: ID(feed: wire.feedID, alert: wire.alertID), header: wire.header, description: wire.description_p,
            url: wire.url.link, effect: Effect(wire.effect),
            startsAt: try wire.startsAt.orNil.map(ServiceTime.init(rfc3339:)),
            endsAt: try wire.endsAt.orNil.map(ServiceTime.init(rfc3339:)))
    }
}

extension Alert.Effect {
    fileprivate init(_ wire: Transitmesh_V1_Alert.Effect) {
        switch wire {
        case .noService: self = .noService
        case .reducedService: self = .reducedService
        case .significantDelays: self = .significantDelays
        case .detour: self = .detour
        case .additionalService: self = .additionalService
        case .modifiedService: self = .modifiedService
        case .stopMoved: self = .stopMoved
        case .other, .unspecified, .UNRECOGNIZED: self = .other
        }
    }
}

extension Trip {
    init(_ wire: Transitmesh_V1_GetTripResponse, run: RunID) throws {
        guard wire.hasRoute, !wire.stopTimes.isEmpty else { throw BackendError.broken("trip without route or stops") }
        self.init(
            run: run, line: try Line(wire.route), headsign: wire.trip.headsign.destination,
            calls: try wire.stopTimes.map { call in
                func time(_ best: String, scheduled: String) throws -> RunTime {
                    RunTime(
                        best: try ServiceTime(rfc3339: best), scheduled: try scheduled.orNil.map(ServiceTime.init(rfc3339:)))
                }
                return Call(
                    stop: try Stop(call.stop), arrival: try time(call.arrival, scheduled: call.scheduledArrival),
                    departure: try time(call.departure, scheduled: call.scheduledDeparture), state: RunState(call.realtimeState))
            },
            path: [Coordinate](polyline: wire.geometry.points), state: RunState(wire.realtimeState),
            alerts: kept(wire.alerts, Alert.init),
            receivedAt: Date())
        takesBicycles = wire.bicycles
    }
}

extension Vehicle {
    init(_ wire: Transitmesh_V1_VehiclePosition) throws {
        self.init(
            id: ID(feed: wire.feedID, vehicle: wire.vehicleID), label: wire.label.orNil,
            coordinate: try Coordinate(lat: wire.lat, lon: wire.lon), bearing: wire.hasBearing ? Double(wire.bearing) : nil,
            line: wire.routeID.orNil.map { LineID(feed: wire.feedID, route: $0) },
            run: wire.tripID.orNil.flatMap { trip in
                wire.serviceDate.orNil.map { RunID(feed: wire.feedID, trip: trip, serviceDate: $0) }
            },
            stop: wire.stopID.orNil.map { StopID(feed: wire.feedID, stop: $0) },
            measuredAt: try ServiceTime(rfc3339: wire.measuredAt).instant)
    }
}
