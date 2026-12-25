# TransitMesh for iOS

Native iOS app (SwiftUI, Swift 6, iOS 26 or later) of the journey planner [TransitMesh](https://github.com/JustCris654/TransitMesh). What it does is in [docs/product.md](docs/product.md), how it looks in [docs/design.md](docs/design.md), how it is built and why in [docs/architecture.md](docs/architecture.md), the evidence in [docs/research/](docs/research/). Read the first three before you change anything.

## Commands

| What | Command |
| --- | --- |
| Everything before a commit | `scripts/check.sh` |
| The same, with the UI tests | `scripts/check.sh --ui "<name or id of a simulator>"` |
| Only the flows of the package, no simulator | `swift test --package-path Core` |
| Build for the simulator | `xcodebuild build -project TransitMesh.xcodeproj -scheme TransitMesh -destination 'generic/platform=iOS Simulator' -derivedDataPath build -quiet` |
| Texts of the code into the String Catalog | `scripts/strings.sh` |
| Messages of the API, after a change of the contract | `scripts/generate.sh <checkout of the backend>` |
| Recorded answers of the tests, by day | `scripts/record.sh <address of a backend>` |
| Travel the journey that the app guides, on a simulator | `scripts/travel.py <id of the simulator>` |
| Format | `swift format --in-place --recursive App Card CardContent UITests Core/Sources/Domain Core/Sources/Guidance Core/Tests` |

The build goes to `build/`, which git ignores. Measure only with `-configuration Release`.

**First time:** copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig` and write the addresses of a backend and of a Pelias. Without them the app builds, but reaches no server. With a paid Apple account turn on `APP_ENTITLEMENTS` there too: the alerts of the guidance then sound through a Focus. A free account cannot sign that entitlement, so the build has none by itself.

## Structure

| Where | What | May import |
| --- | --- | --- |
| `Core/Sources/Domain` | Our types and the rules | Foundation |
| `Core/Sources/Backend` | Calls, wire format, places on disk | Domain, SwiftProtobuf |
| `Core/Sources/Guidance` | Where a traveller is on a journey, and what to tell them | Domain |
| `Core/Proto`, `Core/Sources/Backend/Generated` | Copy of the contract and its messages: written by the script, never by hand | |
| `Core/Tests` | Whole flows against recorded answers, whole journeys with simulated travellers | |
| `App/Map` | The only folder that draws with MapKit | |
| `App/Navigation` | Router, pages, panel | |
| `App/Guidance` | The journey under way: its session, its file, its alerts, its words | |
| `Card`, `CardContent` | The card of the lock screen, and what it says. The extension draws the words of the app: no text and no rule of its own | ActivityKit, SwiftUI |
| `App/Design` | Rows, badges, texts for times and distances | |
| `App/Screens` | One folder for each screen, with its model when it has logic | |
| `UITests` | A few flows on a simulator | |
| `Config` | All the build settings. The project file has none | |

Folders are synchronized: a new file needs no change in `project.pbxproj`.

## Rules

- **Language.** UI strings are in Italian, written in the code and collected in `App/Resources/Localizable.xcstrings`. Code, comments, documentation, prompts and commit messages are in English.
- **Natural technical English.** Use standard domain terms and direct sentences. Avoid literal translations from Italian and roundabout phrases: "Recheck transfers using real-time departure times", "daylight saving time transitions", "origin stop name".
- **Never the em dash character**, anywhere. `scripts/check.sh` looks for it.
- **Lean.** Code for what exists today, no parameter or type that nothing uses. A new dependency needs a reason in the architecture document.
- **Tests.** Few, on whole flows. Never extract code only to test it, no test for a trivial change.
- **Main thread.** `App` is on the main actor. In this project an `async` function runs where it is called: decoding, sorting and building of map features must be `@concurrent`.
- **Times** are written with the clock of the stop (`ServiceTime`), through the functions of `App/Design`. Never a bare `.formatted()`.
- **Design.** The native Liquid Glass of the system and Apple's Human Interface Guidelines: system sheets, bars, lists, buttons and materials before anything of our own. The rules are in `docs/design.md`, with what to look at before a page is finished.
- **Failures** are never shown as an empty result. Each list has five states: loading, saved, empty, failed, offline.
- **Accessibility** is part of a screen: a row is one element with one sentence, text styles without fixed heights, never colour alone, reduced motion.
- **The backend** is a separate project. When the app needs something from it, ask there, do not work around it here.
- **Not in the repository:** addresses of servers, keys, personal data. Recorded answers only from open feeds.
- **Commits** are atomic, build on their own and explain why.
