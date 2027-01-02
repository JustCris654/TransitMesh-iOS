# Architecture

This document describes how the app is built: the decisions, the alternatives and the reasons. The evidence is in [research/](research/), and the screens are described in [product.md](product.md).

## Decisions

| # | Decision | Alternatives | Why |
| --- | --- | --- | --- |
| 1 | SwiftUI with small `@Observable` models, no architecture framework | TCA, MVVM everywhere | There is one developer, and Apple's current samples use the same approach |
| 2 | One hand-written Xcode project and one local package, `Core`, with three modules | One target; one package per feature | Networking, domain rules and live guidance stay off the main actor and separate from the views, and can be tested without a simulator |
| 3 | gRPC-web over `URLSession`, with SwiftProtobuf messages | Connect-Swift, grpc-swift 2 | The smallest option: it uses the networking of the system and adds one dependency ([measured](research/api-client.md)) |
| 4 | MapKit through `MKMapView`, not the SwiftUI `Map` | SwiftUI `Map`, MapLibre Native | With the 7,041 stops of Rome, the SwiftUI `Map` loses 230 to 630 ms of every second to hitches, `MKMapView` 0 to 5 ms ([measured](research/map-engine.md)). MapLibre moves as smoothly with half the memory, but uses about four times the CPU while vehicles move on a still map. It also needs a tile provider and a style to maintain, adds 3.2 MB, and exposes nothing to VoiceOver |
| 5 | A map that is always present and a single panel: the system sheet on an iPhone in portrait, a column elsewhere | Tab bar; custom panel | Tested in a prototype: the keyboard, nested pages, a second sheet and rotation all work |
| 6 | iOS 26.0 as the minimum version | 27.0, 18.0 | It excludes about 7% of users (TelemetryDeck, US and EU, end of November 2026). Apple's own figures from June were 21% of all iPhones and 14% of those of the last four years. In exchange, there is one visual language to support instead of two. A minimum of 27.0 would exclude about 39% |
| 7 | One JSON file for favourites and recents | SwiftData, SQLite | Fifty records, no queries |
| 8 | Flow tests in the package with recorded responses, a few UI tests | Many unit tests | The project owner's rule: few tests, each covering a whole flow |

## Structure

```
TransitMesh.xcodeproj/   one short project file, rarely edited: its folders are synchronized
App/                     screens, models, map, composition root (main actor by default)
Card/                    widget extension that draws the Live Activity
CardContent/             the content of the Live Activity, a type shared by the app and the extension
UITests/                 XCTest: a few flows, with the accessibility audit
Config/App.xcconfig      committed settings; includes Config/Local.xcconfig, which git ignores
Core/Sources/Domain/     domain types and rules, Foundation only
Core/Sources/Backend/    transport, generated messages, conversion to Domain, caches
Core/Sources/Guidance/   live guidance engine: where a traveller is on a journey, and what to announce
Core/Tests/              flows against recorded responses, journeys with simulated travellers
scripts/                 generate the messages, record responses, run all checks
```

Rules between the modules:

- `Domain` imports only Foundation.
- `Guidance` depends only on `Domain`. It has no access to the clock, the sensors or the network.
- Only `Backend` knows the wire format. The generated types are `internal` or `package`, never public.
- `App` never handles an RFC 3339 string, an encoded polyline or a page token.
- `Card` imports no module of `Core` and contains no strings and no rules: it draws the text that `App` has written.
- User-facing strings live in `App`. The modules of `Core` return values and error cases.

## Concurrency

- All targets use the Swift 6 language mode. `App` is isolated to the main actor by default, `Core` is nonisolated.
- `NonisolatedNonsendingByDefault` is enabled: an `async` function runs on the actor of its caller. **Work on large data (decoding, building map features, sorting) must be `@concurrent`**, otherwise it runs on the main thread.
- A page that sorts many rows builds its content in a `@concurrent` function, from the state that its model has at that moment. If several builds overlap, the page shows only the last one requested (`PlaceModel.show`). The content holds the values to show, not the formatted strings, which are created while a row is drawn. For the 2,700 departures of one day at Roma Termini, formatting the strings took 95 ms. Building the content without them takes 3 ms.
- Search-as-you-type is a `.task(id: query)`: a new key cancels the previous task, and a response is checked for cancellation before it is shown.
- Polling is a loop in a `.task(id:)` whose id contains what is shown and whether the scene is in the foreground. The network layer has no global "stop when inactive" switch, because live guidance must continue in the background.
- The places on the map live in one `actor`, `PlaceStore`. A place is the group of stops that a traveller sees as one. The actor keeps the running task for each map cell, so two views that need the same cell share one request.

## Time

The backend sends absolute times with the UTC offset at the stop. Only the validity period of an alert has the offset of its feed. `Domain` keeps both parts (`ServiceTime`): the instant, for sorting and for the minutes left, and the offset, to write the clock time at the stop and not that of the phone. When the app itself moves a time, for example that of a walk that shifts with its ride, it uses the offset of Italy at the new instant, because the move can cross a daylight saving time (DST) transition. Every clock time on the screen goes through one function. The phone never computes service dates: `service_date` comes with the data.

A trip instance is a trip on one service date. The backend lists its departure until the vehicle leaves. If a response no longer contains a real-time trip instance that should still depart, `KnownDepartures` requests the departures of the last few minutes at its stop, because the backend keeps the last prediction for a stop that the vehicle has passed. A time in the past means that the vehicle has left. In 22 minutes of a December morning, 72 trip instances disappeared from the responses for 18 stops in Rome, Venice, Bolzano and Milan. 66 of them had left, and the second request found them all. The others had lost their real-time data, or were not in the second response either. Only those keep their last prediction for a while.

A canceled trip instance is listed until its scheduled time. If it was running late, `KnownDepartures` keeps its row at the last predicted time, marked as canceled, because people are still waiting for it. The second request only adds to a response: if it fails, the app uses the response without it.

### Rides in an open journey

What the page of an open journey shows depends on when a vehicle left a stop. Feeds drop the prediction for a stop once the vehicle has passed it, but the backend keeps the last one. The backend also never returns a time at which the vehicle cannot have reached the stop yet. When a trip instance disappears from its feed, the backend keeps its real-time data for another ten minutes. The app therefore takes the times of a response as they are, and has few rules of its own.

Those rules were measured twice on 24 December 2026: in the morning, and in the evening after corrections to the backend (version 2.11 of its contract). Each time, the rides of 66 or 67 journeys were requested every 30 seconds for 98 minutes and compared with the positions of more than 60 vehicles in Venice, South Tyrol and Rome.

| | Morning | Evening |
| --- | --- | --- |
| Real-time trip instances that fell back to the timetable and then returned to real time | 16 | 0 |
| Arrivals and departures less than a minute from the vehicle positions | 1,209 of 1,256 | 1,011 of 1,042 |
| Median error of the predictions of ACTV (Venice), 10 and 20 minutes ahead | 72 s and 117 s early | 29 s and 61 s early |
| Predictions with an error below a minute plus a third of the time that they look ahead | 19 of 20 | 3,328 of 3,457 |

- **A vehicle has left** half a minute after its departure. For a vehicle that is still to come, the backend returns no time earlier than its last position, and that position is about half a minute old when the response arrives. A bus that is still standing at the stop can therefore appear to have left 13 seconds ago. In the evening, this also happened to a bus two kilometres away, in every response for five minutes. Without the half minute, the app reported 18 of 61 trip instances as gone too early, by up to 5.7 minutes. With it, 5 were too early, by up to 3.1 minutes. Since 25 December the backend takes the remaining distance to a stop into account, so those cases should no longer occur. This has not been measured again. The cost of the rule is that a vehicle counts as still to come for about half a minute after it has left.
- **A trip instance missing from its feed** keeps its last real-time times until it is live again. After its ten minutes the backend returns the scheduled times, and the phone may have been in a pocket for longer than that. The timetable contains no delay. In the evening, the scheduled time was closer to the actual time than the last prediction in 592 of 3,747 cases, and further from it in 2,472. On average this also held for predictions that looked 40 minutes ahead. After two minutes the page shows how old the times are.

  In the morning the app still had two limits. Before the scheduled departure it kept the last times for only ten minutes, and it did not keep times that had the vehicle leaving more than two minutes early. The corrected backend no longer returns the wrong times that made those limits necessary: in the evening, two vehicles left five and seven minutes early, as predicted. For a traveller who always has the page open, the 6,913 responses give the same result without the two limits. After a period in which the phone received no updates, ten responses are closer to the actual times without them, and none is further away.
- **A canceled trip instance** that reappears with its scheduled times stays canceled for two minutes after the last response that reported the cancellation. Once it should have left, it stays canceled for good. The backend keeps a cancellation while its feed reports nothing (since 25 December; before that, for five minutes only), and withdraws it as soon as the feed withdraws it. A response without the cancellation is therefore right, except just after a server has started and has not yet received data from any feed. The two minutes cover that case, because the opposite mistake would leave somebody waiting for a bus that does not come. An added trip instance that disappears from the data keeps its last times by the same rule. No trip instance was canceled or added in the two recordings: this rule follows the contract.
- **A stop without a prediction** in a trip instance with real-time data has its scheduled time. While that time is still ahead, the app uses it: the vehicle has not left. This was the case for four trip instances in the evening, and it never made a connection look missed. Once the time has passed, nobody knows when the vehicle was at the stop. The app then shows the time without the real-time mark, and asks the traveller who should be on board. The backend keeps the predictions of passed stops: 5,626 real-time responses contained no such stop. Only a restart of the server loses them. In that case the app asks a traveller on board too, although it had known when the vehicle left.
- **A ride is over** two minutes after its arrival, predicted or scheduled, whichever is later. The time that its last prediction looked ahead is added to the two minutes, up to an hour in total. Without real-time data the margin is an hour, because the vehicle can be late and may get real-time data only then. In the evening this happened to a tram, half a minute after its scheduled arrival. Of 41 other rides, none did so later than that.
- **Alternative departures** come with the time that it takes to reach their stop. One rule decides which of them can still be caught: they must leave at least that long after the traveller sets out. The traveller sets out when the previous ride ends, or now if they have not left yet. The app uses the arrival that it knows, because the backend has only the scheduled one when the previous ride is missing from its feed.

  In a plan, the time to the stop counts from that same point. In a refresh, the backend counts it from where the traveller is by now: from the stop of the first ride of the request, or, for a traveller who is on the way to a later ride or waiting for it, only the part that is left. `JourneyNews` adds the part that is behind them. `Ride.Alternative.walkBefore` therefore has one meaning, and the values of a plan and of a refresh are never mixed. If the traveller is waiting after a ride that should have ended but can still be late, the backend searches from now. After a ride that cannot be taken it returns no alternatives, because the rest depends on what the traveller takes instead. The page does not offer them there either.
- **A connection is missed** when the traveller would be too late by a minute or more. With a smaller shortfall it is tight, and the next departure is shown beside it. While both buses are still to come, four of ten connections that fall short by less than a minute are made in the end, and a quarter of those that fall short by one or two minutes. This was so in the morning and in the evening.

Only the traveller knows whether they are on a vehicle that left at about the time when they reached the stop. `Journey.maybeMissedRide` identifies such a ride, which can also be the first one of the journey, and the transfer before it is `.unsure`. "About" means within a minute, because nearly all the times of passed stops are that accurate. If the trip instance is missing from its feed, a third of the time that its last prediction looked ahead is added. This matters after a period in which the phone received no updates. A stop that the vehicle has passed and that never had a prediction is always in doubt.

### A place as origin or destination

A `JourneyRequest` contains the coordinates of its origin and destination, and for a place also one of its stops (`originPlace`, `destinationPlace`). Each stop of that place is then itself the origin or destination. The backend looks up the present place of the stop, and falls back to the coordinates if it no longer knows the stop. Only what the traveller chose is a place. `Journey.search`, for a traveller who has missed a ride, starts at the coordinates of the stop where they are. A stop exactly there needs no walk either, and the other stops of its place get their real walk. When these searches used the place, one in seven from a pier in Venice offered first a boat that nobody could have reached on foot in time.

The response still has a walk before the first ride and after the last one, of 0 metres in 0 seconds. `Journey` keeps it, because it records when the traveller is at the stop, which is not always when the vehicle leaves. Without it, the app would never ask whether the traveller got on a vehicle that left early. `Journey.startsAtStop` and `endsAtStop` indicate that there is no walk to show. Such a journey leaves with its vehicle, even a late one, whereas a journey from an address keeps the time when the traveller left. On the map, its line ends with the ring of the stop that it uses, which for a large place can be some hundred metres from the icon. There is no pin, because it would mark a different point as the origin or destination.

### Round trips

`PlanRoundTrip` takes the usual outbound request and a minimum stay in seconds. It ranks whole outings and groups compatible returns by outbound journey. The client preserves both orders. The one-way timetable's sorting, deduplication and paging would lose the ranking. A missing method on an older server leaves the one-way search available.

`Visit` stores the choices and the reverse request with both points and both place references fixed at search time. It checks the door times as absolute instants before rounding, even across a daylight saving time transition. The reverse request carries only the vehicle used on the way out. A parked vehicle has the original parking coordinates and parking identifier. Ordinary plans can also contain trips without that vehicle, so they are checked again.

The detail and the guidance session share one `ReturnModel`. An estimate that rules out the selected return immediately hides it. With the outbound fixed, a single `Plan` search looks for new returns. It checks its answer against the latest arrival before display. The guide uses the unrounded estimate including the last walk, then the instant it entered the arrival phase. An unknown arrival suspends the search. The visit travels with the open journey and the saved guidance so restoration keeps the choice without extending background location tracking.

### Alternative departures

`Ride.Alternative` describes its times as a ride does: with `RunTime`, `Ride.State` and the moment when they were confirmed. That moment differs from the one of the ride, because alternative departures are requested only while they are on the screen. The contract covers only departures of the same feed between the same two places, so no conclusion from them holds for all operators. For this reason `Journey.arrival(with:insteadOfRideAt:)` returns no arrival when a missed connection costs more than half an hour: the arrival could be wrong by as much as it is late.

`Journey.taking` replaces a ride with an alternative and uses the times of its trip (`GetTrip`). The two positions in the trip must still refer to the stops of the alternative. If a new timetable has moved them, the trip instance counts as not found, and the next response has the new positions.

For each alternative, the backend states whether it keeps the connections. That statement is about the next ride as it was in the request, and becomes outdated when the times of that ride change or another one takes its place. The app therefore works out the result each time it is needed, from current predictions and with the rule of the backend: a minute for the transfer (`Journey.keepsConnections`). On 25 December 2026 the two agreed on all 290 departures before a next ride, in the recordings and in 22 plans and 13 refreshes from a server. The statement of the backend counts only for the last ride, where it is about the latest arrival that was requested. When the next ride leaves from another stop, the alternatives of the ride before it get the walk to that stop. An alternative that ends at a stop from which that walk is not known is removed until the next response.

A response without any alternatives means that none runs any more, so the app removes those that it knew. There are exceptions:

- The backend searches only until two hours after the last ride for which it looks for alternatives. It does not search for a ride that follows one that cannot be taken, or one that its feed does not know. The app keeps what the plan knows beyond that (`Journey.forgetAlternatives`).
- The backend returns no alternatives for the ride that the traveller is already on. `JourneyNews.rideUnderWay` identifies that ride, so live guidance keeps its known alternatives and can offer the next departure immediately if the traveller answers "Sono ancora alla fermata" (I am still at the stop). Live guidance is stricter with a canceled ride. When a response contains no alternative departures for it, for example because the feed of the preceding ride is unavailable, the engine discards the alternatives from the plan and searches for another journey. On a suspended line it would otherwise announce each of them as the next departure, and then as canceled.
- If the response contains alternatives but none can be read, the app removes nothing.

From another stop of the place, the walks of the plan are not the right ones, and the app must not estimate a walk: in Venice a straight line goes through houses and over water. The contract gives the duration of the walks before and after the ride, which decides what is offered, but not their path. The app therefore requests each walk with a `Plan` that excludes public transport. This takes the server 2 to 7 ms and returns the path, the steps and the duration that the backend has used. If that duration differs from the one that was offered, it is the one that counts. If the request fails, the app does not take the departure, and its row shows why.

A refresh includes the destination. Otherwise the walk after the last ride would go by way of the stop of the present ride, and the row of the alternative would show a later arrival than the journey has with it. If a refresh arrives while the walk is being requested, the app applies it to the new journey too before the page shows it. The new journey was made from the one before the refresh, so a cancellation would otherwise be lost until the next refresh. Between the stops of a place that is the origin or destination of the journey, there is no walk to request.

The new walk starts where the traveller is, as far as the app knows: here as everywhere, it assumes that a traveller with an open journey follows it. Before the time to leave, or to get off the previous ride, the new walk replaces the walk of the plan. After that, the walk of the plan stays, and the new one continues from the stop where it ends, as the backend counts it in a refresh. In that case the new walk starts when the traveller makes the choice (`Leg.notBefore`), because they may have been waiting at the stop for a long time. Without that time, every refresh would move the walk back to the end of the one before it, and a departure that nobody can catch would look safe. If travellers change their mind before they reach the new stop, the app treats them as if they had not moved.

### The traveller's own vehicle

A leg on the traveller's own bicycle, kick scooter or car has its own kind (`Leg.Kind.own`), next to those for walks, rides and shared vehicles, so that each `switch` had to define what it means there. It never counts as walking, not even where the vehicle is pushed, and it is not a transfer. `Journey.use` records what the journey does with the vehicle. The refresh names that one use, because the time to reach an alternative departure is the time with the vehicle. The use is also part of `Journey.ID`: a journey on which the traveller takes a bicycle on board has the same rides as one without a bicycle.

With `onBoard`, a leg on the bicycle can stand between two rides. It is part of the transfer, as a walk is, and moves with the rides and to their platforms. The backend has no request for such a leg alone: `Plan` returns walks. An alternative departure from or to another platform of the station therefore keeps the existing leg, with the duration that the backend gives for it. An alternative from another station cannot be taken directly, only searched for (`Journey.canTake`). Until the previous ride ends, that search starts where the ride ends, because the other station can be closer to that point than to the present station.

The journeys for each use come in addition to the others, up to five of each kind, and the backend searches for each kind separately. It may return five metros within half an hour, and five trains that carry a bicycle within two hours. A response is therefore complete only up to the point where the first kind ends (`JourneyPlan.End`). The list shows the journeys up to that point, and "Prima" (earlier) and "Dopo" (later) continue from there. Journeys beyond that point are kept until the list reaches them, so no journey is ever missing between two rows without an indication. Of 18 lists tested between nine pairs of places, two had to leave out a whole kind before the first tap (25 December 2026).

`Coverage.ownVehicles` lists the vehicles and uses that the server supports. `FeedNames.possible` removes from the options what the server cannot do, and an app that is older than its server ignores a use that it does not know. The choice of the traveller stays saved, but is not used while the server does not support it.

The app knows from three sources where the vehicle is, and `JourneysModel.wanted` puts the result into the search. The location of the vehicle leaves the phone only in such a search and in the refreshes of a journey that uses the vehicle.

| Where it is | How the app knows |
| --- | --- |
| Parked, and remembered | `SavedPlaces.parked`, one vehicle at a time. It contains the time when the vehicle was parked, and counts only for searches after that time |
| Behind the traveller, at a parking place of this journey or at home | `Route.isWithoutVehicle`, for a search that starts on the way (`Journey.search`). The search does without the vehicle: the backend always answers `parked_at` with the routes back to it, even if they are slower, and nobody on the way into town drives back out |
| With the traveller | Nothing says otherwise, or the vehicle is on board |

A parked vehicle cannot be taken on a ride: `OwnVehicle.left` removes that use, which the server would reject.

Pages saved by an older version of the app contain only the three older cases of `Leg.Kind`. They are read as before, and everything new in the saved types is optional.

## Backend client

- There is one type, `BackendClient`, with one function for each thing that the app needs ("departures of these stops", "places in this area"), not one for each call of the API. When the backend gets a better call, only the implementation changes.
- When the app needs something that the API does not have, we ask for it in the backend project instead of working around it. `ListPlacesInBbox`, `GetPlaces` and `ListDepartures` were added this way: the stop page of Venezia Mestre used to take 11 calls and 206 kB, and now takes one call of about 7 kB.
- Errors are one enum: outside coverage, date out of range, starting, no network, invalid response, not supported by this server, and so on. A canceled call throws `CancellationError`, which is never shown as an error.
- Timeouts are 10 s without receiving a byte, 20 s for a plan, and 30 s for a whole attempt. There is one retry, only after a lost connection. It is safe because every call can be repeated.
- Every call requests gzip.
- The server address comes from the developer settings, or else from `Info.plist`, which takes it from the xcconfig. Changing it creates a new client and empties the caches. Plain `http` works only for addresses on the local network (`NSAllowsLocalNetworking`): iOS itself refuses the others.
- An invalid item in a list, such as a stop without a position, is omitted and logged. If all items are invalid, the response counts as a failure, never as an empty list.
- The map caches places on disk by cell (see [Map](#map)). The file of a cell has one line with the version and the server, followed by the protobuf message as received: reading 1,400 places takes 1.5 ms (JSON 10 ms, binary property list 17 ms). A file from another server is unusable. A place belongs to the cell that contains its coordinates. The requested box is slightly wider than the cell, so that a place on a border is neither lost nor duplicated.

### Server load

The core service of the backend has no limit on parallel searches. The app therefore never plans a journey while someone is typing, cancels requests whose result nobody needs any more, waits for the map to stop before it requests an area, and does not request an area again while its data is current.

## Map

Only one folder, `App/Map`, imports MapKit for drawing. The rest of the app describes places, vehicles, lines and the camera with our own types, so that the map engine can be replaced.

| Zoom (512 px tiles) | What we show | How |
| --- | --- | --- |
| under 11 | Stations and the places with the most lines, as small dots | The first page of results for the visible area, drawn in the overlay. Until it arrives, the most important places of the cells that are on the phone |
| 11 to 13 | All places, as dots of 1 to 2 pt | One overlay for all dots, drawn by MapKit off the main thread |
| 13 to 15 | Dots of 3 to 4.5 pt with a border. A tap selects the nearest one within 22 pt | The same overlay. Our own index finds the place |
| from 15 | Icon for the mode of transport, name, selection, VoiceOver | One view for each place in the visible area and a margin of 25% on each side |

- **Loading.** Places are loaded in fixed cells (tiles of zoom 11), 250 ms after the map stops, with at most 4 requests at a time. A cell comes from memory, or else from disk, or else from the backend. A cell older than 7 days is shown at once and requested again. Moving within known cells sends no request. A cell that was loaded while the server ran without one of its feeds also counts as old: it is shown at once and requested again, because the gap would otherwise last a week.
- **Real-time vehicles.** They appear from zoom 12, and only in the visible area. Between two responses the app computes their position (`VehicleMotion`), along the route geometry of the trip instance if it is known. For a ride of a journey, it uses the geometry only once the vehicle has left the boarding stop: 13 of 45 lines in Rome end where they start, so a vehicle that is still on its way there could appear beyond the stop. Where the line uses a road in both directions, the vehicle is placed in the direction that continues from its last position.

  The position is set 10 times a second, never with one long animation, which was up to 31 pt off after the map had moved. A step of less than a third of a point is skipped. At zoom 12 this applies to most steps. Each step adds at most 40 new views, because adding 370 at once blocked the main thread for 44 ms. With "Reduce motion", vehicles jump to their new position.
- **Many vehicles.** What changes only with a response, namely the list and the size of the badges, is not computed again in each step. The annotation notifies MapKit of a new coordinate by hand, because Foundation uses an `NSInvocation` for a struct. A marker consists of two layers and no image views, and its size is set on its layer. If the `bounds` of one view change, MapKit lays out all of its views again, and one response turns hundreds of dots into arrows. As a result, MapKit no longer aligns the marker to whole pixels, so all sizes are an even number of pixels. We tried and rejected two further optimizations: a second list with unsafe access, and badges drawn from cached parts. With 1,000 vehicles they save another 0.3 ms per step and 3 ms per response, for ten times the code.
- **Layers.** `LayerLoader` requests the visible area and a quarter more on each side, 250 ms after the map stops. It requests them again after 30 s (vehicles) or 60 s (shared vehicles), as long as somebody can see the map: not under a panel at full height, and not while live guidance keeps the app awake with the screen off. In that second case the places are not requested either. The response for Rome is 22 kB at zoom 12 and 5 kB at zoom 14. A vehicle has only the id of its line, so the app requests the names of all the lines of its feed once per launch (435 lines for Rome: 5 kB).
- **Lines of a journey.** All the casings are drawn first, then the colours. Walks are dotted, and legs on the traveller's own vehicle are dashed. The dots of the places fade while a journey is open.
- **Base map.** The style is muted, without Apple's own stops and shops: only hospitals, museums, parks, universities and airports remain. In light mode a polygon over the whole world (`MapWarmth`) makes it warmer. It is a polygon because MapKit draws it together with the map. The tiles of an `MKOverlayRenderer` of our own cost the same but come later: while the map moved, 51 of 699 recorded frames had a bright blue strip at the edge, and none of 739 with the polygon.
- **Panel.** The height of the panel becomes part of the layout margins of the map, so that the logo and "Legal" stay visible, as the licence requires.
- **Missing places.** The model reports whether places in the visible area are still loading or could not be loaded, always for what is in view now. A short message over the map says so, with "Riprova" (retry), because an empty map would suggest that there are no stops.
- **Location of the traveller.** MapKit follows the traveller, but at a zoom of its own, about 14, even if the map was closer. A limit on the camera distance keeps the present zoom until the traveller changes it with two fingers. The accuracy circle of an imprecise location (approximate location, or in the metro) must fit within that limit. MapKit always shows the whole circle, and if that puts the camera beyond the limit, the next touch throws it to a pole or turns the map black. While the phone rotates, the map stops following and starts again afterwards, because a limit that is set during the rotation locks the zoom. A map that follows never comes to rest, so it requests places while it moves.
- **The walking view** (`MapFocus.Sight.ahead`) looks at the traveller from behind, 330 m away and tilted by 45 degrees. MapKit's own following cannot do this: it turns with the compass and has a zoom of its own. So `userTrackingMode` is off, and `MapCamera` moves the camera itself with each position, for one second at a constant speed. What we measured in iOS 27:
  - The camera tilts and turns also while `isPitchEnabled` and `isRotateEnabled` are off. These two only concern the fingers, so they stay off. `setVisibleMapRect` makes the map flat again, with north at the top.
  - The move is one small step for each frame, and not an animation of MapKit. Such an animation goes on under a finger and hides the movement of the finger. Whatever ends it, a new camera or the end of its `UIViewPropertyAnimator`, either has no effect or ends the gesture too. With our steps, a finger on the map only has to stop the next one (`HoldRecognizer`). The map goes on half a second after the last finger has left it, because some gestures of MapKit still zoom then. If the distance has changed in the meantime, it is the new one. A map that has been moved away from the traveller keeps no distance: the location button brings back the one from before.
  - MapKit moves the blue dot by itself within about a second. With a position every second, it stays within about 10 pt of its place on the screen. When positions come less often, MapKit moves it most of the way at once, also on a map that stands still, and the map catches up within the second.
  - `map.camera` changes with the map, so a view that is to be shown again must be a copy.
  - On a simulator, a walk takes 20% of a core of the Mac, and 7% with the flat map before. Our steps are about 3 points of that. The rest is MapKit, which draws the tilted map again for each frame in which its blue dot moves, also when the camera stands still. Half as many steps save nothing. While nobody moves, it takes nothing.
  - Close to the ground MapKit accepts the 45 degrees. From far away it reduces the tilt.

  The top margin of the map grows by half of the free height, which puts the traveller at three quarters of it. The area that counts as visible does not change with it. Every other target of the camera restores the margins and a flat map, and a tilted map is never saved for the next launch.

### Addresses

Stops come from our backend. Addresses come from a self-hosted [Pelias](https://pelias.io) server, set in the configuration. The one used in development has open data for the whole of Italy and also serves the web app (decision of the project owner, December 2026).

- It is a second server with its own address in the configuration. When it does not respond, the search for stops works as if the address server did not exist.
- Its data is open, so an address can be saved with its position and shown on any map. Its attributions are listed with the other data sources.
- `reverse` gives a name to a point chosen on the map.

**Not chosen:** Apple's search. It is free, but its licence (quoted in the research) allows the results only on Apple's map and forbids storing their coordinates, so "Casa" (home) could not have been an address. The web app could not have used it either.

## Navigation

`Router` holds the navigation path, the height of the panel and the models of the open pages, because rotating the phone creates all the views again. Only the page on top decides what the map shows (`showsOnMap`).

The path is saved in UserDefaults and restored within an hour, because later the traveller is somewhere else. A path with an open journey is restored from an hour before the departure to an hour after the last arrival, because iOS also terminates the app in the middle of a long ride. The journey is saved as it stands, with the departures that the traveller has chosen since opening it. We tried `SceneStorage`, but its content is lost when the system terminates the app. `Page` is a `Codable` enum with identifiers, so that a path can be saved, restored, and built from a URL, a notification or a Live Activity.

**One window.** Two stops side by side on an iPad would be natural, but the open pages, the map area and the panel height for journeys are one key each in UserDefaults, and two windows would overwrite each other. There is therefore one `Router`. `App` keeps it, because Command-F needs it.

**Nothing is presented from `RootView` or from the map.** The sheet is always presented, and a view can present only one thing: an alert presented from there dismisses the sheet, which never comes back. When a button over the map needs to show a message, the panel presents it (`explainsPosition`). A popover of the column must stay a popover in a narrow window (`presentationCompactAdaptation(.popover)`). When it turned into a sheet, the panel did not appear, and only the map was left.

**The ground belongs to the page.** `PanelList` sets it with `containerBackground(for: .navigation)`, which covers the panel up to its edges and moves with the page, also under a finger that swipes back. `PanelList` also joins neighbouring rows into blocks: each row says its ground with `rowGround`, a container value, and the list reads it from the neighbours without creating the rows that it does not show. The list does not see a value set inside an `id`, so `rowGround` is the last modifier of a row.

**The place in a list is not observed.** `ScrollMemory` is a class whose values change with each row that scrolls by. When it was an observed value, each of those rows created the whole page again.

The prototype taught us the following:

- The app keeps the camera of the map itself, because MapKit fits its region again when its container changes.
- A second after such a change the app fits the camera once more, because during the layout MapKit still uses the previous margins.
- The map follows the traveller again only when that move has ended. Otherwise MapKit stops following.
- The title style is set on every page.

## Data stored on the phone

| What | Where | Limit |
| --- | --- | --- |
| Favourites, Casa (home), Lavoro (work), recents, where the traveller's own vehicle is parked | JSON in Application Support, with a version | 50 recents, deleted by the traveller. The vehicle until they say that they have it again |
| Places by cell | Files in Caches | 7 days, then requested again; shown at once even when old |
| Last departures of the favourite stops, for the home page and for the page of each stop | Files in Caches | Shown with their age |
| The journey followed by live guidance, and where the traveller is on it | `guidance.json` in Application Support | From "Avvia" (start) to the end |
| The round-trip page with the actual arrival and remaining choices, without the position history | `return.json` in Application Support | Saved on arrival, removed on starting the return, starting another round trip, changing server or next checking after an hour past the return arrival |
| Recordings of guided journeys, only if the traveller switches them on | `tracks` in Application Support, excluded from backups | Until the traveller deletes them |
| Open pages, with the journey as it stands | UserDefaults | An hour, or from an hour before the journey to an hour after it |
| Map area, and whether the map follows the traveller | UserDefaults | The area an hour |
| Server address, search options | UserDefaults | |

A favourite stop is stored with its `feed_id`, `stop_id`, name and position. The main stop of a place can change with a new timetable, so the app asks the backend which place contains that stop now. It does so once an hour, and at each refresh while the server runs without the feed of the stop. The stop page also asks this before it says that there are no departures, because its place can come from the phone and be a week old.

## Live guidance

Live guidance accompanies a traveller through a journey: when to leave, board, get off and transfer. The `Guidance` module of `Core` is the engine, `App/Guidance` feeds it, and `App/Screens/Guidance` shows it. It works while the phone is locked, announces what cannot wait with notifications, and shows the rest in a Live Activity (target `Card`).

### The engine

`Guide`, called the guide below, is a value: the journey, and where the traveller is on it. `take(event, at: time)` changes it and returns the messages to give. The same events therefore always produce the same guidance, including the events of a recorded journey. The engine is a port of the one in the web app (`web/src/guidance`, December 2026), with the same thresholds and the same order of decisions. Every threshold is in `Settings.swift` with its reason.

- **Inputs:** a position, the clock every second, the refreshed state of the rides, the route geometry of a trip, the journeys that a search found, and a tap.
- **Outputs:** `messages`, given once; `screen`, with one instruction at any moment; `notes`; the traveller on the map; and `needs`, which says which rides to request from the backend, how often, and what to search for. All of them are values, and the app writes the sentences. `screen` and `needs` change only when the displayed content or the required requests change, not every second. On board that is about ten times an hour, so a Live Activity and a loop can follow them.
- **Levels.** Each message is audible, haptic or silent. When a ride is given up and nothing takes its place, the message is audible, because the journey cannot continue. `alert` is the last audible message that is still true, for the lock screen, with the times that the instruction has now (`current`).

  A ride that was given up is identified by its trip instance and keeps its own time. The next one is whichever ride has its place in the journey by now. When the ride can be taken again, neither the lock screen nor the latest message on the page says any more that it was given up. This also holds when no `restored` message is sent because another ride is still impossible. The phase alone does not tell whether an alert is still true: on a ride of one stop, the alert to get off comes before it is certain that the traveller is on board. An alert that was wrong is given again when it is due.
- **The way ahead.** `courseAhead` is the direction to go on foot. On the path it is that of the next 15 m, counted from the furthest point reached. The positions of a traveller who waits at a corner go back and forth, and counted from the present one the direction would turn with them again and again. From the furthest point it changes at most a little early, to the next street. A traveller who goes back past a corner keeps the direction of the street after it. Off the path it is the direction walked over the last 40 s, from the mean of the positions in the first third of that time to the mean of those in the last third, and only when the two are further apart than the errors of the positions explain. That distance is never more than 25 m, which even a slow walker covers in that time. Otherwise the direction would stay wrong for a whole walk with a phone that always reports a large error. Changes of less than 10 degrees are ignored, because the whole map would sway. The marker on the map compares two single positions over 15 s, but those of a traveller who stands still off the path can drift far enough to look like movement. The direction walked counts only when all positions of the last third are off the path: at its edge they are now on it and now off it, and the map would swing between the two directions. In simulations of a traveller who stands off the path, the map turned in 1 of 200 pauses of 5 minutes with the typical error in a town (5 m), and in 44 with 8 m. After a real turn the new direction is known in about 25 to 30 s. A slow walker (0.8 m/s) can need up to a minute, or a minute and a half when the phone reports a large error. Without a signal the direction never changes.
- **Timing** follows the current prediction of the departure. A change of less than three minutes is not announced. "Parti ora" (leave now) and "sta arrivando" (arriving) are nevertheless withdrawn when the new prediction leaves more than a minute, because predictions go back and forth by half a minute. They sound again when it is time, unless they were premature for less than a minute.
- **Minutes** until an event are rounded down, as on the stop page: with 100 seconds left, the app shows one minute. The duration of a walk or a transfer is rounded to the nearest minute.
- **One source of truth for the rides.** Their times, states and alternatives are those of `Journey.updated(with:)`, as on the page of an open journey. The engine adds what only it knows: the delay of the vehicle that the traveller is on, measured from the positions. If a train continues as another ride, the delay carries over when that ride has only scheduled times. The engine also knows which rides are left and when the traveller is at the stop. `BackendClient.news` has a variant that takes both from the engine.
- **The timetable alone does not remove a vehicle.** Five minutes after the time of a ride, the next departure takes its place. The earlier vehicle can still come, and a traveller who boards it is followed. If there is no next departure, the traveller keeps waiting while the engine searches for other journeys. Only a vehicle seen beyond the stop, a cancellation, or a walk that is too long ends the wait.

  A traveller can join this wait up to twenty minutes after the time of the ride. Anyone who reaches the stop later needs another journey. So does a traveller who had been told on board the previous ride that they would miss this one, and who arrives more than a minute after its time. A departure more than two hours later is not the next one: after the last bus of the evening, it is the first one of the following day. Messages that are normally given once are given again for a ride that was given up and that the traveller waits for after all.
- **A cancellation can be withdrawn.** When the ride runs again, or calls at the stop again, and the traveller can still be there, the engine treats the ride as possible again and leads the traveller to it. The message is `restored`, as loud as the bad news, because the traveller may have walked away. One response is enough, as for the cancellation, and a second cancellation is announced again. If it is too late for the ride, only the reason of `alert` changes. A ride that was replaced by the next departure comes back only at the stop, where the backend lists it among the alternatives, because the app no longer requests it by itself. It must have real-time data, because a server that has just started knows of no cancellation.
- **A missed connection can be withdrawn too.** A later ride counts as missed when two responses leave the traveller more than three minutes short of it. In the last ten minutes before they get off, any shortfall is enough. The second response counts only ten seconds after the first, because in case of doubt the app immediately requests the alternatives too, and that response has the same data. The ride counts as missed only for as long as those times stand. When there is enough time again, the engine sends `restored`. On board, the arrival time fluctuates with each position, so the connection is restored only with at least three minutes to spare. With less, the next stop shows whether the traveller is in time after all. The three minutes can come from new predictions or from a different vehicle, for example a late bus that arrives after the next one had taken its place. Each response with new times also measures the delay again from the last position. Otherwise the delay against the previous times would shift the arrival until the next position. A ride for which the traveller was too late also comes back, if it leaves at least three minutes later than announced and they can be there.
- **Two responses about the same ride.** One response can be wrong. The engine therefore needs two before it treats a later ride as canceled or missed, or a stop as skipped while the traveller is on board. Both must contain something new about the ride that the change comes from: the backend also responds when it has nothing about one of the rides, and what it then says about the others confirms nothing.

  A shortfall for a connection depends on two rides, often from two feeds. The engine records by how much the last response has moved each ride, even if enough time is left, because close to the transfer, or with a late bus, the same shift can leave too little. A shift that was reported only once does not count: the connection counts as missed only if there is too little time even without that shift. A tight connection follows the same rule. Its limit is five minutes if only the backend marks it as tight, because the next departure arrives much later, and one minute otherwise. For the vehicle that the traveller is on, the position serves as the second response, once it has measured the delay after the first one.
- **Two rides that are no longer possible.** When one of them can be taken again, this changes nothing for the other. The same response also says that the other one is impossible, so that counts at once, without a second response: its reason goes into `alert`, it is audible if it has not been announced yet, and the proposed journeys stay. `restored` is sent only when all the remaining rides are possible again.
- **A different alighting stop.** When two responses report that the vehicle skips the traveller's alighting stop, the ride ends at the last stop before it, or at the first one after it, with an alert and a search from the vehicle. A traveller who got off after their stop is guided on foot from where they are, up to two kilometres. From farther away, another journey is needed.
- **Proposed journeys.** The engine proposes up to three. It does so when the traveller cannot continue as planned. It also does so after the next departure has taken the place of a ride, if a journey is five minutes faster than the rest of the present one.

  A proposal disappears when nobody could be at its first stop in time any more, by the same rule that marks a planned ride as missed. It also disappears when the vehicle that the traveller is on is too close to the stop where they would get off, or when it is no longer faster. The stop that the instruction names to a traveller who has passed their own is never too close. When the last proposal disappears and one is needed, the engine searches again from where the traveller is. It also searches again after 90 seconds, before the times of the proposals are too old to count as real-time: `needs.rides` contains only the rides of the present journey, so a cancellation in a proposal would go unnoticed. The proposals stay until the response arrives. None of them uses a shared vehicle or the traveller's own.
- **A choice on board.** When the chosen journey continues in the vehicle that the traveller is on, the ride has another position among the legs. What was announced about the alighting stop carries over, by trip instance and stop, so the same stop is not announced again, and a different one is. Everything else that was announced belonged to the previous journey.
- **A later ride becomes impossible before departure.** On board and at the stop, the present ride continues while a later one is no longer possible, and the instruction says both. A traveller who has not left yet has nothing to continue with. For them `isLost` is true, as it is after a `loss`, when the journey cannot continue from where the traveller is. The instruction is then that another journey is needed, and `leaveNow` waits until the ride can be taken again. A tight connection does not hide that a ride after it is no longer possible.
- **Off the plan and back.** A traveller who boarded another vehicle, such as the bus in the opposite direction, was never seen on board the planned ride, and that ride still leaves from its stop. "Sono sceso" (I got off) leads them back there, if the distance can be walked. Once they are at that stop, the journey can continue. The same applies at the stop of the next ride to a traveller who got off too early.
- **An answer applies from now on.** What was measured before the tap on "Sono sceso", or before the traveller chose a location on foot, does not count against the answer: a boat that has just stopped was moving fast until then. If the traveller taps "Sono sceso" before the right stop, only a vehicle that carries them another 80 m along the line, faster than anybody walks, reverses it. After a tap by mistake, that takes some seconds on a bus and up to a minute on a boat.
- **The app was suspended.** After 20 seconds without an event, the engine takes nothing for granted. It first locates the traveller again, with what it knew before: the delay of the vehicle, since when they had been waiting or walking, and how far they had got. If they are on the same vehicle, the ride continues. What was announced belongs to the ride and its stop, not to the moment when the engine located the traveller, so no alert sounds twice and the one for the last stop still comes. If they are where they were, or on the way to the stop, a missed ride is still missed. If two locations are equally likely, the engine asks. Events must therefore keep coming while live guidance runs, even when nobody moves.
- **No signal.** On board, the engine continues by the clock, and the alert to get off says that it is not certain. Underground, nothing shows that the traveller has boarded. A minute after the departure of a train without a number, the engine therefore assumes that a traveller who had the time to be there is on board, by the clock, from one line to the next. A traveller who comes later is assumed to take the next departure in the same way, even if it is too late for the connection after it.

  A position is needed only before the first ride: the engine does not assume that a traveller is on a train if it has not seen them on the way to it, or if all the coarse positions of a minute are away from its line. After a ride, the walk counts from where it starts, not from a position that is kilometres back, and not from the end of a pause. "Sono a bordo" (I am on board) means that the vehicle left between the last moment at the stop and now, at its own time if that lies between the two. A train that the traveller took earlier is therefore followed too. The first position after 30 seconds without one is treated as after a pause, if it fits only a location after the ride.
- **Bad positions.** Positions older than 10 seconds or coarser than 100 m do not count, except that coarse ones can show that the traveller is not on an underground train, as described above. An audible message requires the speed of a vehicle after the error of the positions is subtracted, and good positions can withdraw it. Three positions in a row on another part of the line move the vehicle there.
- **No response.** The engine is not told about a search that fails: after a minute it requests a new one, from where the traveller is then. The refreshed state of the rides can be missing for a long time, and a note says how old the times are.
- **Saved state.** The state can be saved at any moment as JSON with a version: 20 to 500 kB, in at most 5 ms on a Mac. The session saves it at each step of the journey, with each alert and at least every ten seconds, because a state older than 20 seconds counts as a pause when the app starts again. Live guidance from more than 12 hours ago is not resumed.
- **Start.** `Guide.opens` returns the earliest time to start: an hour before the departure.
- **End.** `isOver` is true on arrival, or half an hour after the expected time of arrival. The expected time is counted from where the traveller is, because on a late train the last bus of the plan can be long gone. Live guidance never ends more than two and a half hours after the best known times, because a phone at home beside the line looks like a stationary train. After that the engine needs nothing more, above all no positions.
- **A journey with a shared vehicle** has no live guidance.

The engine is tested with the simulated travellers of the web app, with the same position errors, on the same five plans. We also compared the two engines second by second on 1,032 simulated journeys, with pauses, lost signals, delays, cancellations and wrong taps: 5 million events, with the web app as it was on 24 December 2026.

- The rows of the table below from "Hai passato la tua fermata" (you have passed your stop) onwards were corrected in this app at a later point. Before that, a copy of the web engine that included the rows above it gave identical results, to the millimetre, on 1,006 journeys. The remaining differences were explained.
- Now four of five journeys give the same messages at the same time, and the others give something else, or at another time. This leaves out the message about a changed arrival, which the web engine does not have. It occurs in every fourth journey, and with it three of five give the same messages. As many travellers arrive as before.
- With random errors on each journey (late and duplicate events, clocks that jump, impossible positions, skipped stops, taps at any moment, a restart every 200 events), the engine never stops, and a saved state continues exactly as one that was not saved.

| Situation | Web app | This app | Why |
| --- | --- | --- | --- |
| A path that goes back over itself, as at a pier | Rounding decides the position on it, and the second corner is often not announced | The first position that is not behind the traveller | Nobody turns back |
| Another journey is chosen on a late vehicle | Its delay counts twice until the next response | It counts once | The delay is already included in the journey that the backend finds |
| Another journey is chosen while the state of the rides is being refreshed | The response gives its times to the new journey, even those of a different alighting stop | They are used only for a ride with the same two stops | The last time in a response is that of the stop where the ride ends |
| Another journey is chosen on board after the alert to get off, with the same stop | The alert sounds again | It does not | The record of what was announced identified the ride by its position in the journey |
| "Sono sceso" (I got off) is tapped a moment after the engine has detected it | The walk that has just begun is skipped | No effect | The guide already has them off the vehicle |
| The real-time data of a ride ends after its departure | Scheduled times, after two minutes | The last known times | As on the page of the journey |
| A pause between an alert that came one stop early and the last stop | "Scendi alla prossima" (get off at the next stop) no longer comes. After the stop, "Hai passato la tua fermata" sounds again | The first comes, and the second sounds once | The record belonged to the phase, and a pause starts a new one |
| No position for a while, with the app awake | Not handled: "Non prendi il..." (you will not catch the...) for a traveller who comes out of the underground | As after a pause, when the ride seems to be over | A web page in a pocket is suspended and then locates the traveller again. This app is meant to stay awake |
| A railway that its feed draws with only a few points | Nobody is ever far from it: after a pause, a traveller waiting for a late bus can be placed on the train to come | Half of the distance to its nearest stop does not count, the rest does | The real line is no farther away than that |
| The clock of the phone jumps ahead | Continues | As after a pause | The events are the only clock that the engine has |
| A vehicle of a line whose full geometry is not known yet | Looked for on the part from the traveller's stop: a vehicle on its way there can count as gone | Ignored until the full line is available | A line can end where it starts |
| "Hai passato la tua fermata" from bad positions | 9 of 34 are wrong, and 6 of them stay until the end | 3 of 28, all withdrawn within a minute and a half. None of the correct ones is missing | A false urgent sound is worse than none |
| One position with an error of 95 m, on a part of the line a kilometre ahead | The right road counts as off the route for minutes, and the alert to get off is not given again | Located again after three positions, and what was announced about the stop is forgotten | One position can always be wrong |
| The clock of the phone is set back | No position counts until the clock is where it was | No recorded time is later than now | As for a clock that jumps ahead |
| No signal from the stairs of the underground on | Still on foot, and no alert to get off | On board by the clock, or on the next train for a traveller who comes late | For an iPhone in a pocket, every journey by metro is like this |
| "Sono sceso" between two underground lines | The walk counts from the last position, before the first ride, and is kilometres long | The planned walk, from now | Nobody has seen the traveller since then |
| "Sono a bordo" (I am on board) without a signal | The minutes that the traveller has waited become a negative delay of the vehicle | The vehicle left between the last moment at the stop and now | The alert to get off came too early by that amount |
| The last bus is five minutes late, and no data says so | "Risulta passato" (it seems to have gone), and another journey is needed | The traveller keeps waiting | It is on its way, and there is no other |
| A traveller walks 200 m down the road of a bus that has left, and sits down there | "Sei a bordo?" (are you on board?) every five minutes | Asked once, then the next departure | Within a minute, a bus in a traffic jam still moves forward, but somebody who stands still does not |
| The vehicle that the traveller is on skips their stop | Nothing, and "Scendi alla prossima" for a stop that is not served | An alert with a different stop | Only the engine knows that they are on board |
| The bus in the opposite direction, then "Sono sceso" | Counts as off at the right stop: nine kilometres on foot | Back to the stop, for the next departure | Nobody saw the traveller on board the planned ride |
| The last bus of the evening is missed | The first one of the next day takes its place, silently | A search for another journey, with an audible message | Nobody waits eleven hours at a stop |
| The traveller gets off after a stop that was passed | "Sei sceso prima della tua fermata?" (did you get off before your stop?) until the end | On foot from there, and "Sei arrivato" (you have arrived) | They did what the alert said |
| A late train, while the last ride of the plan has been gone for half an hour | It requests nothing any more | It continues until the train arrives | The app would otherwise end live guidance before the alert to get off |
| A stop is skipped in one response, and later responses are only about the next ride | The second one confirms it, and the ride ends elsewhere for good | Only a response about the same ride confirms it | One response can be wrong |
| A canceled ride runs again | "Serve un altro percorso" (another journey is needed) until the traveller says that they are on board | Back to waiting for it, with an audible message | They are standing at its stop |
| The arrival changes by three minutes or more, according to the feed or to the position of the vehicle | Not announced | Announced once, only on the page | A tram lost ten minutes on the way, and the journey ended forty minutes later without a word |
| A later ride becomes impossible before the traveller leaves, and nothing takes its place | "Parti ora" (leave now), with an arrival that nobody will reach | "Serve un altro percorso" | The instruction led them to the bus, and hid that they had to choose another journey |
| The times of that ride are good again, or the ride that the traveller was too late for leaves later | Counts as missed until they are at the stop | Withdrawn, with an audible message | One wrong prediction hid the last connection of the evening |
| Little time for the next transfer, and a ride after it is no longer possible | Only the transfer is considered | The impossible ride comes first | "Parti ora" for a journey that does not continue |
| It is time to leave | Shown on the page like any other instruction | Requires action at once, like getting off | It is audible, and a low panel rises for it |
| The departure moves by two minutes after "Parti ora" or "sta arrivando" (arriving) | The alert stays while the page counts down again. Nothing sounds when it is time | The alert disappears, and sounds again when it is time | The page and the lock screen say the same |
| "Sono sceso" at a stop before the right one, when the boat has just stopped | Reversed within seconds, because of the speed before the tap | It stands until the boat carries them on | The traveller is always right |
| "Sono alla fermata" (I am at the stop), before leaving and on foot | Always offered | Offered only without a usable position for 20 seconds, with an error over 30 m, or to somebody near the stop who has moved more slowly than 0.5 m/s, in a straight line and along the path. The speed is measured over 45 seconds, or over at least half of that after the start or a gap in the signal, and must stay that low for 10 seconds. In less time, wandering positions look like a slow walk. It stays until the reason has been gone for 20 seconds | The app usually sees the arrival by itself, and then the tap is unnecessary |

None of this has been tested on a real journey. Both engines have these known limits:

- There is no alert for the next stop on a crossing of one or two minutes.
- "Perdi il..." (you will miss the...) can be wrong for a traveller who walks faster than the plan. In this app, the ride comes back only at the stop.
- A traveller who waits 80 to 150 m from the point of a station can be placed on board after a pause.
- Underground without a signal, the alert to get off follows the known times:
  - On a late train it comes too early. The same happens to a traveller who has just missed a train and is at the stop within a minute.
  - A traveller who catches a train that they should have missed gets the alert for the next train.
  - A traveller who takes the train before the planned one gets the alert only after their stop. Many do so where a train leaves every three minutes and the engine has them there four minutes early.

"Sono a bordo" corrects the last two cases, so the page can say that this answer helps where there is no signal.

### The session

| Part | Responsibility |
| --- | --- |
| `GuidanceService`, one for the app | Holds the session, if there is one. Starts and ends it, and resumes what an earlier process left |
| `GuidanceSession`, one journey | The `Guide`, what the page shows, and the requests to the backend that are in progress |
| `GuidancePositions`, in `App/Location` | A location manager of its own, also in the background: every position, as accurate as the phone can measure it, whereas the lists need one every ten metres |
| `GuidanceAlerts` | The notifications, and what iOS allows of them |
| `GuidanceCard` | The Live Activity: starts, updates and ends it, and writes its text |
| `GuidanceFile` | `guidance.json` |
| `GuidanceMap` | What the map shows in each phase, and the vehicle of the ride |
| `GuidanceTrack` | The recording from which the journey can be replayed. Only if the traveller switches it on |
| `GuidanceTexts`, `GuidanceMessages` | All the wording, made from the values of the engine: that of the page, and that of the messages that the engine sends by itself |
| `GuidanceWays`, `GuidanceStops` | The same for the rows of the proposed journeys and of the remaining stops |

- **The session runs on the main actor.** One second of the engine takes 0.02 ms on a Mac, even with 7,000 points of geometry. A separate actor would gain nothing, and the order of the events would then have to be enforced.
- **One function changes the guide**, `take`. It compares what the page should show with what it showed before, and sets it only if it differs, because a page that reads the guide itself would be redrawn every second. For the same reason the text is made there and not in the views. An age, or a time that stops being real-time, is then also correct within a second.
- **"Annulla" (undo) takes back the answer and nothing else** (`Uncorrected`). The guide is a value, so for a minute the copy from before the tap continues beside the other and receives every event. It knows what the backend has reported about the rides since then and where the traveller is, so nothing has to be requested again. What the other guide has announced about a ride that is no longer possible or a skipped stop counts as heard. The alert to get off comes when it is due for this guide, because twice is better than not at all. If only this guide has given an alert, it sounds after "Annulla", provided that it is still true. The copy exists only in memory: after a relaunch within that minute there is no "Annulla", because the file would have to hold a second state of up to 500 kB.
- **Another journey** is an event, like every tap. The page has the journeys that the guide proposes and passes one of them back. If the guide no longer has it, nothing happens. The session continues, with its file and its recording, and discards what belongs to the old journey: the latest message on the page, which identifies its ride by the position in the journey, and what the map has shown.
- **Requests** follow `needs`, which is checked once a second. There are never two requests of one kind at the same time. After a choice, the request for the state of the rides is canceled at once and the new ones are sent. The guide also ignores a response about another ride, even if it is the same trip instance to another stop (`Ride.ID`). The state of the rides is requested at once when other rides are needed, and otherwise at the interval that the guide sets. A search that fails temporarily is repeated after ten seconds. If the server rejects it for good, the guide is told that there is no journey.
- **Saving** happens at each step of the journey, with each alert and every ten seconds, off the main thread, one change of the file after the other. Two changes do not wait for their turn and run on the main thread: the first state is written before the page opens, and the end removes the file at once. They take 3 and 0.1 ms on a Mac. A state that is still waiting to be written then finds that its session has ended, and does not bring the file back. The first line of the file belongs to the session: the route, for the name of the destination; the id of the Live Activity; and the arrival, which tells whether somebody can still be relying on live guidance that cannot continue. The state of the engine follows.
- **The map** follows a page that advances by itself through `MapContent.focus`: the traveller, the way ahead of them, or an area, with the number of the step to which it belongs. A new number moves the map in any case. The same number moves it only while `MapModel.isWhereAsked` says that nobody has moved it since. New paths do not move the map on this page, although they do on the others. On foot the course of the route (`Guide.courseAhead`) changes within the same step, and the map turns with it.
- **Live guidance resumes in `App.init`**, before anything asynchronous, because a background session that is not resumed at once ends. `AppServices` needs no view. The app cannot tell whether the system or a person launched it, so live guidance continues in both cases.
- **The end** stops the positions, the requests, the file and the notifications at once. The session stays for its page, which can still be open: "Sei arrivato" (you have arrived) disappears when the traveller leaves the page. Changing the server address also ends live guidance, because the ids of the rides are those of the old server.
- **There is no live guidance with the traveller's own vehicle.** `Guide.opens` is `nil` for such a journey: the engine knows the pace of somebody who walks or takes a train, not that of a bicycle, and a driver has a satnav.
- **In a simulator**, `scripts/travel.py` moves the phone along the journey that the app guides. It reads the saved state, walks, waits for the time that the app knows, and rides.

### Recording a journey

What fails on a real journey can only be fixed if the journey can be replayed, and for that the guide needs only its events and their times. `GuidanceTrack` therefore writes them when "Registra i viaggi guidati" (record guided journeys) is on in the settings, one JSON object per line (`TrackLine`):

- **Head:** the time, the destination and the version of the app. The page with the list of recordings reads only this line.
- **Start:** the journey and the request as they were.
- **One line for each event** as the guide received it, with the time that it received: positions with their accuracy and the time of their measurement; ride updates, trips and journeys from the backend as our own types; taps; choices of a location or of a journey; "Annulla". A line with only its time is a tick. All of them are recorded, 80 kB an hour, because conditions that last for some seconds matter.
- **The result:** the messages with their level, and the phase, the leg and the loss when they change. A replay needs none of this. It is there for comparison.
- **A relaunch:** the time of the saved state from which the guide continued. A replay goes back to that second, so a guide that has been corrected in the meantime can be tested on the same journey.
- **Battery level and Low Power Mode**, every five minutes.

Each line is written as it comes, by one task off the main thread, because the system can stop the app at any moment. An hour is about 1.2 MB, most of it positions. To replay a recording, call `Guide(journey, from: request, at:)` with the first line, then `take(event, at:)` with each of the others. The same engine gives all the messages at the same seconds. The program that does this and the recordings are not in the repository, because a recording shows where somebody was.

The file is in a folder that is excluded from backups. Nothing from it is written to a log, and nothing sends it: it leaves the phone only through the system share sheet, from the page of the recordings. The switch is checked at each line. When it is off, the file ends there, as it does at the end of live guidance. A finished file is read-only, so a later launch does not continue it, even if recording is on again: a replay across a gap would not be the journey that was made.

### In the background

When In Use authorisation is enough, and there is no push server. The reasons and the measurements behind them are in [live-guidance-ios.md](research/live-guidance-ios.md).

- **Three things together keep the app alive.** `CLLocationManager` keeps the app awake even when no position arrives, as in a tunnel or at a stop. `CLLocationUpdate.liveUpdates` provides nothing that the app uses, but only with it does iOS launch the app again after it was stopped. `CLBackgroundActivitySession` makes both reliable. They exist from "Avvia" (start) to the end, or until the traveller revokes the permission.
- **An alert is always a local notification**, even with the app in front. That gives one channel, which Siri can read aloud and which vibrates in the way that people know. All alerts share one identifier. A new message of level `alert` is delivered with its sound and replaces the previous one. Otherwise the text of `Guide.alert` is compared with the last one after each event. If there is no alert any more, the notification is removed. If one is back without a message, it is delivered silently. If the text is different, it is updated silently. The text is compared, and not only the alert, because "Scendi alla prossima" (get off at the next stop) names the next ride with its time, which can change.
- **A silent update replaces only a notification that is still there** (`deliveredNotifications`). For iOS each update is a new notification, even for a traveller who has cleared the previous one, and it brings one that was already seen back to the lock screen. For the same reason, the live guidance page removes the alert when it comes into view. The update waits for five seconds, and the next one cancels it: when somebody sets off, the minutes on foot can change five times in ten seconds.
- **Each alert sounds only once.** What was announced is part of the saved state, which is written right after each alert. It is not written before, because a process stopped between the two would lose the alert. This way, the next process only gives it again. The first second of the session gives what became due in the gap. Before that, the app looks at the lock screen. An alert that is there with the same text has been heard. One with older text is updated silently, like any other, and a traveller who has cleared it does not get it back.
- **The safety net** is a second notification, scheduled for three minutes later and postponed every 30 seconds. It is delivered when nobody postpones it any more. On arrival it is canceled at once, a minute before the session ends, because a traveller who has read "Sei arrivato" closes the app. If another version of the app cannot read the state, it is delivered at once.
- **Without notifications**, the page opens by itself for an alert. Notifications can be switched off on the way, and the app reads that setting only when it comes to the front. It therefore remembers for each alert that the page was not in view, and decides at that moment.
- **Time-sensitive notifications** need an entitlement that a free account cannot sign, so it is off in the repository: `APP_ENTITLEMENTS` in `Local.xcconfig` turns it on. The code is the same. Without the entitlement iOS treats the alert as a normal one, and the page says that a Focus silences it.
- **A custom Info.plist** set in `Local.xcconfig`, for example for a phone that needs a different one, must contain what live guidance added to `App/Info.plist`:
  - `NSSupportsLiveActivities`, without which there is no Live Activity;
  - `UIBackgroundModes` with `location`, without which iOS terminates the app at "Avvia";
  - the purpose "Guidance", without which a traveller who has allowed only the approximate location is never asked for the precise one;
  - the longer text of the permission request.

Tested on 25 December 2026 on a locked simulator with iOS 27.0 and `scripts/travel.py`, on night boats and buses from the real server, once each:

| Event | Result |
| --- | --- |
| 15 minutes without a touch | 933 positions, none more than 3 seconds after the previous one. "Parti ora" (leave now) in the second when it was due |
| `kill -9` on board | A new process after 0.6 s, 4 s without a position. The alert to get off came when it was due |
| The app is reinstalled on the way | A new process after 0.7 s, 5 s without a position, nothing lost |
| A different version is installed, which cannot read the state | "La guida si è fermata. Avviala di nuovo dal viaggio." (live guidance has stopped, start it again from the journey) after 2 seconds, once |
| The phone is restarted | iOS launched the app again by itself, and live guidance continued, with its alert. A real phone is locked at that point, and the state cannot be read before the first unlock: live guidance continues when the app is opened. To be tested |
| Swiped away in the app switcher | iOS does not launch it again. "La guida si è fermata" came 3 minutes after the last second of live guidance. When opened again, the app was at the right step within a second |
| 5 and a half minutes without a position, on board | The app continued. "Preparati a scendere" (get ready to get off) came by the clock, and nothing came twice when the signal returned |
| The permission is revoked while walking | The app is suspended, and the safety net reports it after 2 and a half minutes. With the app open, live guidance continues by the clock, and from the position once the permission is granted again |
| A ride of one stop, 2 minutes long | "Scendi alla prossima" 77 seconds before the stop |
| Arrival, with nobody touching the phone | A minute later location updates are off, and iOS suspends the app within 2 seconds. The same after "Termina" (end) |

- **iOS launches a stopped app with the next position**, not before: on a simulator that nobody moves, the app stays stopped, and the safety net says so.
- **iOS keeps the order** in which notifications are delivered and removed. However, an alert that is removed in the same millisecond stays: 15 of 15 with the app in front, none after 5 ms. The removal is therefore repeated each time the safety net is postponed.
- **The lock screen truncates a title** after some 35 letters. "Parti ora per il battello N delle 02:12" lost its time, and "Preparati a scendere: Libertà Santa Chiara" the name to look for. Times and names of stops are therefore below the title, where several lines fit.

A simulator has no vibration motor, no silent switch, no real Focus, no battery and no real position errors. What can be felt in a pocket can only be tested on a phone.

### The Live Activity

The Live Activity works without a push server: the app updates it itself, even with the phone locked, because the location updates keep the app awake.

- **It receives text, not values.** The app writes every string (`GuidanceAttributes`), from the same `GuidanceTexts` as the page. One place therefore decides the wording, and the extension needs neither `Core` nor a String Catalog. The longest content in the journeys of the tests has 500 bytes. At 4 KB iOS drops an update without an error.
- **It is updated only when the text differs**, and after 60 seconds in any case, to show that the app is alive. 150 seconds after the last update iOS marks it as stale, and the extension shows the text for that case, which it has had from the start. The app writes the minutes itself, because the system counters show seconds and continue after the departure, when only the app knows whether the vehicle is late or gone.
- **Updates run one after the other.** The calls of ActivityKit wait for another process, so they run off the main thread, in one chain of tasks like those of the file: no old text arrives last, and none after the end.
- **There is one Live Activity per journey.** Its id is in the live guidance file. A new process takes over that Live Activity and ends all others. If it no longer exists, the app assumes that the traveller has removed it, and starts no second one. iOS also removes it when the app is updated, and the app cannot tell the two cases apart.
- **Only an app in front may start one.** If live guidance never had a Live Activity, because it was resumed in the background or because Live Activities were not allowed, it gets one as soon as possible.
- **After eight hours iOS ends a Live Activity but leaves it on the lock screen** for up to four more, with its last numbers. An ended one is never marked as stale and accepts no update, so the app removes it with the next update. This was tested with a Live Activity that the app had ended itself, not with one of eight hours.
- **The alert is not the alert of the Live Activity.** A notification stays in the list, is read by Siri, and also comes without a Live Activity.
- `Config/Card.xcconfig` takes the signing from `Local.xcconfig` and includes it before its own lines: that file can give the app another Info.plist, and of several matching lines the last one counts. The version of both targets is in `Project.xcconfig`, because Apple requires an extension to have the version of its app.
- **With a free Apple account**, the extension is a second identifier (`io.github.justcris654.transitmesh.card`) next to that of the app. Such an account may register ten of them in seven days, and its signature for both lasts seven days. A Live Activity needs no entitlement and no app group. A free account signed both on 26 December 2026. The first build for a phone registers the identifier of the extension, which needs `-allowProvisioningUpdates` on the command line.

Tested on 25 December 2026 on a locked simulator with iOS 27.0, with `scripts/travel.py` and the real server, once each:

| Event | What the Live Activity did |
| --- | --- |
| A bus, a walk and a boat, from 14 minutes before leaving to a minute after the arrival | 144 updates in 66 minutes, 2.2 a minute, where the minimum is one a minute. It disappeared at the end of live guidance, while the app was in the background |
| An alert | Live Activity and notification below each other, with the same instruction |
| `kill -9`, and nobody moves | "La guida si è fermata" within 3 minutes, half a minute before the notification. A tap on it launched the app, and the same Live Activity was correct again |
| `kill -9` while moving | iOS launched the app again, and the same Live Activity continued |
| Swiped away in the app switcher, then opened again | The same as when nobody moves |
| Removed by hand | It stayed away, even after a new process and with the app in front |
| Switched off in the settings, then on again | It disappeared at once, and no other one came for this journey. Live guidance that had started without one got it 30 seconds after the return to the app |
| A different version is installed | iOS removes it. Live guidance continues without it |
| The phone is restarted | iOS showed it again and launched the app, and the same Live Activity continued. While the state cannot be read, before the first unlock of a real phone, nobody ends it |

A screenshot of the simulator does not contain the Dynamic Island, but a video of the device does. On an iPhone 18 Pro, one narrow pill with the symbol and the number stands next to the camera. On the locked screen it is a circle, and we have not seen what it contains. We have seen the Always-On display. We have not seen StandBy, an Apple Watch or CarPlay, nor measured what the updates cost in battery.

## Performance budgets

The budgets are measured on a release build. A simulator shows whether the main thread is free, how many requests are sent and how much memory our data takes. Launch time, frame rate and battery use can only be measured on a phone, and have not been measured yet.

| What | Budget | Fails at |
| --- | --- | --- |
| Launch to first frame with map and panel | 400 ms on a phone | 600 ms |
| Saved places on the map after the first frame | 300 ms | 1 s |
| Touch to visible reaction | 100 ms | 250 ms |
| Tap on a stop to departures, good network | 500 ms, title at once | 1 s |
| Search key to results, good network | 400 ms, including the 200 ms delay | 800 ms |
| "Vai" (go) to journeys, good network | 1 s | 2 s |
| Main thread blocked | never more than 50 ms by our code | 250 ms |
| Hitches while moving the map over Rome | under 5 ms/s | 10 ms/s |
| The same with all the vehicles of Rome (release build, simulator, a December morning: 0.7 to 2.0 ms/s in nine runs of ten, with the main thread blocked for 16 to 28 ms. In the other run 9.5 ms/s, with a single block of 218 ms, on a busy Mac and never seen again. 1.5% of CPU for 370 vehicles on a still map) | under 5 ms/s | 10 ms/s |
| Main thread for one update of 1,000 vehicles around Rome: a step, a response, a first step after a move (95 of 100 took less than 1.3, 7.7 and 2.4 ms; with the 245 vehicles of a December noon, a step took 0.5 and a response 2.1 ms) | 2, 10 and 4 ms | 50 ms |
| Memory that our data adds to an empty map, all of Rome | 40 MB (an empty `MKMapView` alone was at 312 MB after a tour in the simulator) | 80 MB |
| Requests for a stop page | 1, and another one for real-time trip instances that are missing, or once when there are no departures | |
| Requests while the map moves inside a loaded area | 0 | |
| Download size | 20 MB | 40 MB |

The updates of the vehicles were measured on a busy Mac. The values are therefore CPU time of the thread, from 5 runs of 68 seconds for each version, in alternation. Before the optimization of 25 December 2026, they took 2.3, 50 and 4.7 ms. With the 245 vehicles, a step took 0.7 ms and a response 9.8 ms. With so few vehicles, a run has only nine first steps after a move, too few to state what 95 of 100 take: half of them took less than 0.9 ms before, and take less than 0.4 ms now. The relative saving should hold on a phone, but the absolute times will not. To repeat the measurement, time `step()`, `view(for:)` and `vehicleLoader.onChange` with `CLOCK_THREAD_CPUTIME_ID` in a release build, while a local server replays the same recorded responses to both versions.

Signposts mark the loading of a cell, the time from a response to the dots, the drawing of the dots, and the time from a search query to its results, so that Instruments shows them by name.

## Tests

- **Flows in `Core`** (Swift Testing, `swift test`, no simulator): the real client with recorded responses from the real backend, from the request to what the screen will show. There is one for each feature: places, search, stop page, plan, trip, shared vehicles, failures.
- **Journeys in `Core`**: a simulated traveller makes a real plan second by second, and the test compares what live guidance announced. Each test is a whole journey.
- **UI tests** (XCTest): flows such as from the home page to a stop, or from a search to the journey page and back, without a network. The recorded responses are in the bundle of the tests, because an app in the simulator may not read the folders of the Mac. The app uses separate settings and files (`TestHooks`), so the tests neither find nor leave anything in it. Most of the flows run the accessibility audit on the pages that they open.
- **By hand**: VoiceOver on every new page, the largest text size, dark mode, a phone in landscape.

Recorded responses come only from open feeds, with a script that can record them again.

## Accessibility

- Every row is one element with one sentence. Everything that the map shows is also in the panel.
- On a phone in portrait, VoiceOver reads the map before the panel. `ContainedMap` gives it only our markers and Apple's link, not the streets and shops. Those were ten to twenty elements, and disappeared while they had the focus.
- The app uses only text styles and no fixed heights. At accessibility sizes the rows become vertical. The colour of a line is always next to its name, and its text colour is computed when the contrast is lower than 4.5:1.
- Camera movements follow "Reduce motion".
- The response to a search is announced once, even if it is a failure, because the focus is still on the search field or the form. While the traveller types, the announcement comes only after two seconds without a letter, and waits until VoiceOver has read the name of the key. A refresh never moves the focus, and announces only what changes an open journey: a canceled ride, a missed connection, a new platform, once each.

## Privacy

- The app uses the location of the traveller only while the app itself is in use, and requests the permission only after a tap. Live guidance uses the location from "Avvia" (start) to its end, also with the screen off, and says so before iOS asks. The app measures the location in the background at no other time.
- On the phone, live guidance keeps the location in its saved state, which is deleted at the end. The location is sent to the two configured servers, the backend and the address server, to find what is nearby or another journey. The app sends it to no other server. The requests for the state of the rides do not contain it.
- The location where the traveller's own vehicle is parked is sent to the backend only in a search that uses the vehicle, and in the refreshes of a journey found that way.
- A recording of live guidance is written only if the traveller switches it on, and leaves the phone only when they share it.
- There are no analytics and no third-party services except the base map: MapKit requests map data from Apple for the areas that the traveller views. For a drive, a button opens Apple Maps with the coordinates of the parking place or destination. `PrivacyInfo.xcprivacy` declares UserDefaults.
- The App Store privacy label depends on what the server keeps. At the default level, the server logs currently contain no coordinates, no client address and no ids from a request (read in the code by the author of the backend, December 2026). Whoever runs a public server, and any proxy in front of it, must confirm this before the app is published on the App Store.

## Dependencies

| Package | Why | Size |
| --- | --- | --- |
| `apple/swift-protobuf`, without its optional parts | Messages of the API | About 0.8 MB compressed |
| [Figtree](https://github.com/google/fonts/tree/main/ofl/figtree), a font file with its licence (SIL Open Font License 1.1) in `App/Resources/Figtree` | The typeface of the app, see [design.md](design.md#text). One variable file has all the weights | 63 KB |

Any new dependency needs a reason in this table. More than 5 MB needs a very good one.
