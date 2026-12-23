# iOS foundations: what to decide before the first screen

Research date: 2026-12-23. Checked against Xcode 27.0 (27A266a), Swift 6.4 and the iOS 27.0 SDK.

Evidence labels: **[Apple doc]**, **[WWDC]** (session or tech talk), **[SDK]** (read in the interface files or headers of the installed SDK), **[measured here]** (throwaway project built on this Mac, then deleted), **[measured by others]**, **[report]** (a developer describes what happened to them), **[opinion]**. "Search extract" means I saw the text only in a search result, not on the page itself.

## Decisions

| # | Decision | Recommendation | Confidence |
|---|---|---|---|
| 1 | Architecture | Plain SwiftUI, one `@Observable` model per screen that has logic, no framework | High |
| 2 | Concurrency | Swift 6 mode. App module MainActor by default, package modules `nonisolated`. Approachable Concurrency on | High |
| 3 | Observation | Small models, row values computed before `body`, `Observations` only outside views | High |
| 4 | Navigation | One panel view, two containers: system sheet in compact width and regular height, side panel everywhere else. Test it first | Medium |
| 5 | Project | Hand-written `.xcodeproj` with buildable folders, plus one local package with two modules (`Domain`, `Backend`) | High |
| 6 | Dependencies and storage | Initialiser arguments from one composition root. One JSON file for favourites and recents | High |
| 7 | Tests | Flow tests in the package with `swift test`, no simulator. Three to five XCTest UI tests | High |
| 8 | Performance | First frame in 400 ms, no hang over 250 ms, hitches under 5 ms/s. Measured on a device only | High on numbers, none measured yet |
| 9 | Accessibility | A list for everything the map shows, text up to accessibility sizes, one audit test per screen | High |
| 10 | Language and time | String Catalog with `it` as source. Every time formatted with the feed's time zone, passed explicitly | High |
| 11 | Privacy and network | Manifest from the first commit, When In Use location asked on tap, `NSAllowsLocalNetworking` | High |
| 12 | Minimum iOS | **26.0**, with `if #available(iOS 27, *)` for sheet placement | Medium to high |
| 13 | Live guidance | The active trip lives outside the views and can start without UI | High |

Two things to do before writing screens:

1. **Update Xcode.** 27.1, 27.2 and 27.3 exist ([Apple doc](https://developer.apple.com/support/xcode/)). The iOS 27.1 SDK is needed for a full-screen app on the iPhone Duo ([WWDC, tech talk](https://developer.apple.com/videos/play/tech-talks/111461/)).
2. **Build a one-day prototype of map plus panel** (section 4). It is the only decision here with real doubt.

## 1. Architecture

**Recommendation.** Views read `@Observable` models directly. Add a model when a screen has loading, search, polling or decisions. A view that only shows values gets none. Rules that can be tested (sorting departures, joining real time with the timetable, trip progress) are plain functions and structs in `Domain`.

- Apple does not prescribe an architecture: "there's really no architecture that we expect you to adopt". It asks for views that are a projection of the data, and data that is robust and testable ([WWDC26 SwiftUI Group Lab](https://developer.apple.com/videos/play/wwdc2026/8006/)).
- Apple's concurrency advice points the same way. Find the boundary between UI and non-UI code, change state synchronously, and try to write the async part "without importing SwiftUI" ([WWDC25 266](https://developer.apple.com/videos/play/wwdc2025/266/)).
- Ice Cubes, a large open source SwiftUI app, says it uses "straightforward MVVM for most parts, there is no redux" ([README](https://github.com/Dimillian/IceCubesApp)) [report].

**Strongest alternative: TCA.** It gives uniform state changes and strong tests of effects. It loses here because it adds an external dependency and a second vocabulary for one developer. One author who built the same small app six ways found it the hardest to implement and "way overkill" at that size ([post, 2025-12](https://yaacoub.github.io/articles/swift-tip/one-swiftui-app-six-architectures)) [opinion, toy app]. I found no measured comparison from a large team, so this rests on fit, not on proof.

**Would change my mind:** several developers on the same screens, or bugs that keep coming from state changed in too many places.

## 2. Swift 6 concurrency

**Settings.**

| Module | Isolation | Settings |
|---|---|---|
| App and widget extension | MainActor by default | `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` |
| `Domain`, `Backend` | `nonisolated` (package default) | `.enableUpcomingFeature` for `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, `MemberImportVisibility` |

- Xcode 27's app template sets MainActor by default [SDK, template file]. The Swift team's advice is to turn it on "if everything in your module should be on the main actor" ([WWDC26 Swift Group Lab](https://developer.apple.com/videos/play/wwdc2026/8001/)).
- The proposal calls MainActor "the wrong default for many kinds of modules, including libraries that offer APIs" ([SE-0466](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md)). That is why network code gets its own module.
- In Swift 6 mode, Approachable Concurrency passes `NonisolatedNonsendingByDefault` and `InferIsolatedConformances` to the compiler, but not `MemberImportVisibility` [measured here]. Packages do not inherit project settings, so repeat the flags in `Package.swift`.
- Skip `ExistentialAny` and `InternalImportsByDefault` for now. They are style, not safety [opinion].

**The trap.** With these flags a `nonisolated async` function runs on the caller's actor. Called from the UI, it runs on the main thread. [measured here]:

| Function called from the main actor | Flag off | Flag on |
|---|---|---|
| `nonisolated func f() async` | background | **main thread** |
| `@concurrent func f() async` | background | background |

So decoding large answers, building map features and sorting thousands of stops must be marked `@concurrent`. Waiting for `URLSession` needs nothing. The semantics are in [SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md).

**Search while typing.** Use `.task(id: query)`: SwiftUI "cancels and restarts the task" when the value changes ([Apple doc](https://developer.apple.com/documentation/swiftui/view/task(id:name:executorpreference:priority:file:line:_:))).

```swift
.task(id: model.query) { await model.search() }

func search() async {
    do {
        try await Task.sleep(for: .milliseconds(250))
        let found = try await backend.stops(matching: query)
        try Task.checkCancellation()   // never show an old answer
        results = found
    } catch is CancellationError {
    } catch { failure = error }
}
```

`URLSession` reports cancellation as `URLError.cancelled`, so treat it like `CancellationError`. The page does not promise that the old task has ended before the new one starts, so the check after the `await` is needed.

**Caches.** One `actor` for data shared by several screens (stops by tile, lines). Store the running `Task` under its key, so two requests for the same tile become one. A cache used by one model is a plain property.

**Polling.** A loop inside `.task(id:)`: fetch, then sleep. Make the id a value with both the stop and `scenePhase == .active`. The loop then stops when the view goes away, when the stop changes and when the app leaves the foreground. Apple says the task is cancelled "after the view disappears", so a view covered by another may keep polling. This is for boards only; the active trip is different (section 13).

**Alternative: `nonisolated` by default everywhere.** Matt Massicotte argues that a MainActor default makes later concurrency harder to understand ([collected by Michael Tsai](https://mjtsai.com/blog/2025/11/20/no-mainactor-by-default/)) [opinion]. It loses because nearly all of the app module is UI. The package boundary covers the concern.

**Would change my mind:** `nonisolated` appearing all over the app module. Move that code to the package.

## 3. Observation

- A view depends only on the properties its `body` reads. Passing an object along creates no dependency ([Apple doc](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)).
- **Broad dependency.** If every row reads one shared array, one change runs every row's body. Apple's fix is one small model per row ([WWDC25 306](https://developer.apple.com/videos/play/wwdc2025/306/)). For us, a row gets `isFavourite: Bool`, not the favourites store.
- **Work in `body`.** Formatting there delays the frame. Compute it before display (same session). Format departure times and distances when the answer arrives.
- **Fast values in the environment.** Apple advises against geometry and timers there (same session). Map camera, heading and "minutes left" stay out of it. Countdown text goes in a small `TimelineView`.
- **`@State` is now a macro.** A class stored in it is created once, and this works back to iOS 17 ([WWDC26 269](https://developer.apple.com/videos/play/wwdc2026/269/)). A default value plus an assignment in `init` now silently keeps the default ([TN3211](https://developer.apple.com/documentation/technotes/tn3211-resolving-swiftui-source-incompatibilities-for-state-and-contentbuilder)). Older examples can fail in this way.
- **`Observations`** needs iOS 26 [SDK]. It delivers consistent snapshots and may skip values in between ([SE-0475](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0475-observed.md)). Use it where there is no view: model to map layer, or trip to Live Activity. Do not use it as an event stream.

## 4. Navigation: map with a panel

**Recommendation.** The map is the root and is never removed. All other content is one `PanelView` with one `NavigationStack`. Only its container changes:

| Space | Container |
|---|---|
| Compact width, regular height (iPhone portrait) | One system sheet, always presented, detents small / medium / large, `.interactiveDismissDisabled()`, `.presentationBackgroundInteraction(.enabled(upThrough: .medium))` |
| Everything else (iPad, iPhone landscape, open iPhone Duo) | The same `PanelView` in a fixed-width column beside or over the map, as a normal view |

Rules that make this safe:

- The path, selected stop, query and detent live in one `Router` model outside both containers. Rotating, folding or resizing then loses nothing.
- No tab bar. A sheet covers it. One project replaced its permanent sheet for this reason ([pull request](https://github.com/ViktorWill/TheDecisiveMoment/pull/28)) [report; its author says the new code was not run].
- The permanent sheet is never dismissed or used as a signal. Settings and similar screens are presented from inside the panel.
- Focusing the search field moves the panel to the large detent, so keyboard and list do not share half a screen.
- Choose the container by size class, never by device or orientation.

Why not a sheet everywhere:

- In compact height a sheet is full screen by default. Edge attachment is opt-in: `prefersEdgeAttachedInCompactHeight`, default `NO` [SDK, UIKit header]. In landscape the map would disappear.
- On the inner display of the iPhone Duo both size classes are regular and "sheets are centered" ([tech talk](https://developer.apple.com/videos/play/tech-talks/111461/)). A centred sheet covers the map.
- iOS 27 adds `.presentationPlacement(.leading)` [SDK]. It puts the sheet at the side on an open iPhone Duo, has no effect on a normal iPhone, and is "a preference, not a promise" ([Sarunw, 2026-10](https://sarunw.com/posts/presentation-placement-on-iphone-duo/)) [report]. Another developer saw it work on iPad in beta 5 ([post](https://x.com/SebJVidal/status/2086895697916248531)) [report, search extract]. It does not exist on iOS 26, so a side column is simpler than two behaviours.

Known problems to try in the prototype:

- On iPad with the iOS 26 beta, a Maps-style sheet left a gap below it ([thread](https://developer.apple.com/forums/thread/793027)) [report, search extract]. The side column avoids it.
- An alert from a nested sheet closes at once on iOS 26 ([thread](https://developer.apple.com/forums/thread/844462)) [report, search extract]. Show errors inline.
- Dismissing a sheet by swipe can hitch when the view behind it is expensive, seen on iOS 26.4 ([thread, Apple engineer replied](https://developer.apple.com/forums/thread/822769)) [measured by others].

**Strongest alternative: a custom panel everywhere.** One behaviour, full control. It loses because we would own the drag-to-scroll handover, keyboard, VoiceOver focus, reduced motion and the glass look. `inspector` and `NavigationSplitView` lose because they treat the map as a detail column, not as the background.

**Would change my mind:** the prototype fails on keyboard plus detent, on presenting a second sheet, or on the map's visible area following the panel. Then replace only the sheet container. Content and router stay.

**State restoration and deep links.** `Route` is a `Codable`, `Hashable` enum in `Domain` with identifiers only, never whole objects. Keep `[Route]` in `@SceneStorage` as JSON. A URL, a notification tap and a Live Activity tap all go through one function, `Route(url:)`. If the saved path does not decode, start empty.

## 5. Project structure and configuration

```
TransitMesh.xcodeproj/     one short project.pbxproj, rarely touched
App/                       buildable folder: screens, models, map, composition root
UITests/                   buildable folder
Config/App.xcconfig        in git
Config/Local.xcconfig      ignored by git
Core/Package.swift
Core/Sources/Domain/       types and rules, Foundation only
Core/Sources/Backend/      network, decoding, conversion to Domain
Core/Tests/                flow tests with recorded answers
LiveWidget/                later: extension that imports Domain only
```

**This works without XcodeGen or Tuist** [measured here]. I wrote a 36-line `project.pbxproj` by hand (`objectVersion = 77`, `PBXFileSystemSynchronizedRootGroup`, `XCLocalSwiftPackageReference`) with an app, a UI test target and a local package. It built with no generated files. Adding a Live Activity extension that shares its type with the app took it to 51 lines, and it still built.

| Measurement here, tiny project, so only a lower bound | Time |
|---|---|
| Clean build for the simulator | 7.3 s |
| Change in an app file | 1.5 s |
| Public API change in `Domain` | 2.7 s |
| `swift test` with one flow test, clean, on macOS | 8.5 s |

Details that cost time if unknown:

- With buildable folders, new files need no project change. The one exception to declare is `Info.plist`, in a `PBXFileSystemSynchronizedBuildFileExceptionSet`. Format background: [post by Tuist's author](https://pepicrft.me/blog/how-synchronized-groups-work-at-the-pbxproj-level/).
- An xcconfig inside a buildable folder is referenced with `baseConfigurationReferenceAnchor` plus `baseConfigurationReferenceRelativePath`.
- Set `ALWAYS_SEARCH_USER_PATHS = NO`, or every build prints a header map warning.
- `ActivityAttributes` can live in `Domain` inside `#if os(iOS)`. The macOS tests still pass.
- `swift test` works only while `Domain` and `Backend` compile on macOS. Keep UIKit, MapKit views and Core Location in the app.

**Why not a single target.** It is the strongest alternative, and simplest on day one. It loses on three points. Default isolation is set per module, so network code would be MainActor too. Nothing stops a view from importing wire types. Every test would need a simulator.

**Why not one package per feature.** Ice Cubes has 13 packages. For one developer this means more `public`, more manifests and more navigation plumbing. It also hides dead code, because the compiler does not warn about unused `public` symbols [opinion].

**Would change my mind:** app-file rebuilds over about 10 s, or a second app. Then move the largest feature into the same package.

**Server address.**

```
// App.xcconfig
SERVER_URL = https:/$()/example.org
#include? "Local.xcconfig"
```

- `$()` is needed because `//` starts a comment. With `#include?` a missing file gives no warning ([Apple doc](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project)). Both cases checked, with and without the local file [measured here].
- `Info.plist` holds `ServerURL = $(SERVER_URL)`. The value ends up readable in the built app, so it keeps an address out of git but is not a place for secrets.
- Runtime order: value in Settings, then `Info.plist`. A change rebuilds the backend client and clears caches. Release builds accept only `https`.

## 6. Dependencies and persistence

**Injection.** `App` creates one `AppServices` struct (backend, favourites, location, trip) and passes parts to models through initialisers. Use `.environment(...)` only for what many distant views need. A missing environment object fails at runtime ([Apple doc](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)); a missing argument does not compile. For the backend, inject the transport and keep the real client in tests, so decoding is tested too. Alternative: a dependency container. It loses because we would have about five services.

**Persistence: one JSON file** in Application Support, written atomically, with a `version` field, owned by one store. It holds favourites and recent searches. Store identifier, name and position, so the list works offline. If a file does not decode, rename it and start empty.

- UserDefaults: only for simple settings such as the server address.
- SwiftData, the strongest alternative: useful for queries, relations or sync, none of which we have. It adds schema migration. One developer reports data that no longer loaded on iOS 26.1 after a change in how an attribute is stored ([thread](https://developer.apple.com/forums/thread/806161)) [report, search extract].
- SQLite: right for an offline timetable, not for 50 favourites.

**Would change my mind:** iCloud sync, or thousands of records.

## 7. Tests

| Layer | Tool | Runs with | Amount |
|---|---|---|---|
| Whole flow: request, decode, rules, result | Swift Testing | `swift test` in `Core` | Most tests |
| Screens: search to board, plan to detail, offline | XCTest UI tests | Simulator | 3 to 5 |
| Accessibility audit | XCTest | Simulator | One per main screen |
| Launch and scroll metrics | XCTest `measure` | Device | 2 |

- UI and performance tests must be XCTest. In 2026 Apple still says "UI automation and performance testing APIs are only available in XCTest" ([WWDC26 267](https://developer.apple.com/videos/play/wwdc2026/267/)). Both frameworks can share a target.
- **Recorded answers.** Save real backend answers as files, with a short script to refresh them. For HTTP, a `URLProtocol` subclass in a `URLSessionConfiguration` returns them while the real client code runs [measured here]. If the transport is not `URLSession`, record at the lowest interface we own.
- UI tests start the app with a launch argument that selects the same recordings and a fixed clock. Compile this under `#if DEBUG`.
- Good flow example: the user types, an older slow answer arrives after a newer one, and only the newer one is shown. It covers cancellation, decoding and state together.

```sh
swift test --package-path Core
xcodebuild build -scheme TransitMesh -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet
xcodebuild test  -scheme TransitMesh -destination 'platform=iOS Simulator,name=<device>' -only-testing:UITests
```

**Limit.** App models are in the app module, so `swift test` does not reach them. If a model gets complex rules, move the rules to `Domain`. Do not create an app unit-test target in advance.

## 8. Performance

| Budget | Value | Source |
|---|---|---|
| Tap to first frame | 400 ms | [WWDC19 423](https://developer.apple.com/videos/play/wwdc2019/423/). The app itself has about 300 ms of it |
| Direct interaction | 100 ms, above it is noticeable | [Apple doc](https://developer.apple.com/documentation/xcode/understanding-hangs-in-your-app) |
| Hang | 250 ms, where most Apple tools start reporting | same page |
| Hitches | target under 5 ms/s, investigate above 10 | [Tech talk 10855](https://developer.apple.com/videos/play/tech-talks/10855/) |

Apple's current page is looser on hitches: up to 10 ms/s good, up to 25 warning, up to 50 critical ([Apple doc](https://developer.apple.com/documentation/xcode/understanding-hitches-in-your-app)). Aim for the stricter talk and treat 10 as failure. The network is not part of the launch budget: draw the map and the saved favourites first.

**List or LazyVStack.** Use `List` for departures, search results and favourites. It gives system behaviour for free. STRV measured scrolling to the end in 5.5 s with `List` and 52.3 s with `LazyVStack`, and less memory with `List` ([post](https://www.strv.com/blog/swiftui-list-vs-lazyvstack)) [measured by others, search extract, iOS version unknown, probably old]. Use `LazyVStack` only for free layouts such as journey detail. Its off-screen heights are estimates, so do not build logic on content size or offset ([WWDC26 321](https://developer.apple.com/videos/play/wwdc2026/321/)). Swipe actions outside `List` are new in iOS 27.

**Tools.**

- `xcrun xctrace record --template 'SwiftUI' --device <id> --launch -- <app>`. The templates `App Launch`, `Animation Hitches`, `Swift Concurrency` and `Time Profiler` are installed too [measured here]. Xcode 27 lets `xctrace export` cut a time range ([release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)), which is handy for agents.
- Profile release builds only: debug data "can be misleading" ([WWDC26 268](https://developer.apple.com/videos/play/wwdc2026/268/)).
- Add `OSSignposter` intervals from the start for launch to map, query to results, stop tap to board, and answer to map features.
- MetricKit: iOS 27 has `MetricManager` with async sequences, and the old classes are marked to be deprecated [SDK]. Add it with the first TestFlight build, not before.

**Simulator.** Apple: "Never profile your code using the iOS simulator" ([Apple doc](https://developer.apple.com/documentation/swiftui/creating-performant-scrollable-stacks)). It is fine for counting body updates and requests, and for finding work on the main thread. It says nothing valid about launch time, hitches, memory limits, battery or map frame rate. Until there is a device and a signing identity, **no performance claim about this app can be verified**.

## 9. Accessibility

- **Map.** Thousands of markers are not a usable VoiceOver interface. Give the map one summary ("Map, 24 stops visible"). The panel offers the same stops as a list, nearest first. Every action on the map must also exist in the panel. This also serves keyboard and Switch Control. Apple shows rotors over map annotations as an addition ([WWDC20 10116](https://developer.apple.com/videos/play/wwdc2020/10116/), search extract).
- **Departures.** One row is one element with one sentence: line, destination, time, delay, platform. Say "in ritardo di 4 minuti", not "+4". Never announce every refresh; announce only a change to the selected trip.
- **Dynamic Type.** Text styles only, no fixed heights. At accessibility sizes switch the row from horizontal to vertical with `dynamicTypeSize.isAccessibilitySize`. Apple's label asks for at least 200% ([Larger Text criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/larger-text-evaluation-criteria)).
- **Contrast.** 4.5:1 for text, 3:1 commonly recommended for other elements ([criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/sufficient-contrast-evaluation-criteria)). Glass over a map has no fixed background, so keep it for controls with large symbols. Times and delays sit on an opaque or thick material. Agency line colours need a computed text colour and the line name, never colour alone.
- **Reduce Motion and Transparency.** System components adapt. Our own camera flights and pulsing markers must check the setting.
- **Audit.** `performAccessibilityAudit` exists from iOS 17 and covers contrast, hit area, description, Dynamic Type, clipped text and traits [SDK]. It finds missing labels, not a confusing reading order. A manual VoiceOver pass per screen is still needed.
- **Nutrition Labels.** Voluntary today. Apple says they will be required "over time", with no date ([overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels)).

**European Accessibility Act.** Directive 2019/882 covers mobile apps and real-time travel information of air, bus, rail and waterborne passenger transport. Urban, suburban and regional services are covered only for self-service terminals (Article 2(2)(c), [text](https://www.legislation.gov.uk/eudr/2019/882)). It speaks of apps made by operators or on their behalf (recital 33) and does not mention independent journey planners. Service microenterprises are exempt: fewer than 10 people and at most EUR 2 million ([Irish regulator](https://www.ccpc.ie/business/enforcement/accessibility/european-accessibility-act-guidelines-for-microenterprises/)). My reading, not legal advice: a personal project is very unlikely to be bound. That changes if an operator adopts or commissions the app. The measures above are worth doing anyway.

## 10. Localisation, time, distance

- One `Localizable.xcstrings`, source language `it` (`developmentRegion = it`), English second. Xcode fills it from the code at each build and offers plural variants ([Apple doc](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog)). Write Italian text directly in the views.
- `Domain` and `Backend` return values and error cases, never sentences. Text belongs to the app.
- **Time zone.** Every time from the backend carries its zone. The default formatter uses the phone's zone: the same departure reads 1:00 in Rome and 0:00 on a phone set to Lisbon [measured here]. Provide one function, `format(time, in: feedZone)`, and use no bare `.formatted()` or `Text(date, style:)` for service times. Minutes left need no zone.
- The Italian short style prints `1:00`. For aligned boards ask for a two-digit hour.
- Show the zone only when it differs from the phone's. Mark arrivals on the next day with "+1".
- Service time is not clock time on days when the clock changes. On 2026-03-29 in Rome, midnight to noon is 11 hours [measured here]. Ask the backend for absolute instants plus the service date, and never compute this on the phone.
- **Distance.** `Measurement` with `usage: .road` rounds: 85 m becomes "80 m", 1234 m becomes "1,2 km" [measured here]. Good for walking legs.

## 11. Privacy, location, network

- **Manifest.** Add `PrivacyInfo.xcprivacy` now. UserDefaults needs a declared reason ([Apple doc](https://developer.apple.com/documentation/foundation/userdefaults)). The usual one is `CA92.1`, data only this app can read ([forum quote of the list](https://developer.apple.com/forums/thread/735286), search extract). App Store Connect has rejected missing reasons since 2024-05-01 ([Apple doc](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)).
- **Server logs decide the label.** Data is "collected" if it is kept longer than needed to answer the request. Three or more decimals of latitude and longitude is precise location ([Apple](https://developer.apple.com/app-store/app-privacy-details/)). If the backend logs journey searches with coordinates, we must declare it. Better: do not log them.
- **Permission.** Ask for When In Use, and only when the person taps "my position" or "from here" ([Apple doc](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services)). Never at launch. The app is complete without it: search and map work. Never ask for Always (section 13).
- **Approximate location** is a normal state: show an area, list stops near it, and ask for precision only when a trip needs it. `CLServiceSession(authorization:fullAccuracyPurposeKey:)` does that from iOS 18 [SDK].
- **Plain HTTP on the LAN.** Since iOS 17 ATS blocks IP addresses by default. `NSAllowsLocalNetworking = YES` allows IP addresses, `.local` and unqualified names ([Apple doc](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking)). It needs no address in the repository, unlike `NSExceptionDomains`. Never use `NSAllowsArbitraryLoads`. A public HTTPS server needs no ATS key.
- **Local network prompt.** `URLSession` to a LAN address needs this permission, so add `NSLocalNetworkUsageDescription`. "The simulator doesn't support local network privacy" ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)), so the first prompt appears on the first real device. A refusal must read as "server not reachable", with a hint.

## 12. Minimum iOS and size

| Source | Date | People counted | iOS 27 | iOS 26 | iOS 18 |
|---|---|---|---|---|---|
| [Apple](https://developer.apple.com/support/app-store/) | 2026-06-07 | iPhones using the App Store | not published | 79% of all, 86% of the last four years | not shown |
| [TelemetryDeck](https://telemetrydeck.com/survey/apple/iOS/majorSystemVersions/) | end of 2026-11 | Users of small developers' apps, US and EU, iPad included | 60.7% | 32.2% | 5.4% |
| [StatCounter Italy](https://gs.statcounter.com/os-version-market-share/ios/mobile-tablet/italy) | 2026-11 | Web visits, only the six top versions listed | at least 36% | at least 31% | at least 10% |

The sources disagree on iOS 27. They agree that iOS 26 or later is the large majority: about 93% at TelemetryDeck, at least 67% in Italy.

**Recommendation: iOS 26.0.**

- From 26 we really use: `Observations`, and one visual language (Liquid Glass) instead of two sets of screens to design and test.
- From 18 we get `CLServiceSession` and the location diagnostics. From 17, `@Observable` and background location sessions.
- From 27 we want only `presentationPlacement`, `MetricManager` and `withTaskCancellationShield` [SDK]. All are optional and can be guarded.

**Alternative: 27.0.** It removes every availability check. It loses about a third of users today for conveniences. iOS 27 runs on the same iPhones as 26 ([report citing MacRumors](https://extenify.app/blog/ios-adoption-rate)), so this gap closes by itself. **Alternative: 18.0.** It gains about 5 to 10%, mostly iPhone XS and XR, and costs a second design.

**Would change my mind:** first public release after mid 2027, or a map feature that needs 27. Check Apple's next figures, expected early 2027.

**Size.** An empty app with one extension is 288 KB in Release [measured here]. The map library and bundled data will decide the size. Record the Release size when a dependency is added and question any that adds more than 5 MB [opinion].

## 13. What live guidance needs from us now

Facts:

- When In Use is enough with the phone locked, if a `CLBackgroundActivitySession` or a Live Activity is active ([WWDC24 10212](https://developer.apple.com/videos/play/wwdc2024/10212/)).
- A new session can become active only while the app is in the foreground. It needs `location` in the background modes. If the app is stopped and relaunched in the background, it must recreate the session **immediately**, or the session ends [SDK, comments in `CLBackgroundActivitySession.h`].
- A Live Activity starts from the foreground, lasts up to 8 hours, carries at most 4 KB, and cannot use the network or receive location ([Apple doc](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)). The app or a push must feed it.
- Time sensitive notifications need an entitlement. The old authorisation option is deprecated with "Use time-sensitive entitlement" [SDK].

Constraints on today's code:

1. **The active trip is a service, not a screen.** `TripSession` is created by the composition root. Views observe it. No view's `.task` drives it.
2. **The app can start without UI.** Services are built in `App.init`, not in `onAppear`, with a place where a saved trip is resumed at once.
3. **The trip is on disk.** The chosen itinerary is `Codable` with stable identifiers and is saved when it starts.
4. **Progress is a pure function in `Domain`:** `progress(itinerary, position, realTime, now)`. It takes the clock as input and does not know Core Location. Recorded tracks can then test it with `swift test`.
5. **One location service** for the whole app, with one stream of our own `Position` type. Views never create a `CLLocationManager`.
6. **Polling has two owners.** Boards stop in the background, the active trip does not. Do not put one global "stop when inactive" switch in the network layer.
7. **The backend can answer for one trip** with a small response, not only a full plan. Otherwise background refresh is expensive.
8. **`Domain` stays small and free of UI and network,** because the extension imports it.

Do not add the background mode, the entitlement or the extension yet. Nothing would use them.

## Not verified

- **All behaviour on screen.** I used no simulator, as instructed. The sheet in landscape (deduced from a UIKit header), keyboard with detents, glass contrast over the map, and `#Preview` with the hand-written project are untested. So are the UI test and the audit: they compiled but were not run.
- **iPad placement.** The Sarunw post does not cover iPad. The only iPad report is about a beta.
- **Forum threads.** Except for 822769, Apple's forum refused automated reading, so I know those threads from search extracts.
- **Reason codes.** Apple's own pages with the full list did not load. Check `CA92.1` in Xcode's manifest editor. Whether clock-based APIs need a second reason is open.
- **Free account.** I could not read which columns of Apple's [capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) are ticked for Time Sensitive Notifications, background modes and app groups. One blog says the first needs the paid programme.
- **EAA Article 4(5)** was read in summary, not word for word. EUR-Lex did not load.
- **List against LazyVStack on iOS 26 or 27.** I found no recent measurement.
- **Large-team experience with TCA in 2026.** I found opinions, no figures.
- **Swift Group Lab and SwiftUI Group Lab** were read in part, about the first half.
- **Build times** come from a project with a few files. They prove the structure works, not how it scales.
