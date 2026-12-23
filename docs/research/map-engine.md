# Map engine

Research of 2026-12-23. Xcode 27.0, Swift 6.4, iOS 27.0 simulator (iPhone 18 Pro) on an Apple M4 Max.
Each claim says where it comes from: **[measured]** by us on throwaway prototypes, **[seen]** in our screenshots,
**[licence]**, **[docs]**, **[source]** code, **[issue]**, **[forum]**, **[opinion]**.

## Recommendation

**Use MapKit through `MKMapView` in a `UIViewRepresentable`. Do not use the SwiftUI `Map`. Keep MapLibre Native as the second choice.**

1. **The SwiftUI `Map` does not hold this scene.** With the stops of Rome it lost 230 to 630 ms of every second while the map moved, also when it got only the stops in view. `MKMapView`, drawn as described below, lost 0 to 5 ms. [measured]
2. **MapLibre moves best** (no hitches, half the memory), but `MKMapView` is inside our budget of 5 ms/s, and with the map still and vehicles moving it uses about a quarter of the CPU. [measured]
3. **Addresses decide.** Our backend finds stops, not addresses. Apple's search is free, needs no key and found all five Italian addresses that we tried (from a Mac) [measured], but its results may be shown on a map only if the map is Apple's [licence]. MapLibre would need an address search of our own.
4. MapKit needs no tile server, no style to maintain and adds nothing to the app size.

**After this research** the owner chose a geocoder of our own (Pelias), so reason 3 no longer counts. The choice stands on reasons 1 and 4, on VoiceOver and on the CPU with a still map; what is said below about Apple's licence is why Apple's search was not taken.

What would change the choice: an offline base map becomes a requirement; the checks on a real phone (end of this page) fail; address search comes from our own backend. To keep the way open, only one folder may import MapKit for drawing, and the rest of the app speaks in our own types (stops, vehicles, lines, camera). Address search is tied to the map: replacing one means replacing the other.

## Numbers

Data from the development backend: 7,041 stops in Rome, 39,461 in the North East, about 1,120 vehicles with two real positions, one journey Venice to Rome (1,800 to 6,500 characters of geometry for each leg).

### Moving the map

Rome, all stops and the journey, 24 s of scripted pan and zoom (zoom 10.5 to 16.5, one camera change for each frame), 60 Hz. Median of 3 runs. "Lost" is hitch time, as Apple defines it. Zoom levels on this page are those of 512 px tiles.

| Variant | Vehicles | Lost ms/s | Worst frame | Main thread busy, mean / p95 | CPU of the app | Memory after |
|---|---|---|---|---|---|---|
| SwiftUI `Map`, all stops | no | 634 | 5,591 ms | 37 / 15 ms | 88% | 516 MB |
| SwiftUI `Map`, stops in view from zoom 13 | no | 230 | 232 ms | 12 / 32 ms | 64% | 349 MB |
| `MKMapView`, one view for each stop | no | 175 | 59 ms | 13 / 33 ms | 64% | 343 MB |
| `MKMapView`, with `clusteringIdentifier` | no | 486 | 272 ms | 27 / 132 ms | 92% | 395 MB |
| **`MKMapView`, dots in an overlay, views when near** | no | **0** | 17 ms | 5.0 / 7.7 ms | 38% | 316 MB |
| MapLibre 7.1, circle and symbol layers | no | 0 | 17 ms | 2.7 / 6.2 ms | 22% | 180 MB |
| SwiftUI `Map`, all stops, all vehicles | yes | 895 (2 runs, a third did not end in 60 s) | 10,145 ms | - | 98% | 449 MB |
| SwiftUI `Map`, stops and vehicles in view | yes | 543 | 307 ms | 29 / 117 ms | 88% | 351 MB |
| **`MKMapView`, overlay, vehicles in view, 10 Hz** | yes | **2.8** (1.4 to 2.9) | 35 ms | 5.6 / 8.9 ms | 42% | 350 MB |
| MapLibre, vehicles in view, 15 Hz | yes | 0 (0 to 1) | 17 ms | 3.1 / 7.1 ms | 27% | 177 MB |

An empty `MKMapView` on the same path lost 10 and 31 ms/s in two single runs, because of pauses of 150 to 210 ms that are not ours: such pauses can fall in any MapKit run. Clusters are slower than plain views: MapKit computes the collisions again at each zoom.

### The rest

| | SwiftUI `Map` | `MKMapView` as recommended | MapLibre 7.1 |
|---|---|---|---|
| Replace 7,041 stops, main thread | 3 ms | 4 ms | 27 ms |
| Replace 39,461 stops, main thread | 11 ms | 12 ms | 122 ms (features can be built off the main thread) |
| Vehicles moving, map still: app + render server | not measured | **10 Hz: 5%; 30 Hz: 15%** | 10 Hz: 20%; 30 Hz: 39% |
| Map still, nothing moving | under 1% | under 1% | under 1% |
| Launch to first map, new city / again | 1.9 / 1.8 s | 1.8 / 1.8 s | 1.7 / 1.6 s |
| Launch to finished map, new city / again | 2.5 / 2.3 s | 2.6 / 2.4 s | 1.8 / 1.7 s |
| Memory before the map is moved, North East loaded | 120 MB | 104 MB | 276 MB |
| Added to the app (arm64, unpacked / zipped) | 0 | 0 | 8.0 / 3.2 MB |

All [measured]. Launch is read from a screen video in six cities (6 new, 12 repeated starts) and includes about 0.5 s of system animation. The prototypes ask for the map as the first thing, over a fast line.

### What these numbers do not say

- A simulator uses the processor and the GPU of the Mac. **GPU time, heat, battery, 120 Hz and the memory limit of a phone are unknown.** The order of the variants should hold; the absolute values will not.
- The camera was moved by code, not by a finger. For SwiftUI we moved the `MKMapView` that it holds inside, so that its state did not change at each frame.
- The Mac was also doing other work (load 9 to 36 on 14 cores). Differences under 3 ms/s mean nothing.
- Battery: the only hint is CPU. MapLibre draws the whole map again for each step of a vehicle; MapKit moves only the views. While the map itself moves, MapKit costs more. [measured, and opinion on what follows]

## The other criteria

| | `MKMapView` | MapLibre Native |
|---|---|---|
| Look | Native, quiet with `.muted`, dark mode free [seen] | Ours to design; the ready styles are heavier, names of cities in English ("Rome", "Venice") until the style is changed [seen] |
| Venice | Calli drawn, few names, many shops [seen] | Better: calli, buildings and bridges, most names [seen] |
| Stops of others | Hidden with `MKPointOfInterestFilter(excluding: [.publicTransport])`; thin ferry lines stay [seen] | Hide the layer `poi_transit` of the style [seen] |
| Dots | Tiles of the overlay: sharp when still, scaled for a moment during a zoom [seen] | Always sharp, size grows with zoom [seen] |
| Labels of our stops | Views, we solve collisions | Free, with collisions |
| Tap | Views: system selection. Dots: nearest stop in our index, 0.003 ms [measured] | `visibleFeatures(in:)`, 0.003 ms [measured] |
| VoiceOver | Views are elements with name and role: 18 at zoom 16 [measured]. Dots are not | **Nothing of our layers**: only annotations and layers of a Mapbox source get elements [source: `MLNStyle.mm`, `MLNMapView.mm`]. A subclass of 15 lines gave 73 elements at zoom 14.5 and 7 at zoom 16 [measured] |
| Panel over the map | `layoutMargins`: camera, logo and "Legal" move up [seen] | `contentInset`: the same [seen] |
| Offline | No download for other apps [forum]. Lines may vanish without base map [forum, not verified] | Cache of 50 MB [docs], areas can be downloaded |
| Swift 6 | `MKMapView` is main actor, no warnings [measured] | Compiles in Swift 6 mode with `@preconcurrency` on the delegate; no annotations in the headers [measured] |
| Maintenance | With iOS, no public list of defects | Very active: 7.0 on 2026-10-28, 7.1 on 2026-11-25, 14 stable releases in 2026; 56 open iOS issues [issue tracker] |
| Licence, cost | Developer agreement, free, no key, unpublished limits | BSD-2-Clause; tiles are a separate matter |

The SwiftUI wrapper of MapLibre (`swiftui-dsl`, BSD-3-Clause, 0.29) is not at 1.0; we would write our own representable there too. [opinion]
Google Maps and Mapbox need an account and a key: excluded by the brief.

### Tiles for MapLibre, if we ever need them

| Source | Terms |
|---|---|
| OpenFreeMap | Free, no key, "no limits on the number of map views or requests", commercial use allowed; "as-is", no guarantee, can stop "at any time without notice". Offline areas allowed up to 3,000 tiles and 50 MB each. Attribution required, MapLibre adds it. [licence, terms of 2026-12-19] |
| Protomaps | One file for an area, OpenStreetMap attribution. Direct use of their download is "discouraged": copy it to our own storage. [docs] |
| tile.openstreetmap.org | Raster only, own User-Agent, 7 days of cache, "Offline use is not permitted", access can be withdrawn. Not for an app that wants to grow. [licence] |
| vector.openstreetmap.org | Best effort, offline download prohibited, no heavy use. [licence] |

## Licence findings

Text: [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), read on 2026-12-23. This is our reading, not legal advice.

**May results of `MKLocalSearch`, `MKLocalSearchCompleter` or Apple geocoding be shown on a map that is not Apple's? No.** "Map Data" is "any content, data or information provided through the Apple Maps Service including, but not limited to, [...] latitude and longitude coordinates, [...] points of interest". Attachment 6, section 2.4:

> Your Application, website, or web application may display the Map Data only as permitted herein, and when displaying it on a map, You agree that it will be displayed only on an Apple map provided through the Apple Maps Service. Further, You may not surface Map Data within Your Application, website, or web application without displaying the corresponding Apple map provided through the Apple Maps Service (e.g., if You surface an address result through the Apple Maps Service, You must display the corresponding map with the address result).

Consequences also with MapKit:

- **Address results need the Apple map on the screen** (2.4). Our map that never goes away does this. Watch full height panels, widgets and Live Activities: an address from Apple must not appear there alone.
- **Saved places** (2.5): "Map Data may not be cached, pre-fetched, or stored by You or Your Application [...] other than on a temporary and limited basis". Place IDs are exempt [docs: "Identifying unique locations with Place IDs"], but in our test none of the five addresses had one [measured]. So for "Casa" do not store Apple's coordinate: store the text typed by the traveller and search again, a point chosen on the map, the position of the phone, or one of our stops.
- **No bulk use** (2.2) and no other database made from the results.
- **Logo and "Legal" must stay visible** (2.1 and 4). The panel must raise the margins of the map.
- **Live guidance** (3.3.3 F iii): apps that guide in real time with the position need this text in their licence, with any engine: "YOUR USE OF THIS REAL TIME ROUTE GUIDANCE APPLICATION IS AT YOUR SOLE RISK. LOCATION DATA MAY NOT BE ACCURATE."
- Our data next to an Apple map is foreseen by the same section (iii); we answer for its alignment.
- **Limits:** Apple may limit requests (2.7). `MKError.loadingThrottled` exists [docs]; the number is not published. One developer reports 50 searches a minute on macOS [forum]. Wait for a pause in typing.
- **Our sources:** `GetInfo.attributions` returned 67 texts "that a map of this data must show". Too many for a corner: a page "Fonti dei dati", one tap from the map.

With MapLibre, addresses would come from our own server, for example Photon (OpenStreetMap data, Java 21, dumps by country). The public Nominatim forbids search while typing; the public Photon gives no guarantee. [docs, licence]

## How to draw the stops

One index in memory (a grid of map points, immutable, `Sendable`), two ways to draw it.

| Zoom | What it looks like | What we show | Rome, most stops on one screen |
|---|---|---|---|
| under 11 | Region | No stops; the journey if there is one. Stations only, once the backend can tell them | 4,400 to 6,900 |
| 11 to 13 | City | Dots of 1 to 2 pt in the overlay, no border, not tappable | 590 to 4,400 |
| 13 to 15 | District | Dots of 3 to 4.5 pt with a white border, tap takes the nearest within 22 pt | 60 to 590 |
| from 15 | Street | A view for each stop in view and 25% around: 24 pt badge with icon, name, selection, VoiceOver. The overlay becomes transparent | under 65 |

**What we fetch.** Fixed cells, not the visible rectangle: tiles of zoom 11 (about 14.5 km wide in Rome). The fullest had 2,374 stops, about 140 KB: always one page of `ListStopsInBbox` (limit 5,000). A phone screen at zoom 11 touches at most 6 cells, at street level 1 to 4. Keep cells on disk (they change with the timetable), so that moving inside a known area asks nothing. Ask from zoom 11, 250 ms after the map stops, a few cells at a time.

**Places, not stops.** The prototype drew the single stops and guessed their modes, because `ListStopsInBbox` has none. The backend has since added `ListPlacesInBbox`: places with modes and number of lines, rail first and then the busiest, at most 1 000 in a page. So a cell can need two pages, there are about 40 % fewer dots than in the numbers above, and under zoom 11 the first page of a large area is what to show.

**Vehicles.** A view for each vehicle in view, from zoom 12. Do not use one `UIView.animate` of 15 s on `coordinate`: when the map moves during it, vehicles land up to 31 pt from their place (median 5 pt) and stay there until the next answer [measured]. Compute the position from the two last answers and set it 10 times a second, only for those in view: error under 1 pt at rest, and less CPU than the animation (5% against 17%) [measured]. Stop the clock when nothing moves or the app is in the background. With Reduce Motion, jump at each answer.

**Journey.** For each leg two `MKPolylineRenderer`, all casings first, then the colours: 9 pt and 6 pt, round ends; dotted for walking. In dark mode a white casing stands out well; in light mode it is hardly visible on roads, so use a darker shade of the line there [seen]. While a journey is open, lower the opacity of the stops overlay.

**Base map.** `MKStandardMapConfiguration(emphasisStyle: .muted)`. With only `.publicTransport` excluded the map is full of restaurants and hotels: include a short list instead (hospitals, museums, parks, universities, airports) [seen, opinion].

### Patterns worth keeping

```swift
// Dots of all stops, drawn by MapKit on its own threads: only immutable data here.
final class StopsRenderer: MKOverlayRenderer {
  let index: StopIndex            // final class, Sendable, [cell: [stop]]
  override func draw(_ rect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
    let zoom = log2(Double(zoomScale) * MKMapSize.world.width / 512)
    let r = radius(zoom) / Double(zoomScale)              // constant size on the screen
    let path = CGMutablePath()                            // one path for each colour
    index.query(rect.insetBy(dx: -r * 1.5, dy: -r * 1.5)) {   // or dots are cut at the tile edges
      let p = point(for: $0.point)
      path.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
    ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath()
  }
}
```

- New stops: insert the new overlay, then remove the old one. The other order makes the dots blink.
- `mapViewDidChangeVisibleRegion`: ask the index for the visible area and add or remove only the difference. Never `removeAnnotations(all)`.
- Images of badges and lines are drawn once and kept by key. `collisionMode = .none` and `displayPriority = .required`, or MapKit hides views.
- `map.insetsLayoutMarginsFromSafeArea = false`, and the height of the panel goes in `layoutMargins.bottom`.
- `updateUIView` compares versions of the data and does nothing if they are equal.

## Risks

1. **Memory.** After the scripted run MapKit was at 316 to 350 MB in the simulator; our limit for "all of Rome" is 350 MB. An empty map was already at 312 MB, so our stops are not the cause and we cannot lower it much. MapLibre: 180 MB.
2. **No offline base map**, and our lines may vanish with it. For live guidance in tunnels the text in the panel must be enough without the map.
3. **Apple decides**: look, search limits and licence can change, and an iOS release can bring defects that we cannot fix.
4. **Dots are invisible to VoiceOver** under zoom 15. The panel must list the stops of the visible area (already a rule of the architecture).
5. **Overlay and views swap at zoom 15.** We saw no gap, but only in single pictures; check it with a finger.
6. **MapKit covers no other platform.** An Android app would need its own map in any case.

## To check on a real phone

Before other screens depend on the map, on the oldest phone we support:

- [ ] Hitches with a finger over Rome, stops and vehicles on, at 60 and 120 Hz (Instruments, Animation Hitches). Target under 5 ms/s, limit 10.
- [ ] Memory after 5 minutes of use, and after a memory warning.
- [ ] Airplane mode: which parts of the map stay, and **whether polylines and dots are still drawn**. If not, decide what live guidance shows.
- [ ] Battery and heat: 30 minutes of guidance with screen on, position and vehicles moving.
- [ ] VoiceOver: order and number of elements from zoom 15, selection, focus when views come and go. Also with the SwiftUI layer around the map (our count was made by code, not with VoiceOver on).
- [ ] Launch with a slow mobile network and an empty cache.
- [ ] The swap at zoom 15 and the sharpness of the dots during a slow pinch.
- [ ] `MKLocalSearchCompleter` with fast typing: when does it answer `loadingThrottled`?

If the first two fail, build the same scene with MapLibre on the phone before going on.

## Sources

- Apple: [agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), [Place IDs](https://developer.apple.com/documentation/mapkit/identifying-unique-locations-with-place-ids), [MKOverlayRenderer](https://developer.apple.com/documentation/mapkit/mkoverlayrenderer), [loadingThrottled](https://developer.apple.com/documentation/mapkit/mkerror/code/loadingthrottled).
- Apple forums: [search limit](https://developer.apple.com/forums/thread/760867) (read). [Offline maps](https://developer.apple.com/forums/thread/765857) and [overlays offline](https://developer.apple.com/forums/thread/727375): the pages did not open, we know them only from search results.
- MapLibre: [releases](https://github.com/maplibre/maplibre-native/releases), [source](https://github.com/maplibre/maplibre-native), [SwiftUI wrapper](https://github.com/maplibre/swiftui-dsl), [report on VoiceOver](https://github.com/StoDevX/AAO-React-Native/issues/8651).
- Tiles: [OpenFreeMap terms](https://openfreemap.org/tos/), [Protomaps downloads](https://docs.protomaps.com/basemaps/downloads), [OSM raster policy](https://operations.osmfoundation.org/policies/tiles/), [OSM vector policy](https://operations.osmfoundation.org/policies/vector/).
- Addresses: [Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/), [Photon](https://github.com/komoot/photon).
