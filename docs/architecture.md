# Architecture

The decisions, their alternatives and the reasons. The evidence is in [research/](research/), the screens are in [product.md](product.md).

## Decisions in one table

| # | Decision | Alternatives | Why |
| --- | --- | --- | --- |
| 1 | SwiftUI with small `@Observable` models, no framework | TCA, MVVM everywhere | One developer; Apple's current samples do the same |
| 2 | One Xcode project written by hand, one local package `Core` with three modules | One target; a package for each feature | Network, rules and guidance stay off the main actor and away from views, and are tested without a simulator |
| 3 | gRPC-web over `URLSession`, messages by SwiftProtobuf | Connect-Swift, grpc-swift 2 | Smallest, the network of the system, one dependency ([measured](research/api-client.md)) |
| 4 | MapKit through `MKMapView`, not the SwiftUI `Map` | SwiftUI `Map`, MapLibre Native | With the 7,041 stops of Rome the SwiftUI `Map` loses 230 to 630 ms of each second, `MKMapView` 0 to 5 ([measured](research/map-engine.md)). MapLibre moves as well with half the memory, but costs three times the CPU while vehicles move on a still map, needs tiles from somebody and a style to maintain, adds 3.2 MB, and gives nothing to VoiceOver |
| 5 | A map that stays, one panel: system sheet on iPhone upright, column elsewhere | Tab bar; custom panel | Tried in a prototype: keyboard, nested pages, second sheet, rotation all work |
| 6 | iOS 26.0 as minimum | 27.0, 18.0 | Leaves out about 7 % of users (TelemetryDeck, US and EU, end of November 2026; Apple's own figure of June was 21 % of all iPhones, 14 % of those of the last four years). In exchange one visual language instead of two. 27.0 would leave out about 39 % |
| 7 | One JSON file for favourites and recents | SwiftData, SQLite | Fifty records, no queries |
| 8 | Flow tests in the package with recorded answers, a few UI tests | Many unit tests | The rule of the owner: few tests that cover whole flows |

## Structure

```
TransitMesh.xcodeproj/   one short project file, rarely touched: folders are synchronized
App/                     screens, models, map, composition root (main actor by default)
Card/                    extension with the card of the lock screen: it only draws
CardContent/             the words of the card, a type that the app and the extension share
UITests/                 XCTest, 3 to 5 flows and the accessibility audit
Config/App.xcconfig      committed settings; includes Config/Local.xcconfig, which git ignores
Core/Sources/Domain/     our types and the rules, Foundation only
Core/Sources/Backend/    transport, generated messages, conversion to Domain, caches
Core/Sources/Guidance/   where a traveller is on a journey, and what to tell them
Core/Tests/              flows against recorded answers, journeys with simulated travellers
scripts/                 generate the messages, record answers, check everything
```

Rules between the parts:

- `Domain` imports only Foundation.
- `Guidance` imports only `Domain`. It knows no clock, no sensor and no network.
- `Backend` knows the wire format, nobody else does. The generated types are `internal` or `package`, never public.
- `App` never sees an RFC 3339 string, an encoded polyline or a page token.
- `Card` knows no module of `Core` and has no text and no rule: it draws the words that `App` has written.
- Texts for people live in `App`. The modules of `Core` return values and error cases.

## Concurrency

- Swift 6 mode everywhere. `App` is on the main actor by default, `Core` is not isolated.
- `NonisolatedNonsendingByDefault` is on: an `async` function runs where it is called. **Work on large data (decoding, building map features, sorting) must be `@concurrent`**, otherwise it runs on the main thread.
- A page that sorts many rows makes its content in a `@concurrent` function, for the state that its model has at that moment, and the last one asked wins (`PlaceModel.show`). It holds what to show, not the texts: those are made while a row is drawn. Texts for the 2,700 departures of a day at Termini took 95 ms, the content without them takes 3.
- A search while typing is `.task(id: query)`: a new key cancels the old task, and an answer is checked for cancellation before it is shown.
- Polling is a loop in a `.task(id:)` whose id holds what is shown and whether the scene is active. There is no global "stop when inactive" in the network layer, because a journey under guidance must go on.
- Shared data (places by tile, lines, feeds) lives in one `actor`, which keeps the running task for each key: two views that ask for the same tile make one request.

## Time

The backend sends absolute times with the offset of the stop, and only the limits of an alert with the one of its feed. `Domain` keeps both: the instant, for minutes left and for sorting, and the offset, to write the clock time of the place and not of the phone. A time that the app itself moves, as a walk that goes with its ride, gets the offset of Italy at its new moment: it can get over the hour when the clocks change. Every clock time on the screen goes through one function. Service days are never computed on the phone: `service_date` comes with the data.

The backend lists a departure until the vehicle leaves. When an answer does not have a live run any more that should still come, `KnownDepartures` asks for the minutes before now at its stop, where the last prediction of a passed stop is kept: a time in the past says that the vehicle is gone. In 22 minutes of a December morning 72 runs went missing at 18 stops of Rome, Venice, Bolzano and Milan. 66 had left, and the second question found them all. The others had lost their real-time data or their place in the answer, and only such a run keeps its last prediction for a while.

A canceled run is listed until the time of the timetable. When it was late, `KnownDepartures` keeps its row at the last predicted time, as canceled: people still wait for it. The second question only adds to an answer: when it fails, the answer counts without it.

### Vehicles that have left

What an open journey says depends on when a vehicle left a stop. Feeds drop the prediction of a stop that was passed, but the backend keeps the last one, and tells no time at which the vehicle could not be there yet. It also keeps a run for ten minutes after its feed has lost it. So the app takes the times of an answer as they come, and has few rules of its own. They were measured twice on 24 December 2026, each time on the rides of 66 or 67 journeys that were asked for every 30 seconds for 98 minutes, next to the positions of more than 60 vehicles in Venice, South Tyrol and Rome: in the morning, and in the evening after corrections of the backend (its contract 2.11).

| | Morning | Evening |
| --- | --- | --- |
| Live runs that went back to the timetable and came back | 16 | 0 |
| Arrivals and departures less than a minute from the positions | 1,209 of 1,256 | 1,011 of 1,042 |
| Error of ACTV 10 and 20 minutes ahead, in the middle | early by 72 s and 117 s | early by 29 s and 61 s |
| Predictions better than a minute and a third of the time that they look ahead | 19 of 20 | 3,328 of 3,457 |

- **A vehicle has left** half a minute after its departure. The backend tells no time before its last position, which is that old when the answer is there: a bus that still stands at the stop has left 13 seconds ago. In the evening the same was said of a bus two kilometres away, in each answer for five minutes: without the half minute too early of 18 runs of 61, by up to 5.7 minutes, with it of 5, by up to 3.1. Since 25 December the backend counts the way that is left to a stop, so those should be gone. It was not measured again. The price is that a vehicle counts as still to come for about half a minute after it has left.
- **A run that its feed has lost** keeps its last live times until it is live again. After its ten minutes the backend has the timetable, and the phone can have been in a pocket for longer. The timetable knows nothing of a delay: in the evening it was nearer to the truth than 592 of 3,747 predictions, and farther than 2,472, on average also when these looked 40 minutes ahead. After two minutes the page says how old the times are. In the morning the app kept them only for ten minutes before the planned departure, and none that had the vehicle leave more than two minutes early. The corrected backend does not tell those wrong times any more: in the evening two vehicles left five and seven minutes early, as predicted. Without the two limits the 6,913 answers say the same to who has the page always open, and ten answers after a gap of the phone are nearer to the truth, none is farther.
- **A canceled run** that comes back with the timetable stays canceled for two minutes after the last answer that said so, and for good once it should have left. The backend keeps a cancellation while its feed is silent (since 25 December, before it did for five minutes only), and takes it back at once when the feed does. So an answer without it is right, but for the moment in which a server has just started and has heard no feed yet: the other mistake lets somebody wait for a bus that does not come. An added run that is gone from the data keeps its last times by the same rule. No run was canceled or added in the two recordings: this follows the contract.
- **A stop without a prediction** in a run that is live has the time of the timetable. While that is ahead it counts: the vehicle has not left. It was so for four runs in the evening, and what they did never made a change look lost. Once it has gone by, nobody knows when the vehicle was there: its time has no live mark, and who should be on it is asked. The backend keeps the predictions of passed stops: no such stop was in 5,626 live answers. Only when its server starts again it has forgotten them: then who is on board is asked too, although the app knew when the vehicle left.
- **A ride is over** two minutes after its arrival, the planned one too, and as much later as its last prediction looked ahead. Without real time it is an hour: the run can be late, and get its real time only then. A tram did in the evening, half a minute after its planned arrival. None of 41 other rides did later.
- **Other departures** say how long the way to their stop is, and one rule tells which of them can be caught: they leave at least so long after the traveller sets out, which is when the ride before ends, or now for who has not left yet. The app counts with the arrival that it knows: the backend has only the timetable when the feed has lost that ride. In a plan the way starts there. In a refresh the backend counts it from as far as the traveller has come: from the stop of the first ride of the question, and for who is on the way to a later one, or waits there, only what is left. `JourneyNews` adds what is behind them, so that `Ride.Alternative.walkBefore` has one meaning, and the numbers of a plan and of a refresh are never mixed. For who waits after a ride that should have ended, and can still be late, the backend looks from now. After a ride that nobody can take it gives none, because the rest depends on what the traveller takes instead: the page does not offer them there.
- **A change is lost** when a minute or more is missing. With less it is tight, and the next departure stands next to it: of the changes that miss less than a minute while both buses are still to come, four of ten are made, of those that miss one or two minutes a quarter, in the morning and in the evening.

Only the traveller knows whether they are on a vehicle that left about when they got to the stop. `Journey.maybeMissedRide` says so for every ride, the first one too, and the change before it is `.unsure`. "About" is a minute, because nearly all the times of passed stops are that good. When the feed has lost the run, a third of the time that its last prediction looked ahead comes on top. It matters after a gap of the phone. A stop that the vehicle has passed and that nobody has predicted is always in doubt.

### A place as an end

A `JourneyRequest` has the coordinates of its ends, and for a place also one of its stops (`originPlace`, `destinationPlace`). Each stop of that place is then the end itself. The backend finds the place of now, and with a stop that it does not know any more it goes by the coordinates. Only what the traveller chose is a place. `Journey.search`, for who has lost a ride, starts at the coordinates of the stop where they are: a stop exactly there has no walk either, and the others of its place get their real one. With the place, one search of seven from a pier of Venice offered first a boat that nobody could walk to in time.

The answer still has a walk before the first ride and after the last one, of 0 metres in 0 seconds. `Journey` keeps it, because it tells when the traveller is at the stop, which is not always when the vehicle leaves: without it nobody would be asked whether they got on an early one. `Journey.startsAtStop` and `endsAtStop` say that there is nothing to show. The journey leaves with its vehicle, also with a late one, while who comes from an address keeps the time when they left. On the map its line ends with the ring of the stop that it uses, some hundred metres from the icon of a large place at times. There is no pin, which would name another point as the end.

### Another departure

`Ride.Alternative` tells its times as a ride does: `RunTime`, `Ride.State` and when they were confirmed, which is not the moment of the ride, because the other departures are asked for only while they are on the screen. They are departures of the same feed between the same stops, as the contract says, so nothing that follows from them holds for all the operators: `Journey.arrival(with:insteadOfRideAt:)` tells no arrival after a lost change that costs more than half an hour, because it can be wrong by as much as it is late. `Journey.taking` puts one in the place of a ride with the times of its trip (`GetTrip`). The two positions in the trip must still have the stops of the departure: when a new timetable has moved them, the run counts as not there, and the next answer has the new positions.

The backend says of each one whether it keeps the connections. That is about the next ride as it was in the question, and gets old when its times move or another one is taken there. So the app stores no answer to this: it works it out when it is asked, by the times of now and with the rule of the backend, a minute for the change (`Journey.keepsConnections`). On 25 December 2026 the two said the same of all 290 departures before a next ride, in the recordings and in 22 plans and 13 refreshes of a server. The word of the backend counts only for the last ride, where it is about the latest arrival that was asked for. When the next ride leaves from another stop, those of the ride before get the way to it, and one that ends where that way is not known goes until the next answer.

An answer without any says that none runs any more, and those that were known go. But the backend looks only until two hours after the last ride that it looks for, and that is none after a ride that cannot be taken or that its feed does not tell: what the plan knows beyond that stays (`Journey.forgetAlternatives`). It also returns no alternative departures for the ride the traveller is on board. `JourneyNews.rideUnderWay` identifies that ride, so the guidance keeps its known alternatives and can offer the next departure immediately if the traveller answers "Sono ancora alla fermata". And an answer of which none can be read takes nothing away. The guidance is stricter with a canceled ride: when an answer has no alternative departures for it, also because the feed of the ride before is down, it forgets those of the plan and searches for another journey. On a suspended line it would otherwise announce each of them as the next one, and then as canceled.

From another stop of the place the walks of the plan are not the right ones, and nobody may guess the way: in Venice a straight line goes through houses and over water. The contract tells how long the walks before and after the ride take, which decides what is offered, but not where they go. So the app asks for each way with a `Plan` without vehicles, 2 to 7 ms of the server, which gives the path, the steps and the time that the backend has counted with. When that time is another than the one that was offered, it counts. A refresh names the destination, else the walk after the last ride would go by way of the stop of the present one, and its row would tell a later arrival than the journey has with it. Without this answer the departure is not taken, and its row says why. A refresh that comes in the meantime is put on the new journey too, before the page shows it: that was made of the one of before, and a cancellation would be gone until the next refresh. Between the stops of a place that is an end of the journey there is no way to ask for.

Such a way starts where the traveller is, as far as is known: as everywhere, who has a journey open follows it. Before the time to leave, or to get off the ride before, it takes the place of the walk of the plan. After that the walk of the plan stays, and the new one goes on from the stop where it ends, as the backend counts it in a refresh. It starts when the traveller chooses (`Leg.notBefore`), because they can have waited there for long: without that time every refresh would move it back to the end of the walk before it, and a departure that nobody can catch would look safe. Who changes their mind before they get to the new stop has not moved, for the app.

### The own vehicle

A way on it is a kind of leg of its own (`Leg.Kind.own`), next to walk, ride and shared: each `switch` had to say what it means there. It never counts as walked, also where it is pushed, and it is no change. `Journey.use` is what the journey does with it, and the refresh names that one use, because the ways to the other departures take as long as with the vehicle. It is a part of `Journey.ID`: who pushes a bicycle to a train and takes it along has the same rides as who has none.

With `onBoard` a way on the bicycle can stand between two rides. It is a part of the change, as a walk is, and moves with the rides and to their platforms. There is no question for such a way alone: `Plan` gives those on foot. So another departure from or to another platform of the station keeps the way that is there, with the seconds that the backend tells for it, and one from another station is not offered to be taken, only to be searched (`Journey.canTake`). Until the ride before ends the search starts there, because the other station can be nearer from there than from the present one.

The journeys of each use come on top of the others, up to five of each kind, and the backend looks for each kind by itself: five metros in half an hour, and five trains that take a bicycle in two hours. So an answer is complete only as far as the kind that ends first (`JourneyPlan.End`). The list shows it as far as that, "Prima" and "Dopo" go on from there, and what an answer has beyond it is kept until the list gets there: between two rows no journey is ever missing without a word. Of 18 lists that were tried between nine pairs of places, two had to leave out all of a kind before the first tap (25 December 2026).

Which vehicles and uses there are is in `Coverage.ownVehicles`. `FeedNames.possible` leaves out of the options what the server cannot do, and an app that is older than its server leaves out a use that it does not know. So the choice of the traveller stays saved, and is only not used while the server is without it.

Where the vehicle is comes from three places, and `JourneysModel.wanted` puts them into the question, which is the only time that the position leaves the phone:

| Where it is | Who knows it |
| --- | --- |
| Left, and remembered | `SavedPlaces.parked`, one vehicle at a time. It has the moment when it was left, and counts only for searches after it |
| Behind the traveller, at a parking place of this journey or at home | `Route.isWithoutVehicle`, for the search that starts on the way (`Journey.search`). It goes without the vehicle: the backend answers `parked_at` always with the ways back to it, also when they are slower, and nobody on the way to town drives back out |
| With the traveller | Nobody has said anything else, or it is on board |

A vehicle that stands somewhere goes on no ride: `OwnVehicle.left` takes that use away, which the server would refuse.

`Leg.Kind` had three cases in pages that an older version has saved: they are read as before, and everything new in the saved types can be missing.

## Backend client

- One type, `BackendClient`, with a function for each question of the app ("departures of these stops", "places in this area"), not for each call of the API. When a better call appears in the backend, only the inside changes.
- When the app needs something that the API does not have, we ask the backend instead of working around it. `ListPlacesInBbox`, `GetPlaces` and `ListDepartures` came this way: the stop page of Venezia Mestre was 11 calls and 206 kB, now it is one call of about 7 kB.
- Errors are one enum: outside coverage, date out of range, starting, no network, bad answer, not supported by this server, and so on. A cancelled call is `CancellationError`, never an error on the screen.
- Timeouts: 10 s without a byte, 20 s for a plan, and 30 s for a whole try. One retry, only for a lost connection, and only because every call can be repeated safely.
- gzip is asked for on every call.
- The address of the server comes from the developer settings, else from `Info.plist`, which takes it from the xcconfig. A change makes a new client and empties the caches. Plain `http` works only for addresses of the local network: iOS itself refuses the others (`NSAllowsLocalNetworking`).

- A bad item in a list (a stop without a position) is left out and logged. When all of them are bad the answer is a failure, never an empty list.
- A cell on the disk is one line with version and server, then the protobuf message as it came: 1,400 places are read in 1.5 ms (JSON 10 ms, binary property list 17 ms). Another server makes the files useless. A place belongs to the cell of its coordinate; the box that we ask for is a hair wider, so that a place on a border is neither lost nor doubled.

### Kindness to the server

The core has no limit on parallel searches. The app never plans while someone is typing, cancels what nobody waits for, waits for the map to rest before asking for an area, and never asks again for an area that it holds.

## Map

One folder, `App/Map`, imports MapKit for drawing. The rest of the app speaks of places, vehicles, lines and camera in our own types, so that the engine can be changed.

| Zoom (512 px tiles) | What we show | How |
| --- | --- | --- |
| under 11 | Stations and the busiest places, small dots | First page of the visible area, drawn in the overlay. Until it is there, the first places of the cells that the phone has |
| 11 to 13 | All places as dots of 1 to 2 pt | One overlay for all dots, drawn by MapKit off the main thread |
| 13 to 15 | Dots of 3 to 4.5 pt with a border; a tap takes the nearest within 22 pt | The same overlay, our index finds the place |
| from 15 | Icon by means, name, selection, VoiceOver | A view for each place in sight and 25 % around |

- **Loading.** Fixed cells (tiles of zoom 11), 250 ms after the map stops, at most 4 requests at a time. A cell comes from the memory, else from the disk, else from the backend, and a cell older than 7 days is shown at once and asked again. Moving inside known cells asks nothing. A cell that came while the server ran without one of its feeds counts as old: it is shown at once and asked again, else the hole would last a week.
- **Vehicles.** Only in sight, from zoom 12. The position between two answers is computed (`VehicleMotion`, along the line of the run when it is known, and of a ride of a journey only once the vehicle has left its first stop: 13 of 45 lines of Rome end where they start; where the line uses a road both ways it is on the one that goes on from its last position) and set 10 times a second, never with one long animation: after a move of the map that one was up to 31 pt wrong. A step of less than a third of a point is left out, which at zoom 12 is most of them, and at most 40 new views come with each step: 370 at once stopped the main thread for 44 ms. With "reduce motion" they jump.
- **Many vehicles.** What changes only with an answer, the list and the size of the badges, is not made again in each step. The coordinate tells MapKit of its changes by hand, because Foundation goes through an `NSInvocation` for a struct. A marker is two layers and no image views, and its size is set on its layer: when the `bounds` of one view change, MapKit arranges all of its views again, and an answer turns hundreds of dots into arrows. So nobody rounds its place to pixels again, and all sizes are an even number of them. Tried and left out: a second list with unsafe access, and badges drawn from cached parts. With 1,000 vehicles they save another 0.3 ms of a step and 3 ms of an answer, for ten times the lines.
- **Layers.** `LayerLoader` asks the visible area and a quarter more on each side, 250 ms after the map stops, and again after 30 s (vehicles) or 60 s (shared vehicles) while somebody can see it: not under a full panel, and not while a guidance keeps the app awake with the screen off. The places wait then too. Rome at zoom 12 is 22 kB, at zoom 14 5 kB. A vehicle has only the id of its line: the names of all the lines of its feed are asked once in a launch (435 lines of Rome: 5 kB).
- **Lines of a journey.** All the casings first, then the colours; walks are dotted, ways on the own vehicle dashed. The dots of the places fade while a journey is open.
- **Base map.** Muted style, without Apple's own stops and shops: only hospitals, museums, parks, universities, airports.
- **Panel.** Its height goes into the margins of the map, so that logo and "Legal" stay visible, as the licence asks.
- **Missing places.** The model says whether places of the visible area are on their way or could not come, always about what is in sight now. A short text over the map tells it, with "Riprova": an empty map would say that there are no stops.
- **Own position.** MapKit follows the traveller, but at a zoom of its own, about 14, also from closer. A limit on the zoom keeps the one of the traveller until two fingers choose another. The circle of a rough position (approximate, or in the metro) must fit into that limit: MapKit shows it whole in any case, and from beyond the limit the next touch throws the camera to a pole or into the black. While the phone turns the map does not follow, and starts again after it: a limit that comes in the middle locks the zoom. A map that follows never rests, so it asks for places on its way.

### Addresses

Stops come from our backend, addresses from a [Pelias](https://pelias.io) server of ours with open data for the whole of Italy, the same that the web app uses (decision of the owner, December 2026).

- It is a second server with its own address in the configuration. When it does not answer, the search of stops works as if it were not there.
- Its data is open, so an address can be saved with its position, and shown on any map. Its credits go with the other sources of the data.
- `reverse` gives a name to a point chosen on the map.

**Not chosen:** Apple's search. It is free, but its licence (quoted in the research) allows the results only on Apple's map and forbids to store their coordinates, so "Casa" could not have been an address. The web app could not have used it.

## Navigation

`Router` holds the path, the height of the panel, and the models of the open pages, because turning the phone makes all the views again. Only the open page says what the map shows (`showsOnMap`). The path is saved in UserDefaults and restored within an hour: later the traveller is somewhere else. With an open journey it is restored from an hour before the departure to an hour after the last arrival, because iOS stops the app in the middle of a long ride too. The journey is saved as it stands, with the departures that the traveller has chosen since. `SceneStorage` was tried and is lost when the system stops the app. `Page` is a `Codable` enum with identifiers, so that a path can be saved, restored and built from a URL, a notification or a Live Activity.

**One window.** Two stops side by side on an iPad would be natural, but the open pages, the area of the map and the height of the journeys are one key each in UserDefaults: two windows would overwrite each other. So there is one `Router`, which `App` keeps because Command-F needs it.

**Nothing is presented from `RootView` or from the map.** The sheet is always up, and one view presents one thing: an alert from there takes the sheet away, and it never comes back. What a button over the map wants to say is presented by the panel (`explainsPosition`). A popover of the column must stay one in a narrow window (`presentationCompactAdaptation(.popover)`): when it turned into a sheet, the panel did not come, and only the map was left.

Learned from the prototype: the camera of the map is kept by us, because a change of container makes the map refit its region. A second after the change it is fitted once more, because during the layout MapKit still counts with the margins of before. The map follows the traveller again only when that move has ended, else MapKit forgets the following. The title style is set on every page.

## Saved on the phone

| What | Where | Limit |
| --- | --- | --- |
| Favourites, Casa, Lavoro, recents, the own vehicle where it was left | JSON in Application Support, with a version | 50 recents, deleted by the traveller. The vehicle until they say that they have it again |
| Places by tile, lines, feeds | Files in Caches | 7 days, then asked again; shown at once also when old |
| Last departures of the favourite stops, for the home and for the page of each one | Files in Caches | Shown with their age |
| The journey under guidance and where the traveller is on it | `guidance.json` in Application Support | From "Avvia" to the end |
| Tracks of the guidances, only for who switches them on | `tracks` in Application Support, not in a backup | Until the traveller deletes them |
| Open pages, with the journey as it stands | UserDefaults | An hour, or from an hour before the journey to an hour after it |
| Area of the map, and whether it follows the traveller | UserDefaults | The area an hour |
| Address of the server, options of the search | UserDefaults | |

A favourite stop keeps `feed_id`, `stop_id`, name and position: the main stop of a place can change with a new timetable, so the app asks the backend which place holds that stop now: once an hour, and at each refresh while the server runs without the feed of the stop. The page of a stop asks it too before it says that nothing leaves: its place can come from the phone, a week old.

## Live guidance

The engine is `Guidance` in `Core`, `App/Guidance` feeds it, and `App/Screens/Guidance` shows it. It works with the phone locked, tells what cannot wait with notifications, and shows the rest on a card (`Card`).

### The engine

`Guide` is a value: the journey and where the traveller is on it. `take(event, at: time)` changes it and returns the messages to give, so the same events make the same guidance, also those of a recorded journey. It is a port of the engine of the web app (`web/src/guidance`, December 2026), with its thresholds and the order of its decisions. Every threshold is in `Settings.swift` with its reason.

- **What goes in:** a position, the clock every second, the news of the rides, the line of a trip, the journeys that a search found, a tap.
- **What comes out:** `messages` once, `screen` with one instruction at each moment, `notes`, the traveller on the map, and `needs`: which rides to ask the backend for, how often, and what to search. All of them are values, and the app writes the sentences. `screen` and `needs` change only when what is written or asked for does, not with every second: some ten times an hour on board, so a Live Activity and a loop can follow them.
- **How loud.** Each message has a level: heard, felt, or only read. A ride that is given up is heard when nothing takes its place, because then the journey does not go on. `alert` is the last one to be heard that is still true, for the lock screen, with the times that the instruction has now (`current`). A ride that was given up is known by its run: it keeps its own time, and the next one is whatever has its place by now. When it can be taken again, neither the lock screen nor the last news of the page have it any more, also when no `restored` says so because another ride is still lost. The phase does not tell: on a ride of one stop the alert to get off comes before it is sure that the traveller is on board. One that was wrong is given again when it is time.
- **It is time** by the departure of now. Less than three minutes of delay are not told, but "Parti ora" and "sta arrivando" go away when that leaves more than a minute, because a prediction goes back and forth by half of one. They are heard again when it is time, unless it was for less than a minute that it was not.
- **Minutes** until something happens are cut, as on the page of a stop: with 100 seconds left there is one. The length of a walk or of a change is rounded.
- **One truth about the rides.** Times, states and the ways to change them are those of `Journey.updated(with:)`, the same as on the page of an open journey. The guide adds what only it knows: how late the vehicle is on which the traveller sits, by the positions. A train that goes on as another ride takes that delay along when only the timetable knows that ride. It also knows which rides are left and when the traveller is at the stop, and `BackendClient.news` has a form that takes both from it.
- **The timetable alone takes no vehicle away.** Five minutes after its time the next departure takes the place of a ride, and the one before can still come: who gets on it is followed. When nothing follows it, the traveller goes on waiting and other ways are looked for. Only a vehicle seen beyond the stop, a cancellation, or a walk that is too long ends that. This lasts twenty minutes: who comes to the stop later, or more than a minute after the time of a ride that they were told on board to lose, needs another way. A departure more than two hours later is not the next one: after the last bus of the evening it is the first one of tomorrow. What is told once is told again of a ride that was given up and that they wait for after all.
- **A cancellation is taken back.** When the ride runs again, or calls at the stop again, and the traveller can still be there, the loss goes and the guide leads to it: `restored`, as loud as the bad news was, because they may have walked away. One answer is enough, as for the cancellation, and a second one is told again. Too late for it, only the reason of `alert` changes. A ride that gave way to the next departure comes back at the stop only, where the backend has it among the other departures: it is not asked for any more. It has to be live, because a server that has just started knows of no cancellation.
- **So is a loss by the times.** A later ride is lost when two answers have three minutes too few for it. The second one counts only ten seconds after the first: in doubt the app asks at once for the other departures too, and that answer has the same data. The loss lasts as long as those times do, and with enough time again the guide says `restored`. On board, where the arrival wavers with each position, that takes three minutes to spare: with less, whether they are in time after all shows at the next stop. Those three minutes come from new times in the feed, or from another vehicle: a late bus that arrives after the next one had taken its place. Each answer with new times also measures the delay again from the last position, because the delay against the old times would move the arrival until the next position. A ride that they were too late for comes back too, when it leaves at least three minutes later than told and they can be there.
- **Two answers about the same ride.** One can be wrong, so a later ride that is canceled or lost, and a stop that is skipped on board, need two. Both must know something new of the ride that it comes from: the backend also answers when it has nothing of one of the rides, and what it then says of the others confirms nothing. Too little time for a change comes from two rides, often of two feeds. The guide keeps by how much the last answer has moved each ride, also when that leaves enough time: nearer to the change, or with a late bus, it can be too little. What was said only once does not count: the change is lost when there is too little time without that too. A tight change follows the same rule. Its limit is five minutes when only the backend calls it tight, because the next departure arrives much later, and one minute otherwise. For the vehicle under way the position is the second answer, once it has measured the delay after the first one.
- **Two rides are lost.** What can be taken again takes back only its own loss. The same answer says what else is lost, so that counts at once: its reason goes into `alert`, it is heard when nobody has heard it yet, and what is offered stays. `restored` is only said when nothing is lost any more.
- **Another stop to get off at.** When two answers skip the stop of the traveller, the ride goes to the last stop before it, or to the first one after it, with an alert and a search from the vehicle. Who got off after their stop is led on foot from where they are, up to two kilometres. Farther away another journey is needed.
- **Other journeys.** Up to three: for who cannot go on as planned, or five minutes faster than what is left, after the next departure has taken the place of a ride. One goes away by itself when nobody could be at its first stop in time any more, by the same rule with which a ride of the plan is missed, when the vehicle under way is too near to its stop, or when it is not faster any more. The stop that the instruction names to who has passed theirs is never too near. When the last one goes and one is needed, the guide looks again from there. It also does after 90 seconds, before their times are too old to count as live: `needs.rides` are those of the journey under way, so nobody else would hear of a cancellation. What is offered stays until the answer is there. None with a shared or an own vehicle.
- **A choice on board.** A journey that goes on in the vehicle under way has the ride in another place of its legs. What was said of the stop to get off at goes along, by the run and the stop, so the same stop is not told again and another one is. All else was said of the journey before.
- **Lost before it begins.** On board and at the stop the ride of that moment goes on while a later one is lost, and the instruction says both. Who has not left yet has nothing to go on with: `isLost` holds for them as after a `loss`, the instruction is the one of a lost journey, and `leaveNow` waits until the ride can be taken again. Little time for one change does not hide that a ride after it is lost.
- **Off the plan and back.** Who got on another vehicle, as the bus of the other direction, was never seen on board of the ride, and it still leaves from its stop: "Sono sceso" leads back there, as far as somebody walks. At that stop nothing is lost any more, and no more at the stop of the next ride for who got off too early.
- **An answer looks ahead.** What was measured before "Sono sceso", or before the choice of a place on foot, is no reason against it: a boat that has just stopped was fast until then. Only a vehicle that goes on with them for 80 m along the line, as nobody walks, takes "Sono sceso" before the right stop back. After a tap by mistake that is some seconds on a bus, and up to a minute on a boat.
- **The app sleeps.** After 20 seconds without an event the guide takes nothing for granted. It first finds the traveller again, with what it knew before: the delay of the vehicle, since when they waited or walked, how far they had got. Found on the same vehicle, the ride just goes on: what was said belongs to the ride and its stop, not to the moment in which the guide has found them. So no alert is heard twice, and the one for the last stop still comes. Found where they were or on the way to the stop, a ride that was lost is still lost. It asks when two places are as likely. So the events must go on while a guidance runs, also when nobody moves.
- **No signal.** On board the clock goes on, and the alert to get off says that it is not sure. Underground nothing says that the traveller got on: a minute after the departure of a train without a number, who had the time to be there is on board by the clock, from one line to the next. Who comes later takes the next departure in the same way, also when it is too late for the change after it. A position is needed only before the first ride: nobody is put on a train who was not seen on the way to it, or whom all the coarse positions of a minute show away from its line. After a ride the walk counts from where it starts, not from a position that is kilometres back, and not from the end of a pause. "Sono a bordo" says that the vehicle has left between the last moment at the stop and now, at its own time when that is between the two: so a train that they took earlier is followed too. The first position after 30 seconds is looked at as after a pause, when it fits only a place after the ride.
- **Bad positions.** Those older than 10 seconds, or coarser than 100 m, count for nothing. What is said loudly needs the speed of a vehicle after the error of the positions is taken off, and good positions take it back. Three in a row on another part of the line put the vehicle there.
- **No answer.** For a search that fails there is nothing to send: after a minute the guide asks anew, from where the traveller is then. The news of the rides can stay away for long, and a note says how old the times are.
- **Saved** as JSON with a version, at any moment: 20 to 500 kB, in 5 ms at most on a Mac. After each message, and at least every ten seconds: what is older than 20 seconds when the app starts again is a pause. A guidance of more than 12 hours ago is not taken up again.
- **The start.** `Guide.opens` says from when on: an hour before the departure.
- **The end.** `isOver` is true at the arrival, or half an hour after the time of it, counted from where the traveller is: on a late train the last bus of the plan can be long gone. It is never more than two hours and a half after the best known times, because a phone at home beside the line looks like a train that stands. Then nothing is needed any more, above all no position.
- **A journey with a shared vehicle** has no guidance.

Its tests are the travellers of the web app, with the same errors of their positions, on the same five plans. The two engines were also compared second by second on 1,032 simulated journeys, with pauses, lost signals, delays, cancellations and wrong taps: 5 million events, with the web app as it was on 24 December 2026. Before the rows of the table from "Hai passato la tua fermata" on were corrected here, a copy of the web engine with the others in it was equal in 1,006 to the millimetre, and the rest was explained. Now four of five say the same at the same time, and the others something else, or at another time. Without the message of another arrival, which the web engine does not have: it comes in every fourth journey, and with it three of five say the same. As many travellers arrive as before. With random errors on each journey (late and doubled events, clocks that jump, impossible positions, skipped stops, taps at any moment, a restart every 200 events) the guide never stops, and a saved one goes on exactly as the other.

| Where | Web | Here | Why |
| --- | --- | --- | --- |
| A path that goes back over itself, as at a pier | The place on it comes from rounding, and the second corner is often not told | The first place that is not behind the traveller | Nobody turns back |
| Another journey is chosen on a late vehicle | Its delay counts twice until the next answer | Once | The backend finds it with the delay in it |
| Another journey is chosen while the news of the rides are under way | They give their times to the new one, also those of another stop to get off at | They are taken only for a ride with the same two stops | The last time of an answer is that of the stop where the ride ends |
| Another journey is chosen on board after the alert to get off, with the same stop | The alert is heard again | It is not | What was said knew the ride by its place in the journey |
| "Sono sceso" comes a moment after the guide has seen it | The walk that has just begun is left out | No effect | It is already so |
| A ride whose real-time data ends after its departure | The timetable, after two minutes | The last times that were known | As on the page of the journey |
| A pause between the alert that comes a stop earlier and the last stop | "Scendi alla prossima" does not come any more. After the stop "Hai passato la tua fermata" is heard again | It comes, and that is heard once | The marks were those of the phase, and a pause begins a new one |
| No position for a while, and the app is awake | Not looked at: "Non prendi il..." to who comes out of the underground | As after a pause, when the ride seems to be over | A page in a pocket sleeps and is then looked at anew, this app is to stay awake |
| A railway that its feed draws with a few points | Nobody is ever far from it: after a pause, who waits for a late bus can be on the train to come | Half of the way to its nearest stop does not count, the rest does | The real line is not farther away than that |
| The clock of the phone jumps ahead | Goes on | As after a pause | The events are the only clock that the guide has |
| A vehicle of a line that is not known yet as a whole | On the part from the traveller's stop: one on its way there can count as gone | Not looked at until the line is there | A line can end where it starts |
| "Hai passato la tua fermata" from bad positions | 9 of 34 are wrong, and 6 of them stay to the end | 3 of 28, all taken back within a minute and a half, none of the right ones missing | An urgent sound that is wrong is worse than none |
| One position with an error of 95 m, on a part of the line a kilometre ahead | The right road is off the route for minutes, and the alert to get off is not given again | Found again after three positions, and what was said of the stop is forgotten | One position can always be wrong |
| The clock of the phone is set back | No position counts until it is where it was | Nothing that was noted is later than now | The same |
| No signal from the stairs of the underground on | Still on foot, and no alert to get off | On board by the clock, on the next train for who comes late | On an iPhone in a pocket that is every journey by metro |
| "Sono sceso" between two lines of an underground | The walk counts from the last position, before the first ride, and is kilometres long | The planned walk, from now | Nobody was seen since then |
| "Sono a bordo" without a signal | The minutes that they have waited are the delay of the vehicle, below zero | The vehicle has left between the last moment at the stop and now | The alert to get off came as much too early |
| The last bus is five minutes late, and nobody says it | "Risulta passato", and another way is needed | The traveller goes on waiting | It is on its way, and nothing else is |
| Who walks 200 m down the road of a bus that has left, and sits down there | "Sei a bordo?" every five minutes | Once, then the next departure | Over a minute somebody who stands still gets nowhere, a bus in a jam does |
| The vehicle under way skips the stop of the traveller | Nothing, and "Scendi alla prossima" for a stop that is not served | An alert with another stop | Only the guide knows that they are on board |
| The bus of the other direction, and "Sono sceso" | Taken as off at the right stop: nine kilometres on foot | Back to the stop, for the next departure | Nobody was seen on board of the ride |
| The last bus of the evening is missed | The first one of tomorrow takes its place, without a sound | Another way is looked for, and it is heard | Nobody waits eleven hours at a stop |
| Off after a stop that was passed | "Sei sceso prima della tua fermata?" to the end | On foot from there, and "Sei arrivato" | They have done what the alert said |
| A late train, and the last ride of the plan is gone for half an hour | It asks for nothing any more | It goes on until the train is there | The app ends the guidance then, before the alert to get off |
| A stop that is skipped by one answer, then only answers about the next ride | The second one confirms it, and the ride ends somewhere else for good | Only one about the same ride does | One answer can be wrong |
| A ride that was canceled runs again | "Serve un altro percorso" until they say that they are on board | Back to the wait for it, and it is heard | They stand at its stop |
| The arrival moves by three minutes or more, by what the feed says or by where the vehicle is | Not said | Said once, only on the page | A tram lost ten minutes on the way, and the journey ended forty minutes later without a word |
| A later ride is lost before they leave, and nothing takes its place | "Parti ora", with an arrival that nobody reaches | "Serve un altro percorso" | It led them to the bus, and hid that they had to choose |
| Its times are good again. Or the ride that they were too late for leaves later | Lost until they are at the stop | Taken back, and it is heard | One wrong prediction hid the last connection of the evening |
| Little time for the next change, and a ride after it is lost | Only the change is looked at | The loss comes first | "Parti ora" for a journey that does not go on |
| It is time to leave | Stands on the page as every other instruction | Has to be done at once, as getting off | It is heard, and a low panel rises for it |
| The departure moves by two minutes after "Parti ora", or after "sta arrivando" | The alert stays, while the page counts again. Nothing is heard when it is time | It goes, and is heard again then | The page and the lock screen say the same |
| "Sono sceso" at a stop before theirs, as the boat has just stopped | Taken back within seconds, by the speed before the tap | It stays, until the boat goes on with them | The traveller is always right |

Nothing of it was tried in the street. Known limits, of both: no alert for the next stop on a crossing of one or two minutes; "Perdi il..." can be wrong for who walks faster than the plan, and here the ride comes back only at the stop; who waits 80 to 150 m from the point of a station can be taken as on board after a pause. Underground without a signal the alert follows the known times. On a train that is late it comes too early, and so it does for who has just missed one and is at the stop within a minute. Who catches one that they should have missed hears it for the next train. Who takes the train before the one of the plan, as many do where one leaves every three minutes and the guide has them there four minutes before, hears it only after their stop. "Sono a bordo" corrects the last two, so the page can say that this answer helps where there is no signal.

### The session

| Part | What it has |
| --- | --- |
| `GuidanceService`, one for the app | The session, or none. Starts, ends, and takes up again what an earlier process left |
| `GuidanceSession`, one journey | The `Guide`, what the page shows, and the questions to the backend that are under way |
| `GuidancePositions`, in `App/Location` | A location manager of its own, also in the background: every position, as exact as the phone can, while lists want one every ten metres |
| `GuidanceAlerts` | The notifications, and what iOS allows of them |
| `GuidanceCard` | The Live Activity: starts, changes and ends it, with its words |
| `GuidanceFile` | `guidance.json` |
| `GuidanceMap` | What the map looks at in each phase, and the vehicle of the ride |
| `GuidanceTrack` | The file with which the journey can be played again. Only for who switches it on |
| `GuidanceTexts`, `GuidanceMessages` | All the words, from the values of the engine: those of the page, and those of what the guide says by itself |
| `GuidanceWays`, `GuidanceStops` | The same for the rows of other journeys and of the stops that are left |

- **On the main actor.** A second of the engine takes 0.02 ms on a Mac, also with 7,000 points of path, so an actor of its own would only bring an order to protect.
- **One place changes the guide**, `take`. It compares what the page shows with what it showed before, and sets it only when it differs: a page that reads the guide would be drawn again each second. For the same reason the words are made there and not in the views. An age or a time that stops being live is then right within a second too.
- **"Annulla" takes back the answer, and nothing else** (`Uncorrected`). The guide is a value, so the one of before the tap goes on beside the other for a minute, with every event that comes. It knows what the backend has told of the rides since then and where the traveller is, so nothing is looked for anew. What the other one has told of a lost ride, or of a stop that is left out, counts as heard. The alert to get off comes when it is due for this one: better twice than not at all. An alert that only that one has given is heard with "Annulla", if it is still true. It lives in the memory only: after a new launch within that minute there is no "Annulla", because the file would have to hold a second state of up to 500 kB for it.
- **Another journey** is an event as every tap. The page has the journeys that the guide offers and gives one of them back: when the guide has it no more, nothing happens. The session stays, with its file and its track, and forgets what belongs to the old journey: the last news, which knows its rides by their place, and what the map has shown.
- **Questions** follow `needs`, once a second, never two of a kind at the same time. After a choice the one about the rides ends at once and the new ones are asked for. The guide takes nothing from an answer about another ride either, also when it is the same run to another stop (`Ride.ID`). The news of the rides are asked at once when other rides are needed, else at the interval that the guide says. A search that fails for now is tried again after ten seconds. When the server refuses it for good, the guide hears that there is no way.
- **Saved** at each step of the journey, with each alert and every ten seconds, off the main thread, one change of the file after the other. Two changes do not wait for their turn: the first state is there before the page opens, and the end takes the file away at once. They need 3 and 0.1 ms on a Mac, on the main thread. A state that is still to be written then finds that its guidance has ended, and brings no file back. The first line is ours: the route, for the name of the destination, the card, and the arrival, which tells whether somebody can still count on a guidance that cannot go on. The state of the engine follows.
- **The map** follows a page that goes on by itself through `MapContent.focus`: the traveller, or an area, with the number of the step that it belongs to. Another number moves the map in any case, the same one only while `MapModel.isWhereAsked` says that nobody has moved it since. New paths move nothing there, as they do on the other pages.
- **Taken up again in `App.init`**, before anything asynchronous: a session of the background that is not taken up at once ends. `AppServices` needs no view. Who started the app, the system or a person, nobody can tell, so the guidance goes on in both cases.
- **The end** stops the positions, the questions, the file and the notifications at once. The session stays for its page, which can still be open: "Sei arrivato" goes away when the traveller leaves it. A new address of the server ends it too, because the ids of the rides are those of the old one.
- **Not for the own vehicle.** `Guide.opens` is `nil` for a journey with it: the engine knows the pace of who walks and of who rides a train, not that of a bicycle, and who drives has a navigator.
- **In a simulator** `scripts/travel.py` moves the phone along the journey that the app guides: it reads the saved state, walks, waits for the time that the app knows, and rides.

### The track

What fails in the street can only be repaired when the journey can be played again, and the guide needs nothing for that but its events and their times. So `GuidanceTrack` writes them, with "Registra i viaggi guidati" in the settings, one JSON object a line (`TrackLine`):

- **Head:** when, to where, the version of the app. The page with the list reads only this line.
- **Start:** the journey and the request as they were.
- **One line for each event** as the guide got it, with the time that it got with it: positions with their accuracy and the time of their measurement, news, trips and journeys of the backend as our types, taps, choices of a place or of a journey, "Annulla". A line with nothing but its time is a tick. All of them are there, 80 kB an hour, because what lasts for some seconds counts.
- **What came out of it:** the messages with their level, and the phase, the leg and the loss when they change. The replay needs none of it: it is there to be compared.
- **A new launch:** the time of the saved state with which the guide went on. Who plays the track goes back to that second, so a guide that was corrected in the meantime can be tried on the same journey.
- **Battery and Low Power Mode** every five minutes.

A line is written when it comes, by one task off the main thread: the system can stop the app at any moment. An hour is about 1.2 MB, most of it positions. To play it: `Guide(journey, from: request, at:)` with the first line, then `take(event, at:)` with each of the others. With the same engine all the messages come at the same seconds. That program and the tracks are not in the repository, because a track says where somebody was.

It is in a folder that no backup takes, no log has any of it, and nothing sends it: only the share sheet of the system, from the page of the recordings. The switch counts at each line: off, the file ends there, and with the guidance. A file that has ended is read only, so a later launch does not go on with it, also with the recording on again: what is played after a hole is not the journey that was made.

### In the pocket

"When in use" is enough, and there is no push server. The reasons and the measures behind them are in [live-guidance-ios.md](research/live-guidance-ios.md).

- **Three things together keep it alive.** `CLLocationManager` keeps the app awake, also when no position comes, as in a tunnel or at a stop. `CLLocationUpdate.liveUpdates` gives nothing that is used: only with it does iOS start the app again after a stop. `CLBackgroundActivitySession` makes both sure. They live from "Avvia" to the end, or until the traveller takes the permission away.
- **An alert is a local notification**, always, also with the app in front: one way, that Siri can read and that vibrates as people know it. There is one identifier. A new message of level `alert` is given with its sound and takes the place of the one before. Else the words of `Guide.alert` are compared after each event with the last ones: gone, the notification is removed; there again without a message, it is given in silence; others, they change in silence. The words count and not only the alert: "Scendi alla prossima" names the next ride with its time, and that moves.
- **A silent change replaces only what is still there** (`deliveredNotifications`): for iOS each change is a new notification, also for who has cleared the one before, and it brings one that was seen back to the lock screen. For that reason the page of the guidance takes the alert away when it comes in sight. The change waits for five seconds, and the next one cancels it: when somebody sets off, the minutes on foot can be others five times in ten seconds.
- **Only once.** What was said is in the saved state, which is written right after each alert. Not before it: a process that is stopped between the two would lose the alert, and this way the next one only gives it again. The first second of the session gives what was due in the gap, and before it looks at the lock screen. An alert that stands there with the same words was heard. One with older words is changed in silence, as every other, and who has cleared it does not get it back.
- **The safety net** is a second notification, for in three minutes, put off every 30 seconds. It comes when nobody does that any more. With the arrival it is taken back at once, a minute before the session ends: who has read "Sei arrivato" closes the app. When another version of the app cannot read the state, it comes at once.
- **Without the notifications** the page opens by itself for an alert. They can be switched off on the way, and the app reads that only when it comes to the front. So it remembers of each alert that the page was not in sight, and decides then.
- **Time sensitive** needs an entitlement that a free account cannot sign, so it is off in the repository: `APP_ENTITLEMENTS` in `Local.xcconfig` turns it on. The code is the same: without it iOS takes the alert for a normal one, and the page says that a Focus silences it.
- **An Info.plist of one's own** in `Local.xcconfig`, as for a phone that needs another one, must have what the guidance added to `App/Info.plist`: `NSSupportsLiveActivities`, without which there is no card; `UIBackgroundModes` with `location`, without which iOS stops the app at "Avvia"; the purpose "Guidance", without which nobody with only the approximate position is asked for the exact one; and the longer text of the permission.

Tried on 25 December 2026 on a locked simulator with iOS 27.0 and `scripts/travel.py`, on night boats and buses of the real server, each once:

| What happens | What came |
| --- | --- |
| 15 minutes without a touch | 933 positions, none more than 3 seconds after the last. "Parti ora" in the second it was due |
| `kill -9` on board | A new process after 0.6 s, 4 s without a position. The alert to get off came when it was due |
| The app is installed again on the way | A new process after 0.7 s, 5 s without a position, nothing is lost |
| Another version is installed, which cannot read the state | "La guida si è fermata. Avviala di nuovo dal viaggio." after 2 seconds, once |
| The phone is switched off and on | iOS started the app again by itself, and the guidance went on, with its alert. A real phone is locked then, and before it is unlocked for the first time the state cannot be read: the guidance goes on when the app is opened. To be tried |
| Swiped away | iOS does not start it again. "La guida si è fermata" came 3 minutes after the last second of the guidance. Opened again, it was at the right step within a second |
| 5 and a half minutes without a position, on board | The app went on. "Preparati a scendere" came by the clock, and nothing twice when the signal was back |
| The permission is taken away on foot | The app sleeps, and the safety net tells it after 2 and a half minutes. With the app open it goes on by the clock, and with the permission given back by the position |
| A ride of one stop, of 2 minutes | "Scendi alla prossima" 77 seconds before the stop |
| The arrival, nobody touches the phone | A minute later the position is off, and iOS suspends the app within 2 seconds. The same after "Termina" |

- **iOS starts a stopped app with the next position**, not before: on a simulator that nobody moves it stays away, and the safety net says so.
- **iOS keeps the order** of what is given and taken back. But an alert that is taken back in the same millisecond stays: 15 of 15 with the app in front, none after 5 ms. So the removal is made again with each renewal of the safety net.
- **The lock screen cuts a title** after some 35 letters. "Parti ora per il battello N delle 02:12" lost its time, and "Preparati a scendere: Libertà Santa Chiara" the name to look for, so times and names of stops are under the title, where several lines fit.

A simulator has no motor, no silent switch, no real Focus, no battery and no real errors of a position: what is felt in a pocket only a phone can tell.

### The card

A Live Activity without a push server: the app changes it itself, also with the phone locked, because the position keeps it awake.

- **Words and not values.** The app writes every word (`GuidanceAttributes`), from the same `GuidanceTexts` as the page. So there is one place that decides what is said, and the extension needs neither `Core` nor a catalog of texts. The longest one in the journeys of the tests has 500 bytes. At 4 KB iOS drops a change without an error.
- **It changes only when a word differs**, and after 60 seconds in any case, to say that the app is alive: 150 seconds after the last change iOS calls it old, and the extension shows the words for that, which it has had from the start. Minutes are written by the app: the counters of the system show seconds, and go on after the departure, when only the app knows whether the vehicle is late or gone.
- **One change after the other.** The calls of ActivityKit wait for another process, so they run off the main thread, in one chain of tasks as those of the file: no old text comes last, and none after the end.
- **One card for a journey.** Its id is in the file of the guidance. A new process takes up that card and ends all others. When it is gone, the traveller has removed it, and there is no second one. iOS also removes it when the app is updated, which cannot be told from that.
- **Only an app in front may start one.** A guidance that never had a card, because it was taken up in the background or cards were not allowed, gets it as soon as it can.
- **After eight hours iOS ends a card, and leaves it on the lock screen** for up to four more, with its last numbers: an ended card is never called old, and takes no change. So the app removes it with the next change. Tried with a card that the app had ended itself, not with eight hours.
- **The alert is not the one of the card**: a notification stays in the list, is read by Siri, and comes also without a card.
- `Config/Card.xcconfig` takes the signing from `Local.xcconfig`, and includes it before its own lines: that file can give the app another Info.plist, and the last line that applies counts. The version of both targets is in `Project.xcconfig`, because Apple wants an extension to have the one of its app.
- **With a free Apple account** the extension is a second identifier (`io.github.justcris654.transitmesh.card`) next to the one of the app. Such an account may register ten of them in seven days, and signs both for seven days. A Live Activity needs no entitlement and no group of apps. Nobody has signed it yet: the first build for a phone has to register it.

Tried on 25 December 2026 on a locked simulator with iOS 27.0, with `scripts/travel.py` and the real server, each once:

| What happens | What the card did |
| --- | --- |
| A bus, a walk and a boat, from 14 minutes before leaving to a minute after the arrival | 144 changes in 66 minutes, 2.2 a minute, where one a minute is the least. It went away with the guidance, while the app was in the background |
| An alert | Card and notification under each other, with the same instruction |
| `kill -9`, and nobody moves | "La guida si è fermata" within 3 minutes, half a minute before the notification. A tap on it started the app, and the same card was right again |
| `kill -9` on the way | iOS started the app again, and the same card went on |
| Swiped away, then opened again | The same as without a move |
| Removed by hand | It stayed away, also after a new process and with the app in front |
| Switched off in the settings, and on again | At once gone, and no other one for this journey. A guidance that had begun without a card got it 30 seconds after the return to the app |
| Another version is installed | iOS removes it. The guidance goes on without it |
| The phone is switched off and on | iOS showed it again and started the app, and the same card went on. While the state cannot be read, before the first unlock of a real phone, nobody ends it |

A screenshot of the simulator does not contain the island, a video of the device does. Next to the camera of an iPhone 18 Pro stands one narrow pill with the symbol and the number. On the locked screen it is a circle, and what stands in that was not seen. The display that is always on was seen. StandBy, a Watch and CarPlay were not, nor what the changes cost in battery.

## Budgets

Measured on a release build. A simulator tells whether the main thread is free, how many requests start and how much memory our data takes. Launch, frames and battery count only on a phone, which we do not have yet.

| What | Budget | Fails at |
| --- | --- | --- |
| Launch to first frame with map and panel | 400 ms on a phone | 600 ms |
| Saved places on the map after the first frame | 300 ms | 1 s |
| Touch to visible reaction | 100 ms | 250 ms |
| Tap on a stop to departures, good network | 500 ms, title at once | 1 s |
| Search key to results, good network | 400 ms with the 200 ms of waiting | 800 ms |
| "Vai" to journeys, good network | 1 s | 2 s |
| Main thread blocked | never more than 50 ms by our code | 250 ms |
| Hitches while moving the map over Rome | under 5 ms/s | 10 ms/s |
| The same with all the vehicles of Rome (release build, simulator, a December morning: 0.7 to 2.0 ms/s in nine runs of ten, main thread blocked 16 to 28 ms; in the other one 9.5 ms/s with a single block of 218 ms, on a busy Mac and never seen again; 1.5 % of CPU for 370 vehicles on a still map) | under 5 ms/s | 10 ms/s |
| Main thread for one update of 1,000 vehicles around Rome: a step, an answer, a first step after a move (95 of 100 took less than 1.3, 7.7 and 2.4 ms, with the 245 of a December noon a step 0.5 and an answer 2.1 ms) | 2, 10 and 4 ms | 50 ms |
| Memory added by our data to an empty map, all of Rome | 40 MB (an empty `MKMapView` alone was at 312 MB after a tour in the simulator) | 80 MB |
| Requests for a stop page | 1, and another one for live runs that are missing, or once when nothing leaves | |
| Requests while the map moves inside a loaded area | 0 | |
| Size to download | 20 MB | 40 MB |

The updates of the vehicles were measured on a busy Mac, so in CPU time of the thread, 5 runs of 68 seconds of each version in turns. Before December 2026 they took 2.3, 50 and 4.7 ms, with the 245 vehicles a step 0.7 and an answer 9.8. With so few there are only nine first steps after a move in a run, too few to say what 95 of 100 take: half of them took less than 0.9 ms before and take 0.4 now. The share that was saved should hold on a phone, the milliseconds do not. To measure them again: time `step()`, `view(for:)` and `vehicleLoader.onChange` with `CLOCK_THREAD_CPUTIME_ID` in a release build, while a local server plays the same recorded answers to both versions.

Signposts mark launch to map, query to results, tap to departures and answer to map features, so that Instruments shows them by name.

## Tests

- **Flows in `Core`** (Swift Testing, `swift test`, no simulator): the real client with recorded answers of the real backend, from the request to what the screen will show. One for each question: places, search, stop page, plan, trip, shared vehicles, failures.
- **Journeys in `Core`**: a simulated traveller makes a real plan second by second, and the test compares what the guidance said. Each one is a whole journey.
- **UI tests** (XCTest), with the recorded answers in their own bundle, because an app in the simulator may not read the folders of the Mac, and with settings and files of their own (`TestHooks`), so that they neither find nor leave anything in the app: from the home to a stop, from a search to a journey detail and back, without a network. Each one ends with the accessibility audit of the page.
- **By hand**: VoiceOver on every new page, the largest text, dark mode, a phone on its side.

Recorded answers come from open feeds only, with a script that makes them again.

## Accessibility

Every row is one element with one sentence. Everything that the map shows is also in the panel. On a phone held upright VoiceOver reads the map before the panel: `ContainedMap` gives it only our markers and the link of Apple, not the streets and shops, which were ten to twenty elements and went away under the focus. Text styles only, no fixed heights; at accessibility sizes the rows become vertical. The colour of a line is always next to its name, and its text colour is computed when the contrast is lower than 4.5:1. Moves of the camera follow "reduce motion". The answer to a search is announced once, also when it is a failure: the focus is still on the question. While the traveller types it comes only after two seconds without a letter, and waits for the name of the key. A refresh never moves the focus, and announces only what changes an open journey: a cancelled ride, a lost change, a new platform, once each.

## Privacy

Position only while the app is used, asked with a tap. A guidance uses it from "Avvia" to its end, also with the screen off, and says so before iOS asks; there is no other moment in which the app measures it in the background. It stays on the phone, in the state of the guidance, which is deleted at the end. It goes to our two servers, the backend and the one for the addresses, to find what is near or another way, and nowhere else. The news of the rides are asked without it. Where the own vehicle was left goes to the backend, only in a search that uses it. A track of a guidance is written only for who switches it on, and leaves the phone only when they share it. No analytics, no third parties. `PrivacyInfo.xcprivacy` declares UserDefaults. The label of the App Store depends on what the server keeps: today its logs hold no coordinates, no client address and no ids of a request at the default level (read in the code by the author of the backend, December 2026). Who runs the public server, and any proxy in front of it, must confirm this before a publication.

## Dependencies

| Package | Why | Weight |
| --- | --- | --- |
| `apple/swift-protobuf`, without its optional parts | Messages of the API | About 0.8 MB compressed |

Anything new needs a reason in this table. More than 5 MB needs a very good one.
