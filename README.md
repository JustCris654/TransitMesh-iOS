# TransitMesh for iOS

A native iPhone and iPad app for [TransitMesh](https://github.com/JustCris654/TransitMesh), a public transport journey planner that you host yourself. The app shows stops and departures on a map, plans journeys across operators and guides you along the way. It is written in SwiftUI and needs iOS 26 or later.

Before you try it:

- The interface is in Italian only, and the app is designed for use in Italy.
- You need your own TransitMesh backend. This project does not provide a public server.
- The app is not on the App Store. You build it with Xcode.

<table>
  <tr>
    <td width="20%"><img src="docs/images/home.webp" alt="Map of Piazzale Roma in Venice in muted, warm colours, with the traveller next to a boat stop. The panel below lists the next departures from the stop, 50 m away. Each departure is a block in a pale tint of the colour of its line, with the minutes in large figures and the clock times."></td>
    <td width="20%"><img src="docs/images/stop.webp" alt="Departures from the P.le Roma stop in Venice in order of time, on blocks in the tint of each line: blue for line 6, red for line 2, green for line 5.2."></td>
    <td width="20%"><img src="docs/images/journey.webp" alt="Journey from Mestre to the Lido: a bar with the length of each leg, then a regional train on a grey block, a 12 minute transfer and water bus 6 on a blue block."></td>
    <td width="20%"><img src="docs/images/walking.webp" alt="Live guidance on the walk between the two rides. The map is tilted by 45 degrees and shows the buildings in 3D: a dotted path leads out of the station towards the Grand Canal. The instruction says to turn right into Fondamenta Santa Lucia in 20 m."></td>
    <td width="20%"><img src="docs/images/guidance.webp" alt="Live guidance on water bus 6 in Venice. The map shows the route of the boat along the Giudecca Canal, with the traveller on it. The page is in the pale blue of the line, and the instruction says to get off at the Lido in 6 stops."></td>
  </tr>
  <tr>
    <td>Departures nearby</td>
    <td>A stop</td>
    <td>A journey</td>
    <td>Guidance on foot</td>
    <td>Guidance on board</td>
  </tr>
</table>

<sub>Screenshots of the iPhone 18 Pro simulator, 30 December 2026, shown on Apple's 3D model of the phone. The data are the recorded responses of the tests, with their times moved to the time of the screenshot. Base map: Apple Maps. Walking routes: © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) (ODbL). Rail timetables: Trenitalia S.p.A. / CCISS MMTIS, GTFS by deryclem/trenitalia-gtfs ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)). Transit data for Venice: ACTV S.p.A. / Comune di Venezia ([IODL 2.0 / CC BY](https://actv.avmspa.it/sites/default/files/Regolamento%20COdiVE_open_data.pdf)). TransitMesh processed and modified the data.</sub>

## Features

- **Nearby departures.** The home page lists the next departures around you, grouped by stop, and refreshes every 30 seconds. Without location access you can still use your saved stops, the search and the map.
- **Stops and trips.** A stop page lists the departures from all platforms and both sides of the road, sorted by line or by time. A trip page lists every stop with its predicted times and shows the vehicle on the map. Real-time and scheduled times are marked differently, and outdated data shows its age.
- **Search.** One field finds stops, stations, addresses and places of interest. You can save your home, your workplace and favourite stops.
- **Journeys.** Leave now, choose a departure time or set a latest arrival time. You can exclude modes of transport and limit walking and transfers. An open journey keeps its times up to date, warns about cancellations and missed connections, and lists alternative departures by the same operator for each ride.
- **Round trips.** Choose how long you need at the destination. The planner ranks the complete trips and offers other returns for each outbound journey. Live guidance checks the way back when the arrival changes. Round trips require a backend with `PlanRoundTrip`. One-way planning works with earlier servers.
- **Bicycles, scooters and cars.** Journeys can include shared vehicles or your own bicycle, kick scooter or car. Your bicycle can come on board where the timetable allows it. The app can remember where you parked.
- **Map layers.** Turn on real-time vehicle positions and shared vehicles, or hide modes of transport that you do not use.
- **Live guidance.** The app tells you when to leave, where to turn, when your vehicle is coming and where to get off. If a ride is canceled or missed, it moves you to the next departure or suggests other journeys. Alerts work with the screen locked, and a Live Activity shows the current step on the lock screen and in the Dynamic Island. Journeys with a shared vehicle or your own vehicle cannot be guided.

Which of these you see depends on your backend. For example, real-time positions need a feed that publishes them.

Live guidance has been tested mainly on simulators, with simulated travellers, and has not yet been validated on real journeys. Vibration, battery use and positioning in a pocket or underground still need testing on a phone. Do not rely on it as your only reminder to get off.

## Requirements

- A Mac with Xcode 27, the version used for development. Earlier versions have not been tested.
- A running TransitMesh backend with timetables for the area you want to use. For Italian data, start with one of the backend's [Italian example deployments](https://github.com/JustCris654/TransitMesh/blob/main/docs/deploy.md#italian-example-deployments), which run in Docker Compose: 10 networks in the north-east, or 44 across Italy. To load other timetables, follow its [setup guide](https://github.com/JustCris654/TransitMesh/blob/main/docs/index.md).
- Optional: a [Pelias](https://pelias.io) geocoder for addresses and places of interest. Without it, the search finds only stops and stations.

## Setup

1. Clone the repository and create your local configuration. Git ignores `Config/Local.xcconfig`.

   ```sh
   git clone https://github.com/JustCris654/TransitMesh-iOS.git
   cd TransitMesh-iOS
   cp Config/Local.example.xcconfig Config/Local.xcconfig
   ```

2. Set the server addresses in `Config/Local.xcconfig`. The example expects both servers on your Mac, the backend on port 8080 and Pelias on port 4000. Write `//` as `/$()/`, because `//` starts a comment in this file format.

   ```
   SERVER_URL = http:/$()/127.0.0.1:8080
   ADDRESS_SERVER_URL = http:/$()/127.0.0.1:4000
   ```

3. Open the project, select the `TransitMesh` scheme and a simulator with iOS 26 or later, then run it.

   ```sh
   open TransitMesh.xcodeproj
   ```

   To build from the command line instead:

   ```sh
   xcodebuild build -project TransitMesh.xcodeproj -scheme TransitMesh \
     -destination 'generic/platform=iOS Simulator' -derivedDataPath build -quiet
   ```

4. Give the simulator a location inside the area that your backend covers, because a new simulator has none. This one is Piazzale Roma in Venice, which both Italian example deployments cover:

   ```sh
   xcrun simctl location booted set 45.4384,12.3190
   ```

   Then tap "Mostra le partenze vicino a te" (show departures near you) in the app and allow location access.

You can also change the backend address in the app, under Impostazioni (settings) > Sviluppo (development).

### Run on an iPhone

Add your team to `Config/Local.xcconfig`:

```
DEVELOPMENT_TEAM = <your team ID>
CODE_SIGN_IDENTITY[sdk=iphoneos*] = Apple Development
```

A bundle identifier can belong to only one team, so replace the ones in `Config/App.xcconfig` and `Config/Card.xcconfig` with your own. The identifier of the `Card` extension must start with that of the app.

On a phone, `127.0.0.1` is the phone itself. Use the address of your Mac on the local network instead, and make sure that both servers accept connections from other devices. The Italian example deployments of the backend do, but its setup guide starts the backend on `127.0.0.1`, which only the Mac can reach. Allow local network access when iOS asks.

iOS accepts plain `http` only on the local network. Use `https` for any other server.

A free Apple account is enough, including for the Live Activity, but the app stops opening after seven days and you have to install it again from Xcode. You need a paid Apple Developer account only for time-sensitive notifications, which let guidance alerts sound during a Focus. To enable them, uncomment `APP_ENTITLEMENTS` in `Config/Local.xcconfig`.

## Code overview

| Folder | Content |
| --- | --- |
| `App` | Screens, map, navigation and the live guidance session |
| `Card`, `CardContent` | The Live Activity extension and the data that it shares with the app |
| `Core` | A Swift package with the domain rules, the backend client and the live guidance engine, independent of the interface |
| `UITests` | UI tests of the main flows, with recorded responses |
| `Config` | All build settings |

The app talks to the backend with gRPC-web over `URLSession`. SwiftProtobuf is the only third-party dependency. The map uses MapKit.

The package tests need neither a simulator nor a server. `scripts/check.sh` also checks the formatting and builds the app.

```sh
swift test --package-path Core
scripts/check.sh
```

To learn more or contribute, start here:

- [Product](docs/product.md): every screen and flow, and what is out of scope
- [Design](docs/design.md): the interface rules, based on Apple's Human Interface Guidelines
- [Architecture](docs/architecture.md): decisions, alternatives, measurements and known limits
- [Research](docs/research/): the evidence behind those decisions
- [AGENTS.md](AGENTS.md): commands, project structure and coding rules

## Privacy

- The app has no accounts, advertising or analytics.
- It asks for your location only after you tap a button that needs it, and uses it only while you use the app. During live guidance it also uses your location with the screen off, until guidance ends.
- Your location goes to the backend and the address server that you configured, to find what is nearby or plan a journey. The location of a parked vehicle goes to the backend only for journeys that use that vehicle.
- The app sends the servers only what a request needs, such as search text, a stop, or the origin and destination of a journey.
- The base map comes from Apple Maps, so the phone also requests map data from Apple for the areas that you view. If you tap the button for driving directions, Apple Maps opens with the coordinates of the place where the drive ends.
- The phone stores your saved and recently used places, the location of a parked vehicle, cached stops and departures, your settings, the last map area and the open pages with their journey. It also stores the state of live guidance, which is deleted when guidance ends.
- After a guided trip out, the round-trip page stays on the phone so you can reopen the return during your visit. It contains the arrival time and planned routes, without your location history. It expires an hour after the planned arrival back.
- You can record guided journeys for testing. Recording is off by default, and a recording leaves the phone only if you share it.

What the servers log is up to whoever runs them. For details, see [Privacy](docs/architecture.md#privacy) in the architecture document.

## Licences

The source code is released under the [GNU General Public License v3.0](LICENSE). The licence does not cover transit data, maps, addresses or the iPhone in the screenshots, which have their own terms:

- The tests contain excerpts of open datasets. Their sources and licences are listed with the [recorded responses](Core/Tests/BackendTests/Recorded/README.md) and the [recorded plans](Core/Tests/GuidanceTests/Plans/README.md).
- If you run your own backend, you choose the data. Read the backend's guide to [data licences](https://github.com/JustCris654/TransitMesh/blob/main/docs/data-licences.md) first. The app shows the credits that the backend provides under Impostazioni > Fonti dei dati (data sources).
- The address credits on that page are fixed in [`SourcesScreen.swift`](App/Screens/Settings/SourcesScreen.swift). Change them if your Pelias server uses other data.
