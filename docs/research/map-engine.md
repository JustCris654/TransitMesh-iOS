# Map engine

Research date: 2026-12-23. Test setup: Xcode 27.0, Swift 6.4, iOS 27.0 simulator (iPhone 18 Pro) on an Apple M4 Max.
Each claim is marked with its source: **[measured]** by us on throwaway prototypes, **[seen]** in our screenshots,
**[licence]**, **[docs]**, **[source]** code, **[issue]**, **[forum]**, **[opinion]**.

## Recommendation

**Use MapKit through `MKMapView` in a `UIViewRepresentable`. Do not use the SwiftUI `Map`. Keep MapLibre Native as the fallback.**

1. **The SwiftUI `Map` cannot handle this scene.** With the stops of Rome it lost 230 to 630 ms of every second to hitches while the map moved, even when it was given only the stops in view. `MKMapView`, with the drawing approach described below, lost 0 to 5 ms. [measured]
2. **MapLibre moves most smoothly** (no hitches, half the memory), but `MKMapView` is within our budget of 5 ms/s. When the map is still and vehicles are moving, `MKMapView` uses about a quarter of the CPU that MapLibre uses. [measured]
3. **Address search decides.** Our backend finds stops, not addresses. Apple's search is free, needs no key and found all five Italian addresses that we tried (from a Mac) [measured], but its results may be shown on a map only if the map is Apple's [licence]. MapLibre would need an address search of our own.
4. MapKit needs no tile server and no style to maintain, and adds nothing to the app size.

**After this research** the project owner chose our own geocoder (Pelias), so reason 3 no longer applies. The choice rests on reasons 1 and 4, on VoiceOver support and on CPU usage with a still map. The section on Apple's licence below explains why we did not adopt Apple's search.

Any of these would be a reason to reconsider the choice: an offline base map becomes a requirement; the [checks on a real phone](#checks-on-a-real-phone) fail; address search comes from our own backend (this has since happened with Pelias, and did not change the choice). To keep the option open, only one folder may import MapKit for drawing, and the rest of the app uses our own types (stops, vehicles, lines, camera). An app that uses Apple's address search must also use Apple's map: in that case, replacing the map would also mean replacing the search.

## Measurements

The data comes from the development backend: 7,041 stops in Rome, 39,461 in the North East, about 1,120 vehicles with two real positions each, and one journey from Venice to Rome (1,800 to 6,500 characters of geometry for each leg).

### Moving the map

Scenario: Rome, all stops and the journey, 24 s of scripted pan and zoom (zoom 10.5 to 16.5, one camera change per frame) at 60 Hz. Values are the median of 3 runs. "Hitches" is Apple's hitch time ratio: milliseconds of hitch time per second. Zoom levels in this document refer to 512 px tiles.

| Variant | Vehicles | Hitches, ms/s | Worst frame | Main thread busy, mean / p95 | CPU of the app | Memory after |
|---|---|---|---|---|---|---|
| SwiftUI `Map`, all stops | no | 634 | 5,591 ms | 37 / 15 ms | 88% | 516 MB |
| SwiftUI `Map`, stops in view from zoom 13 | no | 230 | 232 ms | 12 / 32 ms | 64% | 349 MB |
| `MKMapView`, one view for each stop | no | 175 | 59 ms | 13 / 33 ms | 64% | 343 MB |
| `MKMapView`, with `clusteringIdentifier` | no | 486 | 272 ms | 27 / 132 ms | 92% | 395 MB |
| **`MKMapView`, dots in an overlay, views at close zoom** | no | **0** | 17 ms | 5.0 / 7.7 ms | 38% | 316 MB |
| MapLibre 7.1, circle and symbol layers | no | 0 | 17 ms | 2.7 / 6.2 ms | 22% | 180 MB |
| SwiftUI `Map`, all stops, all vehicles | yes | 895 (2 runs, a third did not finish in 60 s) | 10,145 ms | - | 98% | 449 MB |
| SwiftUI `Map`, stops and vehicles in view | yes | 543 | 307 ms | 29 / 117 ms | 88% | 351 MB |
| **`MKMapView`, overlay, vehicles in view, 10 Hz** | yes | **2.8** (1.4 to 2.9) | 35 ms | 5.6 / 8.9 ms | 42% | 350 MB |
| MapLibre, vehicles in view, 15 Hz | yes | 0 (0 to 1) | 17 ms | 3.1 / 7.1 ms | 27% | 177 MB |

An empty `MKMapView` on the same path lost 10 and 31 ms/s in two single runs, because of pauses of 150 to 210 ms that our code does not cause. Such pauses can occur in any MapKit run. Clusters are slower than plain views because MapKit recomputes the collisions at each zoom level.

### Data updates, launch, memory and size

| | SwiftUI `Map` | `MKMapView` as recommended | MapLibre 7.1 |
|---|---|---|---|
| Replace 7,041 stops, main thread | 3 ms | 4 ms | 27 ms |
| Replace 39,461 stops, main thread | 11 ms | 12 ms | 122 ms (features can be built off the main thread) |
| Vehicles moving, map still: CPU of app + render server | not measured | **10 Hz: 5%; 30 Hz: 15%** | 10 Hz: 20%; 30 Hz: 39% |
| Map still, nothing moving: CPU | under 1% | under 1% | under 1% |
| Launch to first map, new city / repeated | 1.9 / 1.8 s | 1.8 / 1.8 s | 1.7 / 1.6 s |
| Launch to complete map, new city / repeated | 2.5 / 2.3 s | 2.6 / 2.4 s | 1.8 / 1.7 s |
| Memory before the map is moved, North East loaded | 120 MB | 104 MB | 276 MB |
| Added to the app (arm64, unpacked / zipped) | 0 | 0 | 8.0 / 3.2 MB |

All values are [measured]. Launch times were read from a screen recording in six cities (6 first launches, 12 repeated launches) and include about 0.5 s of system animation. The prototypes request the map before anything else, over a fast connection.

### Limits of these measurements

- A simulator uses the processor and the GPU of the Mac. **GPU time, heat, battery, 120 Hz and the memory limit of a phone are unknown.** The ranking of the variants should hold; the absolute values will not.
- The camera was moved by code, not by a finger. For SwiftUI we moved the `MKMapView` that `Map` contains, so that the SwiftUI state did not change on every frame.
- The Mac was also doing other work (load 9 to 36 on 14 cores). Differences under 3 ms/s are not significant.
- Battery: CPU usage is the only indication. MapLibre redraws the whole map for each step of a vehicle; MapKit moves only the views. While the map itself moves, MapKit costs more. [measured, and opinion on what follows for the battery]

## Other criteria

| | `MKMapView` | MapLibre Native |
|---|---|---|
| Appearance | Native, subdued with `.muted`, dark mode included [seen] | Ours to design; the ready-made styles are visually heavier and show city names in English ("Rome", "Venice") until the style is changed [seen] |
| Venice | Calli (the narrow streets) are drawn, few names, many shops [seen] | Better: calli, buildings and bridges, most names [seen] |
| Transit stops of the base map | Hidden with `MKPointOfInterestFilter(excluding: [.publicTransport])`; thin ferry lines remain [seen] | Hide the layer `poi_transit` of the style [seen] |
| Dots | Tiles of the overlay: sharp when still, briefly scaled during a zoom [seen] | Always sharp, size grows with zoom [seen] |
| Labels of our stops | Views; we have to resolve collisions | Built in, with collision handling |
| Tap | Views: system selection. Dots: nearest stop in our index, 0.003 ms [measured] | `visibleFeatures(in:)`, 0.003 ms [measured] |
| VoiceOver | Views are accessibility elements with name and role: 18 at zoom 16 [measured]. Dots are not | **Nothing from our layers**: only annotations and layers of a Mapbox source get elements [source: `MLNStyle.mm`, `MLNMapView.mm`]. A 15-line subclass gave 73 elements at zoom 14.5 and 7 at zoom 16 [measured] |
| Panel over the map | `layoutMargins`: camera, logo and "Legal" move up [seen] | `contentInset`: the same [seen] |
| Offline | Other apps cannot download map areas [forum]. Our lines may disappear when there is no base map [forum, not verified] | Cache of 50 MB [docs], areas can be downloaded |
| Swift 6 | `MKMapView` is isolated to the main actor, no warnings [measured] | Compiles in Swift 6 mode with `@preconcurrency` on the delegate; no concurrency annotations in the headers [measured] |
| Maintenance | Ships with iOS, no public bug list | Very active: 7.0 on 2026-10-28, 7.1 on 2026-11-25, 14 stable releases in 2026; 56 open iOS issues [issue tracker] |
| Licence, cost | Developer agreement, free, no key, unpublished limits | BSD-2-Clause; tiles are a separate matter |

The SwiftUI wrapper of MapLibre (`swiftui-dsl`, BSD-3-Clause, 0.29) has not reached 1.0; we would write our own representable there too. [opinion]
Google Maps and Mapbox need an account and a key, which the project brief excludes.

### Tiles for MapLibre, if we ever need them

| Source | Terms |
|---|---|
| OpenFreeMap | Free, no key, "no limits on the number of map views or requests", commercial use allowed; "as-is", no guarantee, can stop "at any time without notice". Offline areas allowed up to 3,000 tiles and 50 MB each. Attribution required, MapLibre adds it. [licence, terms of 2026-12-19] |
| Protomaps | One file per area, OpenStreetMap attribution. Using their download directly is "discouraged": copy it to our own storage. [docs] |
| tile.openstreetmap.org | Raster only, a User-Agent of our own, 7 days of cache, "Offline use is not permitted", access can be withdrawn. Not suitable for an app that is meant to grow. [licence] |
| vector.openstreetmap.org | Best effort, offline download prohibited, no heavy use. [licence] |

## Licence findings

Text: [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), read on 2026-12-23. This is our reading, not legal advice.

**May results of `MKLocalSearch`, `MKLocalSearchCompleter` or Apple geocoding be shown on a map that is not Apple's? No.** "Map Data" is "any content, data or information provided through the Apple Maps Service including, but not limited to, [...] latitude and longitude coordinates, [...] points of interest". Attachment 6, section 2.4:

> Your Application, website, or web application may display the Map Data only as permitted herein, and when displaying it on a map, You agree that it will be displayed only on an Apple map provided through the Apple Maps Service. Further, You may not surface Map Data within Your Application, website, or web application without displaying the corresponding Apple map provided through the Apple Maps Service (e.g., if You surface an address result through the Apple Maps Service, You must display the corresponding map with the address result).

The agreement also has consequences when the map is MapKit:

- **Address results need the Apple map on the screen** (2.4). Our map is always visible, which satisfies this. Take care with full-height panels, widgets and Live Activities: an address from Apple must not appear there without the map.
- **Saved places** (2.5): "Map Data may not be cached, pre-fetched, or stored by You or Your Application [...] other than on a temporary and limited basis". Place IDs are exempt [docs: "Identifying unique locations with Place IDs"], but in our test none of the five addresses had one [measured]. So do not store Apple's coordinate for "Casa" (home). Store one of these instead: the text typed by the traveller, to be searched again; a point chosen on the map; the position of the phone; or one of our stops.
- **No bulk use** (2.2), and no other database built from the results.
- **The logo and "Legal" must stay visible** (2.1 and 4). The panel must increase the layout margins of the map.
- **Live guidance** (3.3.3 F iii): with any map engine, apps that use location for real-time guidance need this text in their licence: "YOUR USE OF THIS REAL TIME ROUTE GUIDANCE APPLICATION IS AT YOUR SOLE RISK. LOCATION DATA MAY NOT BE ACCURATE."
- The same clause (3.3.3 F iii) allows for our own data on an Apple map; we are responsible for its alignment.
- **Limits:** Apple may limit requests (2.7). `MKError.loadingThrottled` exists [docs]; the threshold is not published. One developer reports 50 searches a minute on macOS [forum]. Debounce typing.
- **Our data sources:** `GetInfo.attributions` returned 67 texts "that a map of this data must show". That is too many for a corner of the map: put them on a "Fonti dei dati" (data sources) page, one tap from the map.

With MapLibre, addresses would come from our own server, for example Photon (OpenStreetMap data, Java 21, dumps by country). The public Nominatim forbids search-as-you-type; the public Photon gives no guarantee. [docs, licence]

## How to draw the stops

Keep one index in memory (a grid of map points, immutable, `Sendable`) and draw it in two ways.

| Zoom | Area on screen | What we show | Rome, maximum number of stops on one screen |
|---|---|---|---|
| below 11 | Region | No stops; the journey if there is one. Stations only, once the backend can identify them | 4,400 to 6,900 |
| 11 to 13 | City | Dots of 1 to 2 pt in the overlay, no border, not tappable | 590 to 4,400 |
| 13 to 15 | District | Dots of 3 to 4.5 pt with a white border; a tap selects the nearest within 22 pt | 60 to 590 |
| from 15 | Street | One view for each stop in the visible area plus a 25% margin: 24 pt badge with icon, name, selection, VoiceOver. The overlay becomes transparent | under 65 |

**What we fetch.** Request fixed cells, not the visible rectangle. A cell is a tile of zoom 11 (about 14.5 km wide in Rome). The fullest had 2,374 stops, about 140 KB, so a cell always fits in one page of `ListStopsInBbox` (limit 5,000). A phone screen touches at most 6 cells at zoom 11, and 1 to 4 at street level. Keep cells on disk (they change with the timetable), so that moving inside a known area sends no requests. Fetch from zoom 11, 250 ms after the map stops, a few cells at a time.

**Places, not stops.** The prototype drew individual stops and guessed their modes, because `ListStopsInBbox` does not return them. The backend has since added `ListPlacesInBbox`. A place is the group of stops that a traveller sees as one. The call returns places with their modes and number of lines, rail first and then those with the most lines, at most 1,000 per page. As a result, a cell can need two pages, and there are about 40% fewer dots than in the numbers above. Below zoom 11, the first page of a large area contains the places to show.

**Vehicles.** Use one view for each vehicle in the visible area, from zoom 12. Do not use one 15 s `UIView.animate` on `coordinate`: when the map moves during the animation, vehicles land up to 31 pt from their correct position (median 5 pt) and stay there until the next response [measured]. Instead, compute the position from the last two responses and set it 10 times a second, only for the vehicles in view. The error is under 1 pt when the map is still, and this uses less CPU than the animation (5% against 17%) [measured]. Stop the timer when nothing moves or the app is in the background. With Reduce Motion, jump to the new position at each response.

**Journey.** Use two `MKPolylineRenderer` per leg: a 9 pt casing and a 6 pt line in the colour of the leg, both with round caps. Draw all casings first, then the coloured lines. Walking legs are dotted. In dark mode a white casing stands out well. In light mode it is hardly visible on roads, so use a darker shade of the line colour there [seen]. While a journey is open, lower the opacity of the stops overlay.

**Base map.** Use `MKStandardMapConfiguration(emphasisStyle: .muted)`. If only `.publicTransport` is excluded, the map is full of restaurants and hotels, so include a short list instead (hospitals, museums, parks, universities, airports) [seen, opinion].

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

- New stops: insert the new overlay, then remove the old one. The opposite order makes the dots flicker.
- `mapViewDidChangeVisibleRegion`: query the index for the visible area and add or remove only the difference. Never call `removeAnnotations(all)`.
- Render the images of badges and lines once and cache them by key. Set `collisionMode = .none` and `displayPriority = .required`, otherwise MapKit hides views.
- Set `map.insetsLayoutMarginsFromSafeArea = false` and put the height of the panel in `layoutMargins.bottom`.
- `updateUIView` compares versions of the data and does nothing if they are equal.

## Risks

1. **Memory.** After the scripted run MapKit was at 316 to 350 MB in the simulator; our limit for "all of Rome" is 350 MB. An empty map was already at 312 MB, so our stops are not the cause and we cannot reduce it much. MapLibre: 180 MB.
2. **There is no offline base map**, and our lines may disappear with it. During live guidance in tunnels, the text in the panel must be sufficient without the map.
3. **Apple controls the platform**: the appearance, search limits and licence can change, and an iOS release can introduce bugs that we cannot fix.
4. **Dots are invisible to VoiceOver** below zoom 15. The panel must list the stops of the visible area (already a rule of the architecture).
5. **The overlay and the views swap at zoom 15.** We saw no gap, but only in still screenshots; check it by hand.
6. **MapKit does not cover other platforms.** An Android app would need its own map in any case.

## Checks on a real phone

Do these before other screens depend on the map, on the oldest phone we support:

- [ ] Hitches while panning and zooming by hand over Rome, with stops and vehicles on, at 60 and 120 Hz (Instruments, Animation Hitches). Target under 5 ms/s, limit 10.
- [ ] Memory after 5 minutes of use, and after a memory warning.
- [ ] Airplane mode: which parts of the map remain, and **whether polylines and dots are still drawn**. If not, decide what live guidance shows.
- [ ] Battery and heat: 30 minutes of live guidance with the screen on, and the traveller's position and the vehicles moving.
- [ ] VoiceOver: order and number of elements from zoom 15, selection, focus when views appear and disappear. Also with the SwiftUI layer around the map (our count was made by code, not with VoiceOver on).
- [ ] Launch with a slow mobile network and an empty cache.
- [ ] The swap at zoom 15 and the sharpness of the dots during a slow pinch.
- [ ] `MKLocalSearchCompleter` with fast typing: when does it return `loadingThrottled`?

If the first two fail, build the same scene with MapLibre on the phone before continuing.

## Sources

- Apple: [agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), [Place IDs](https://developer.apple.com/documentation/mapkit/identifying-unique-locations-with-place-ids), [MKOverlayRenderer](https://developer.apple.com/documentation/mapkit/mkoverlayrenderer), [loadingThrottled](https://developer.apple.com/documentation/mapkit/mkerror/code/loadingthrottled).
- Apple forums: [search limit](https://developer.apple.com/forums/thread/760867) (read). [Offline maps](https://developer.apple.com/forums/thread/765857) and [overlays offline](https://developer.apple.com/forums/thread/727375): the pages did not open, so we know them only from search results.
- MapLibre: [releases](https://github.com/maplibre/maplibre-native/releases), [source](https://github.com/maplibre/maplibre-native), [SwiftUI wrapper](https://github.com/maplibre/swiftui-dsl), [report on VoiceOver](https://github.com/StoDevX/AAO-React-Native/issues/8651).
- Tiles: [OpenFreeMap terms](https://openfreemap.org/tos/), [Protomaps downloads](https://docs.protomaps.com/basemaps/downloads), [OSM raster policy](https://operations.osmfoundation.org/policies/tiles/), [OSM vector policy](https://operations.osmfoundation.org/policies/vector/).
- Addresses: [Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/), [Photon](https://github.com/komoot/photon).
