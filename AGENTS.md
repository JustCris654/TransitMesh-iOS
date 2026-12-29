# TransitMesh for iOS

Native iOS app (SwiftUI, Swift 6, iOS 26 or later) for the journey planner [TransitMesh](https://github.com/JustCris654/TransitMesh). [docs/product.md](docs/product.md) describes what the app does, [docs/design.md](docs/design.md) how it looks, and [docs/architecture.md](docs/architecture.md) how it is built and why. The evidence is in [docs/research/](docs/research/). Read the first three before you change anything.

## Commands

| What | Command |
| --- | --- |
| All checks before a commit | `scripts/check.sh` |
| The same checks and the UI tests | `scripts/check.sh --ui "<name or id of a simulator>"` |
| Only the tests of the `Core` package, without a simulator | `swift test --package-path Core` |
| Build for the simulator | `xcodebuild build -project TransitMesh.xcodeproj -scheme TransitMesh -destination 'generic/platform=iOS Simulator' -derivedDataPath build -quiet` |
| Sync the strings in the code to the String Catalog | `scripts/strings.sh` |
| Regenerate the API messages after a contract change | `scripts/generate.sh <checkout of the backend>` |
| Record the test responses again (run it during the day) | `scripts/record.sh <address of a backend> <address of a Pelias>` |
| Move a simulator along the journey in live guidance | `scripts/travel.py <id of the simulator>` |
| Format | `swift format --in-place --recursive App Card CardContent UITests Core/Sources/Domain Core/Sources/Guidance Core/Tests` |

The build output goes to `build/`, which git ignores. Measure performance only with `-configuration Release`.

**First time:** copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig` and set the addresses of a backend and a Pelias server. Without them the app builds but cannot reach a server. With a paid Apple account, also enable `APP_ENTITLEMENTS` there, so that live guidance alerts sound during a Focus. A free account cannot sign that entitlement, so it is off by default.

## Structure

| Where | What | May import |
| --- | --- | --- |
| `Core/Sources/Domain` | Domain types and rules | Foundation |
| `Core/Sources/Backend` | API calls, wire format, places stored on disk | Domain, SwiftProtobuf |
| `Core/Sources/Guidance` | The live guidance engine: where the traveller is on the journey, and what to show or announce | Domain |
| `Core/Proto`, `Core/Sources/Backend/Generated` | Copy of the API contract and its generated messages: written by the script, never by hand | |
| `Core/Tests` | Whole flows against recorded responses, whole journeys with simulated travellers | |
| `App/Map` | The only folder that uses MapKit | |
| `App/Navigation` | Router, pages, panel | |
| `App/Guidance` | Live guidance in the app: session, saved state, alerts, wording | |
| `Card`, `CardContent` | The Live Activity and its content. The extension only displays strings from the app: it has no strings and no logic of its own | ActivityKit, SwiftUI |
| `App/Design` | Rows, badges, formatting of times and distances | |
| `App/Screens` | One folder per screen, with a model if the screen has logic | |
| `UITests` | A few flows on a simulator | |
| `Config` | All build settings. The project file has none | |

Xcode synchronizes the folders: a new file needs no change in `project.pbxproj`.

## Rules

- **Language.** UI strings are in Italian, written in the code and collected in `App/Resources/Localizable.xcstrings`. Code, comments, documentation, prompts and commit messages are in English.
- **Natural technical English.** Use standard domain terms and direct sentences. Avoid literal translations from Italian and roundabout phrases. Write, for example, "Recheck transfers using real-time departure times", "daylight saving time transitions" and "origin stop name".
- **Never use the em dash character**, anywhere. `scripts/check.sh` searches for it.
- **Lean code.** Write code for what exists today, without unused parameters or types. Justify a new dependency in the architecture document.
- **Tests.** Write few tests, and make each one cover a whole flow. Never extract code only to test it, and do not test a trivial change.
- **Main thread.** `App` is isolated to the main actor. In this project an `async` function runs on the actor of its caller, so decoding, sorting and building map features must be `@concurrent`.
- **Times** are shown in the local time of the stop (`ServiceTime`), through the functions in `App/Design`. Never use a bare `.formatted()`.
- **Design.** Colour belongs to the lines: the rows and pages about a line have its tint, everything else is neutral. Behaviour belongs to the system: use its sheets, bars, lists, menus and controls before anything of our own, and follow Apple's Human Interface Guidelines. `docs/design.md` contains the rules, the parts that are not built yet, and the checks to make before a page is finished.
- **Failures** are never shown as an empty result. Each list has five states: loading, saved data, empty, failed, offline.
- **Accessibility** is part of every screen: a row is one element with one sentence, text uses text styles without fixed heights, colour is never the only signal, and reduced motion is respected.
- **The backend** is a separate project. When the app needs something from it, ask there. Do not work around it here.
- **Not in the repository:** server addresses, keys, personal data. Recorded responses come only from open feeds.
- **Commits** are atomic, build on their own and explain why.
