# iOS foundations: decisions to make before the first screen

Research date: 2026-12-23. Checked against Xcode 27.0 (27A266a), Swift 6.4 and the iOS 27.0 SDK. This document records the evidence and recommendations of that date; [architecture.md](../architecture.md) describes the implementation.

Evidence labels: **[Apple doc]**, **[WWDC]** (session or tech talk), **[SDK]** (read in the interface files or headers of the installed SDK), **[measured here]** (throwaway project built on this Mac, then deleted), **[measured by others]**, **[report]** (a developer describes what happened to them), **[opinion]**. "Search extract" means that we saw the text only in a search result, not on the page itself.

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
| 8 | Performance | First frame in 400 ms, no hang over 250 ms, hitches under 5 ms/s. Measured only on a device | High for the budgets, none measured yet |
| 9 | Accessibility | A list for everything the map shows, text up to accessibility sizes, one audit test per screen | High |
| 10 | Language and time | String Catalog with `it` as the source language. Every time formatted with the feed's time zone, passed explicitly | High |
| 11 | Privacy and network | Privacy manifest from the first commit, When In Use location requested after a tap, `NSAllowsLocalNetworking` | High |
| 12 | Minimum iOS | **26.0**, with `if #available(iOS 27, *)` for sheet placement | Medium to high |
| 13 | Live guidance | The active journey lives outside the views and can start without UI | High |

Do two things before writing any screens:

1. **Update Xcode.** Versions 27.1, 27.2 and 27.3 are available ([Apple doc](https://developer.apple.com/support/xcode/)). A full-screen app on the iPhone Duo needs the iOS 27.1 SDK ([WWDC, tech talk](https://developer.apple.com/videos/play/tech-talks/111461/)).
2. **Build a one-day prototype of the map with the panel** (section 4). Navigation is the only decision here that is really in doubt.

## 1. Architecture

**Recommendation.** Views read `@Observable` models directly. Add a model when a screen has loading, search, polling or decisions. A view that only displays values gets none. Testable rules (sorting departures, merging real-time data with the timetable, journey progress) are plain functions and structs in `Domain`.

- Apple does not prescribe an architecture: "there's really no architecture that we expect you to adopt". It asks for views that are a projection of the data, and for data that is robust and testable ([WWDC26 SwiftUI Group Lab](https://developer.apple.com/videos/play/wwdc2026/8006/)).
- Apple's concurrency advice points the same way: find the boundary between UI and non-UI code, change state synchronously, and try to write the async part "without importing SwiftUI" ([WWDC25 266](https://developer.apple.com/videos/play/wwdc2025/266/)).
- Ice Cubes, a large open source SwiftUI app, says that it uses "straightforward MVVM for most parts, there is no redux" ([README](https://github.com/Dimillian/IceCubesApp)) [report].

**Strongest alternative: TCA.** It gives uniform state changes and strong tests of effects. We rejected it because it adds an external dependency and a second vocabulary for one developer. One author who built the same small app six ways found it the hardest to implement and "way overkill" at that size ([post, 2025-12](https://yaacoub.github.io/articles/swift-tip/one-swiftui-app-six-architectures)) [opinion, toy app]. We found no measured comparison from a large team, so this decision rests on fit, not on proof.

**What would change this decision:** several developers working on the same screens, or recurring bugs caused by state that changes in too many places.

## 2. Swift 6 concurrency

**Settings.**

| Module | Isolation | Settings |
|---|---|---|
| App and widget extension | MainActor by default | `SWIFT_VERSION = 6.0`, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` |
| `Domain`, `Backend` | `nonisolated` (package default) | `.enableUpcomingFeature` for `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, `MemberImportVisibility` |

- Xcode 27's app template sets MainActor by default [SDK, template file]. The Swift team advises turning it on "if everything in your module should be on the main actor" ([WWDC26 Swift Group Lab](https://developer.apple.com/videos/play/wwdc2026/8001/)).
- The Swift Evolution proposal calls MainActor "the wrong default for many kinds of modules, including libraries that offer APIs" ([SE-0466](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md)). This is why network code gets its own module.
- In Swift 6 mode, Approachable Concurrency passes `NonisolatedNonsendingByDefault` and `InferIsolatedConformances` to the compiler, but not `MemberImportVisibility` [measured here]. Packages do not inherit project settings, so repeat the flags in `Package.swift`.
- Skip `ExistentialAny` and `InternalImportsByDefault` for now. They concern style, not safety [opinion].

**The trap.** With these flags, a `nonisolated async` function runs on the caller's actor. When called from the UI, it runs on the main thread [measured here]:

| Function called from the main actor | Flag off | Flag on |
|---|---|---|
| `nonisolated func f() async` | background | **main thread** |
| `@concurrent func f() async` | background | background |

Functions that decode large responses, build map features or sort thousands of stops must therefore be marked `@concurrent`. Waiting for `URLSession` needs no annotation. [SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md) defines the semantics.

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

`URLSession` reports cancellation as `URLError.cancelled`, so treat it like `CancellationError`. The documentation does not promise that the old task has ended before the new one starts, so the check after the `await` is needed.

**Caches.** Use one `actor` for data shared by several screens (stops by tile, lines). Store the running `Task` under its key, so that two requests for the same tile become one. A cache used by a single model is a plain property.

**Polling.** Use a loop inside `.task(id:)`: fetch, then sleep. The id combines the stop with `scenePhase == .active`. The loop then stops when the view goes away, when the stop changes and when the app leaves the foreground. Apple says that the task is canceled "after the view disappears", so a view covered by another one may keep polling. Use this loop only for departure boards; the active journey works differently (section 13).

**Alternative: `nonisolated` by default everywhere.** Matt Massicotte argues that a MainActor default makes later concurrency harder to understand ([collected by Michael Tsai](https://mjtsai.com/blog/2025/11/20/no-mainactor-by-default/)) [opinion]. We rejected it because nearly all of the app module is UI, and the package boundary addresses the concern.

**What would change this decision:** `nonisolated` appearing all over the app module. The first response would be to move that code to the package.

## 3. Observation

- A view depends only on the properties that its `body` reads. Passing an object along creates no dependency ([Apple doc](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)).
- **Broad dependencies.** If every row reads one shared array, one change re-evaluates the `body` of every row. Apple's fix is one small model per row ([WWDC25 306](https://developer.apple.com/videos/play/wwdc2025/306/)). In our app, a row receives `isFavourite: Bool`, not the favourites store.
- **Work in `body`.** Formatting there delays the frame. Compute the values before display (same session): format departure times and distances when the response arrives.
- **Rapidly changing values in the environment.** Apple advises against storing geometry and timers there (same session). Keep map camera, heading and "minutes left" out of it. Countdown text goes in a small `TimelineView`.
- **`@State` is now a macro.** A class stored in it is created once, and this works back to iOS 17 ([WWDC26 269](https://developer.apple.com/videos/play/wwdc2026/269/)). If a property has a default value and `init` also assigns it, the default now silently wins ([TN3211](https://developer.apple.com/documentation/technotes/tn3211-resolving-swiftui-source-incompatibilities-for-state-and-contentbuilder)). Older sample code can fail in this way.
- **`Observations`** needs iOS 26 [SDK]. It delivers consistent snapshots and may skip intermediate values ([SE-0475](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0475-observed.md)). Use it where there is no view: from the model to the map layer, or from the active journey to the Live Activity. Do not use it as an event stream.

## 4. Navigation: map with a panel

**Recommendation.** The map is the root and is never removed. All other content is one `PanelView` with one `NavigationStack`. Only its container changes:

| Space | Container |
|---|---|
| Compact width, regular height (iPhone portrait) | One system sheet, always presented, detents small / medium / large, `.interactiveDismissDisabled()`, `.presentationBackgroundInteraction(.enabled(upThrough: .medium))` |
| Everything else (iPad, iPhone landscape, unfolded iPhone Duo) | The same `PanelView` in a fixed-width column beside or over the map, as a normal view |

These rules make the approach safe:

- The path, selected stop, query and detent live in one `Router` model outside both containers. Rotating, folding or resizing then loses nothing.
- There is no tab bar, because a sheet covers it. One project replaced its permanent sheet for this reason ([pull request](https://github.com/ViktorWill/TheDecisiveMoment/pull/28)) [report; its author says the new code was not run].
- The permanent sheet is never dismissed or used as a signal. Settings and similar screens are presented from inside the panel.
- Focusing the search field moves the panel to the large detent, so that the keyboard and the list do not share half a screen.
- The container is chosen by size class, never by device or orientation.

Reasons not to use a sheet everywhere:

- In compact height, a sheet is full screen by default. Edge attachment is opt-in: `prefersEdgeAttachedInCompactHeight`, default `NO` [SDK, UIKit header]. In landscape, the map would disappear.
- On the inner display of the iPhone Duo, both size classes are regular and "sheets are centered" ([tech talk](https://developer.apple.com/videos/play/tech-talks/111461/)). A centred sheet covers the map.
- iOS 27 adds `.presentationPlacement(.leading)` [SDK]. It puts the sheet at the side on an unfolded iPhone Duo, has no effect on a normal iPhone, and is "a preference, not a promise" ([Sarunw, 2026-10](https://sarunw.com/posts/presentation-placement-on-iphone-duo/)) [report]. Another developer saw it work on iPad in beta 5 ([post](https://x.com/SebJVidal/status/2086895697916248531)) [report, search extract]. It does not exist on iOS 26, so a side column is simpler than maintaining two behaviours.

Known problems to test in the prototype:

- On iPad with the iOS 26 beta, a Maps-style sheet left a gap below it ([thread](https://developer.apple.com/forums/thread/793027)) [report, search extract]. The side column avoids this.
- An alert presented from a nested sheet closes immediately on iOS 26 ([thread](https://developer.apple.com/forums/thread/844462)) [report, search extract]. Show errors inline.
- Dismissing a sheet by swipe can hitch when the view behind it is expensive, as seen on iOS 26.4 ([thread, Apple engineer replied](https://developer.apple.com/forums/thread/822769)) [measured by others].

**Strongest alternative: a custom panel everywhere.** It offers one behaviour and full control. We rejected it because we would have to implement the drag-to-scroll handover, keyboard handling, VoiceOver focus, reduced motion and the glass appearance ourselves. We also rejected `inspector` and `NavigationSplitView`, because they treat the map as a detail column, not as the background.

**What would change this decision:** the prototype fails with the keyboard and detents, when presenting a second sheet, or when the visible area of the map has to follow the panel. In that case, replace only the sheet container. Content and router stay.

**State restoration and deep links.** `Route` is a `Codable`, `Hashable` enum in `Domain` that holds only identifiers, never whole objects. Keep `[Route]` in `@SceneStorage` as JSON. A URL, a notification tap and a Live Activity tap all go through one function, `Route(url:)`. If the saved path does not decode, start with an empty one.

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
Core/Tests/                flow tests with recorded responses
LiveWidget/                later: extension that imports Domain only
```

**This works without XcodeGen or Tuist** [measured here]. We wrote a 36-line `project.pbxproj` by hand (`objectVersion = 77`, `PBXFileSystemSynchronizedRootGroup`, `XCLocalSwiftPackageReference`) with an app, a UI test target and a local package. It built with no generated files. After we added a Live Activity extension that shares its type with the app, the file had 51 lines and the project still built.

| Measured here on a tiny project, so these are lower bounds | Time |
|---|---|
| Clean build for the simulator | 7.3 s |
| Change in an app file | 1.5 s |
| Public API change in `Domain` | 2.7 s |
| `swift test` with one flow test, clean, on macOS | 8.5 s |

Configuration details that are easy to miss:

- With buildable folders, new files need no project change. The one exception to declare is `Info.plist`, in a `PBXFileSystemSynchronizedBuildFileExceptionSet`. For background on the format, see the [post by Tuist's author](https://pepicrft.me/blog/how-synchronized-groups-work-at-the-pbxproj-level/).
- An xcconfig inside a buildable folder is referenced with `baseConfigurationReferenceAnchor` plus `baseConfigurationReferenceRelativePath`.
- Set `ALWAYS_SEARCH_USER_PATHS = NO`, or every build prints a header map warning.
- `ActivityAttributes` can live in `Domain` inside `#if os(iOS)`. The macOS tests still pass.
- `swift test` works only while `Domain` and `Backend` compile on macOS. Keep UIKit, MapKit views and Core Location in the app.

**Why not a single target.** It is the strongest alternative, and the simplest on day one. We rejected it for three reasons. Default isolation is set per module, so network code would be MainActor too. Nothing would stop a view from importing wire types. Every test would need a simulator.

**Why not one package per feature.** Ice Cubes has 13 packages. For one developer, this means more `public` declarations, more manifests and more navigation plumbing. It also hides dead code, because the compiler does not warn about unused `public` symbols [opinion].

**What would change this decision:** incremental builds of more than about 10 s after a change in an app file, or a second app. In that case, move the largest feature into the same package.

**Server address.**

```
// App.xcconfig
SERVER_URL = https:/$()/example.org
#include? "Local.xcconfig"
```

- `$()` is needed because `//` starts a comment. With `#include?`, a missing file gives no warning ([Apple doc](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project)). We checked both cases, with and without the local file [measured here].
- `Info.plist` holds `ServerURL = $(SERVER_URL)`. The value is readable in the built app. This keeps an address out of git, but it is not a place for secrets.
- At runtime, the value in Settings takes precedence over `Info.plist`. A change rebuilds the backend client and clears caches. Release builds accept only `https`.

## 6. Dependencies and persistence

**Injection.** `App` creates one `AppServices` struct (backend, favourites, location, active journey) and passes its parts to models through initialisers. Use `.environment(...)` only for what many distant views need. A missing environment object fails at runtime ([Apple doc](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)); a missing argument does not compile. For the backend, inject the transport and keep the real client in tests, so that decoding is tested too. The alternative is a dependency container, which we rejected because we would have about five services.

**Persistence: one JSON file** in Application Support, written atomically, with a `version` field, owned by one store. It holds favourites and recent searches. Store the identifier, name and position, so that the list works offline. If a file does not decode, rename it and start with an empty one.

- UserDefaults: only for simple settings such as the server address.
- SwiftData, the strongest alternative: useful for queries, relations or sync, none of which we have. It adds schema migration. One developer reports data that no longer loaded on iOS 26.1 after a change in how an attribute is stored ([thread](https://developer.apple.com/forums/thread/806161)) [report, search extract].
- SQLite: right for an offline timetable, not for 50 favourites.

**What would change this decision:** iCloud sync, or thousands of records.

## 7. Tests

| Layer | Tool | Runs with | Amount |
|---|---|---|---|
| Whole flow: request, decode, rules, result | Swift Testing | `swift test` in `Core` | Most tests |
| Screens: search to departure board, plan to detail, offline | XCTest UI tests | Simulator | 3 to 5 |
| Accessibility audit | XCTest | Simulator | One per main screen |
| Launch and scroll metrics | XCTest `measure` | Device | 2 |

- UI and performance tests must use XCTest. In 2026, Apple still says "UI automation and performance testing APIs are only available in XCTest" ([WWDC26 267](https://developer.apple.com/videos/play/wwdc2026/267/)). Both frameworks can share a target.
- **Recorded responses.** Save real backend responses as files, with a short script to refresh them. For HTTP, a `URLProtocol` subclass in a `URLSessionConfiguration` returns them while the real client code runs [measured here]. If the transport is not `URLSession`, record at the lowest interface that we own.
- UI tests start the app with a launch argument that selects the same recordings and a fixed clock. Compile this under `#if DEBUG`.
- An example of a good flow: the traveller types, a slow response to an older query arrives after a newer one, and only the newer one is shown. It covers cancellation, decoding and state together.

```sh
swift test --package-path Core
xcodebuild build -scheme TransitMesh -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO -quiet
xcodebuild test  -scheme TransitMesh -destination 'platform=iOS Simulator,name=<device>' -only-testing:UITests
```

**Limit.** App models are in the app module, so `swift test` does not reach them. If a model acquires complex rules, move the rules to `Domain`. Do not create an app unit-test target in advance.

## 8. Performance

| Budget | Value | Source |
|---|---|---|
| Tap to first frame | 400 ms | [WWDC19 423](https://developer.apple.com/videos/play/wwdc2019/423/). About 300 ms of that is available to the app itself |
| Direct interaction | 100 ms; a longer delay is noticeable | [Apple doc](https://developer.apple.com/documentation/xcode/understanding-hangs-in-your-app) |
| Hang | 250 ms, where most Apple tools start reporting | same page |
| Hitches | target under 5 ms/s, investigate above 10 | [Tech talk 10855](https://developer.apple.com/videos/play/tech-talks/10855/) |

Apple's current page is more lenient on hitches: up to 10 ms/s is good, up to 25 is a warning, up to 50 is critical ([Apple doc](https://developer.apple.com/documentation/xcode/understanding-hitches-in-your-app)). Aim for the stricter target from the talk and treat 10 as a failure. The network is not part of the launch budget: draw the map and the saved favourites first.

**List or LazyVStack.** Use `List` for departures, search results and favourites, because it provides system behaviour for free. STRV measured scrolling to the end in 5.5 s with `List` and 52.3 s with `LazyVStack`, and lower memory use with `List` ([post](https://www.strv.com/blog/swiftui-list-vs-lazyvstack)) [measured by others, search extract, iOS version unknown, probably old]. Use `LazyVStack` only for free layouts such as journey detail. Its off-screen heights are estimates, so do not base logic on content size or offset ([WWDC26 321](https://developer.apple.com/videos/play/wwdc2026/321/)). Swipe actions outside `List` are new in iOS 27.

**Tools.**

- `xcrun xctrace record --template 'SwiftUI' --device <id> --launch -- <app>`. The templates `App Launch`, `Animation Hitches`, `Swift Concurrency` and `Time Profiler` are installed too [measured here]. In Xcode 27, `xctrace export` can extract a time range ([release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)), which helps with automated analysis.
- Profile only release builds: debug data "can be misleading" ([WWDC26 268](https://developer.apple.com/videos/play/wwdc2026/268/)).
- Add `OSSignposter` intervals from the start, for launch to map, query to results, stop tap to departure board, and response to map features.
- MetricKit: iOS 27 has `MetricManager` with async sequences, and the old classes are marked for future deprecation [SDK]. Add it with the first TestFlight build, not before.

**Simulator.** Apple: "Never profile your code using the iOS simulator" ([Apple doc](https://developer.apple.com/documentation/swiftui/creating-performant-scrollable-stacks)). The simulator is suitable for counting body updates and requests, and for finding work on the main thread. It gives no valid data about launch time, hitches, memory limits, battery or map frame rate. Until there is a device and a signing identity, **no performance claim about this app can be verified**.

## 9. Accessibility

- **Map.** Thousands of markers are not a usable VoiceOver interface. Give the map one summary ("Map, 24 stops visible"). The panel offers the same stops as a list, nearest first. Every action on the map must also exist in the panel. This also serves keyboard and Switch Control users. Apple shows rotors over map annotations as an addition ([WWDC20 10116](https://developer.apple.com/videos/play/wwdc2020/10116/), search extract).
- **Departures.** One row is one element with one sentence: line, destination, time, delay, platform. Say "in ritardo di 4 minuti" (4 minutes late), not "+4". Never announce every refresh; announce only a change to the selected journey.
- **Dynamic Type.** Use only text styles, and no fixed heights. At accessibility sizes, switch the row from horizontal to vertical with `dynamicTypeSize.isAccessibilitySize`. Apple's Larger Text label requires at least 200% ([Larger Text criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/larger-text-evaluation-criteria)).
- **Contrast.** 4.5:1 for text; 3:1 is commonly recommended for other elements ([criteria](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/sufficient-contrast-evaluation-criteria)). Glass over a map has no fixed background, so keep it for controls with large symbols. Times and delays sit on an opaque or thick material. Agency line colours need a computed text colour and the line name, never colour alone.
- **Reduce Motion and Reduce Transparency.** System components adapt. Our own camera flights and pulsing markers must check the setting.
- **Audit.** `performAccessibilityAudit` exists from iOS 17 and covers contrast, hit area, description, Dynamic Type, clipped text and traits [SDK]. It finds missing labels, not a confusing reading order. A manual VoiceOver pass per screen is still needed.
- **Accessibility Nutrition Labels.** They are voluntary today. Apple says that they will be required "over time", with no date ([overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels)).

**European Accessibility Act.** Directive 2019/882 covers mobile apps and real-time travel information for air, bus, rail and waterborne passenger transport. Urban, suburban and regional services are covered only for self-service terminals (Article 2(2)(c), [text](https://www.legislation.gov.uk/eudr/2019/882)). The directive refers to apps made by operators or on their behalf (recital 33) and does not mention independent journey planners. Service microenterprises are exempt: fewer than 10 people and at most EUR 2 million ([Irish regulator](https://www.ccpc.ie/business/enforcement/accessibility/european-accessibility-act-guidelines-for-microenterprises/)). Our reading, which is not legal advice, is that a personal project is very unlikely to be bound. That changes if an operator adopts or commissions the app. The measures above are worth taking anyway.

## 10. Localisation, time, distance

- Use one `Localizable.xcstrings`, with `it` as the source language (`developmentRegion = it`) and English second. Xcode fills it from the code at each build and offers plural variants ([Apple doc](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog)). Write Italian text directly in the views.
- `Domain` and `Backend` return values and error cases, never sentences. User-facing text belongs to the app.
- **Time zone.** Every time from the backend carries its time zone. The default formatter uses the phone's time zone: the same departure reads 1:00 in Rome and 0:00 on a phone set to Lisbon [measured here]. Provide one function, `format(time, in: feedZone)`, and never use a bare `.formatted()` or `Text(date, style:)` for service times. Minutes left need no time zone.
- The Italian short style prints `1:00`. For aligned departure boards, request a two-digit hour.
- Show the time zone only when it differs from the phone's. Mark arrivals on the next day with "+1".
- On the day of a daylight saving time transition, service time differs from clock time. On 2026-03-29 in Rome, midnight to noon is 11 hours [measured here]. Request absolute instants plus the service date from the backend, and never compute this on the phone.
- **Distance.** `Measurement` with `usage: .road` rounds: 85 m becomes "80 m", 1234 m becomes "1,2 km" [measured here]. This suits walking legs.

## 11. Privacy, location, network

- **Privacy manifest.** Add `PrivacyInfo.xcprivacy` now. UserDefaults needs a declared reason ([Apple doc](https://developer.apple.com/documentation/foundation/userdefaults)). The usual one is `CA92.1`, for data that only this app can read ([forum quote of the list](https://developer.apple.com/forums/thread/735286), search extract). App Store Connect has rejected apps with missing reasons since 2024-05-01 ([Apple doc](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)).
- **Server logs determine the App Privacy label.** Data is "collected" if it is kept longer than needed to answer the request. A latitude and longitude with three or more decimals is precise location ([Apple](https://developer.apple.com/app-store/app-privacy-details/)). If the backend logs journey searches with coordinates, we must declare it. It is better not to log them.
- **Permission.** Request When In Use authorisation, and only when the traveller taps "my position" or "from here" ([Apple doc](https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services)). Never request it at launch. Without it, the app remains fully usable: search and map work. Never request Always authorisation (section 13).
- **Approximate location** is a normal state: show an area, list the stops near it, and request precise location only when a journey needs it. `CLServiceSession(authorization:fullAccuracyPurposeKey:)` does that from iOS 18 [SDK].
- **Plain HTTP on the LAN.** Since iOS 17, ATS blocks IP addresses by default. `NSAllowsLocalNetworking = YES` allows IP addresses, `.local` and unqualified names ([Apple doc](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking)). Unlike `NSExceptionDomains`, it needs no address in the repository. Never use `NSAllowsArbitraryLoads`. A public HTTPS server needs no ATS key.
- **Local network prompt.** `URLSession` to a LAN address needs this permission, so add `NSLocalNetworkUsageDescription`. "The simulator doesn't support local network privacy" ([TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)), so the prompt first appears on a physical device. If the traveller refuses, show "server not reachable" with a hint.

## 12. Minimum iOS and size

| Source | Date | Population | iOS 27 | iOS 26 | iOS 18 |
|---|---|---|---|---|---|
| [Apple](https://developer.apple.com/support/app-store/) | 2026-06-07 | iPhones using the App Store | not published | 79% of all, 86% of the last four years | not shown |
| [TelemetryDeck](https://telemetrydeck.com/survey/apple/iOS/majorSystemVersions/) | end of 2026-11 | Users of small developers' apps, US and EU, iPad included | 60.7% | 32.2% | 5.4% |
| [StatCounter Italy](https://gs.statcounter.com/os-version-market-share/ios/mobile-tablet/italy) | 2026-11 | Web visits, only the six top versions listed | at least 36% | at least 31% | at least 10% |

The sources disagree on iOS 27. They agree that iOS 26 or later has a large majority: about 93% according to TelemetryDeck, at least 67% in Italy.

**Recommendation: iOS 26.0.**

- From iOS 26, we would actually use `Observations`, and we would design and test one visual language (Liquid Glass) instead of two sets of screens.
- From iOS 18, we get `CLServiceSession` and the location diagnostics. From iOS 17, `@Observable` and background location sessions.
- From iOS 27, we want only `presentationPlacement`, `MetricManager` and `withTaskCancellationShield` [SDK]. All are optional and can be guarded by availability checks.

**Alternative: 27.0.** It removes every availability check, but excludes about a third of today's users in exchange for conveniences. iOS 27 runs on the same iPhones as 26 ([report citing MacRumors](https://extenify.app/blog/ios-adoption-rate)), so this gap closes by itself. **Alternative: 18.0.** It gains about 5 to 10%, mostly iPhone XS and XR, and costs a second design.

**What would change this decision:** a first public release after mid 2027, or a map feature that needs iOS 27. Check Apple's next figures, expected in early 2027.

**Size.** An empty app with one extension is 288 KB in Release [measured here]. The map library and bundled data will determine the size. Record the Release size when a dependency is added, and question any dependency that adds more than 5 MB [opinion].

## 13. What live guidance requires from today's code

Live guidance accompanies a traveller through a journey with the phone locked. At the date of this research it was not yet built, but it already constrained the design of the code.

Facts:

- When In Use is enough with the phone locked, if a `CLBackgroundActivitySession` or a Live Activity is active ([WWDC24 10212](https://developer.apple.com/videos/play/wwdc2024/10212/)).
- A new session can become active only while the app is in the foreground. It needs `location` in the background modes. If the app is stopped and relaunched in the background, it must recreate the session **immediately**, or the session ends [SDK, comments in `CLBackgroundActivitySession.h`].
- A Live Activity starts from the foreground, lasts up to 8 hours, carries at most 4 KB, and cannot use the network or receive location ([Apple doc](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)). The app or a push notification must update it.
- Time-sensitive notifications need an entitlement. The old authorisation option is deprecated with "Use time-sensitive entitlement" [SDK].

Constraints:

1. **The active journey is a service, not a screen.** The composition root creates `TripSession`. Views observe it. No view's `.task` drives it.
2. **The app can start without UI.** Services are built in `App.init`, not in `onAppear`, with a dedicated point where a saved journey is resumed immediately.
3. **The journey is persisted.** The chosen journey is `Codable` with stable identifiers and is saved when it starts.
4. **Progress is a pure function in `Domain`:** `progress(itinerary, position, realTime, now)`. It takes the clock as input and does not depend on Core Location. Recorded tracks can then test it with `swift test`.
5. **One location service** for the whole app, with one stream of our own `Position` type. Views never create a `CLLocationManager`.
6. **Polling has two owners.** Departure boards stop in the background, the active journey does not. Do not put one global "stop when inactive" switch in the network layer.
7. **The backend can refresh one journey** with a small response, without returning a full plan. Otherwise, background refreshes are expensive.
8. **`Domain` stays small and free of UI and network code,** because the extension imports it.

Do not add the background mode, the entitlement or the extension yet. Nothing would use them.

## Not verified

- **All on-screen behaviour.** Running the app in the simulator was out of scope for this research, so the following are untested: the sheet in landscape (deduced from a UIKit header), the keyboard with detents, glass contrast over the map, and `#Preview` with the hand-written project. The UI test and the audit compiled but were not run.
- **iPad placement.** The Sarunw post does not cover iPad. The only iPad report is about a beta.
- **Forum threads.** Except for 822769, Apple's forum refused automated reading, so we know those threads only from search extracts.
- **Reason codes.** Apple's own pages with the full list did not load. Check `CA92.1` in Xcode's manifest editor. It is still open whether clock-based APIs need a second reason.
- **Free account.** We could not read which columns of Apple's [capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) are ticked for Time Sensitive Notifications, background modes and app groups. One blog says that the first needs the paid programme.
- **EAA Article 4(5)** was read in summary, not word for word. EUR-Lex did not load.
- **List versus LazyVStack on iOS 26 or 27.** We found no recent measurement.
- **Large-team experience with TCA in 2026.** We found opinions, but no figures.
- **Swift Group Lab and SwiftUI Group Lab** were read in part, about the first half.
- **Build times** come from a project with a few files. They prove that the structure works, not how it scales.
