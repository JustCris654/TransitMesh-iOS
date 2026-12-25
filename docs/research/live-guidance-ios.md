# Live guidance on an iPhone in the pocket

Research date: 2026-12-24. Tested with Xcode 27.0 (27A266a) and the iOS 27.0 SDK, using a throwaway app in an iPhone 17 simulator with iOS 27.0 on an Apple M4 Max. No physical iPhone was used.

Live guidance accompanies a traveller through a journey, from the tap on "Avvia" (Start) to the arrival. It announces when to leave, board, get off and transfer. This document covers what iOS allows such a feature to do while the phone is locked. It records the findings and proposals of that date; [architecture.md](../architecture.md) describes the implementation.

Each claim names its source: **[measured]** by us in that simulator, **[docs]** Apple documentation page, **[SDK]** comment in a header of the installed SDK, **[WWDC]** transcript, **[Apple, forum]** answer from an Apple engineer, **[others]** measured by others, **[report]** a developer describes what happened to them, **[inferred]** our conclusion. "Search extract" means that the page itself could not be opened and only its text in a search result was read.

## Summary

**Live guidance can work with When In Use authorisation, the screen off and no push server of our own.** Five findings determine how:

1. **The newer location API is not enough on its own.** With `CLLocationUpdate.liveUpdates`, the system suspends the app 10 s after the last position [measured]. At a stop or in a tunnel, live guidance would stop working: no refresh, no "sta arrivando" (arriving) alert. `CLLocationManager` keeps the app running even when no position arrives [measured, docs].
2. **`CLLocationManager` is not enough either.** Only `liveUpdates` reliably relaunches the app after a crash or a kill, in about 3 s [measured, SDK]. We therefore need both, together with a `CLBackgroundActivitySession`.
3. **Swiping the app away in the app switcher ends live guidance.** Nothing relaunches the app [measured]. Two things survive: a notification that was already scheduled, and the button on the Live Activity, which restarts everything, even from the lock screen [measured].
4. **The first version has no speech and no audio background mode.** An app that plays audio in the background may lose the ability to update its Live Activity [Apple, forum; report]. Alerts are time-sensitive notifications, which Siri can read aloud through AirPods without any work on our side [docs].
5. **The Dynamic Island leaves us one narrow pill next to the camera**, with room for a symbol and a number [measured on a video of an iPhone 18 Pro in the simulator, a screenshot does not contain it]. The lock screen is the main surface for live guidance.

The remaining open questions are in section 10. All of them need a phone and a real journey: battery use, vibration in the pocket, and position quality on trains and the metro.

## Proposed decisions

| # | Decision | Alternatives | Confidence |
|---|---|---|---|
| 1 | `CLLocationManager` supplies the positions, `liveUpdates` runs alongside it only so that the system relaunches the app, and the app holds one `CLBackgroundActivitySession` | Only one of the two APIs; a Live Activity without a session | High in the simulator, to be repeated on a phone |
| 2 | When In Use authorisation only. If the traveller has allowed only approximate location, request precise location for the journey | Always authorisation | High |
| 3 | `desiredAccuracy` set to best, no distance filter, no automatic pause, `.otherNavigation` | Lower accuracy on long rides, once measured | High, battery use unknown |
| 4 | The app updates the Live Activity itself, and only when the displayed content changes | Push server; an update every second | High |
| 5 | When the traveller must act now: one time-sensitive notification, while the Live Activity updates silently | Live Activity alert; AlarmKit; critical alerts | Medium, needs a test on a phone |
| 6 | A scheduled notification that we keep postponing, as a safety net | Nothing | High |
| 7 | No speech, no Core Haptics in the background | `audio` background mode | High |
| 8 | Persist the state of the engine, not only the journey | Locate the traveller again after each relaunch | High |

## 1. Background location

### Which API

| | `CLLocationManager` | `CLLocationUpdate.liveUpdates` |
|---|---|---|
| How to enable background updates | `allowsBackgroundLocationUpdates = true`, `location` in `UIBackgroundModes` | Hold a `CLBackgroundActivitySession`, with the same background mode |
| Moving, screen locked | Updates continue | Updates continue: 2,171 positions in 36 minutes, no gap over 3 s [measured] |
| **No new position** (stationary, tunnel) | **App keeps running**: 0 suspensions in 32 minutes without a position, all 65 network requests answered [measured, with both APIs and a session; alone for 99 s] | **Suspended 10.0 s after the last position**, until a new one arrives (we stopped the test at 114 s) [measured] |
| Movement resumes | - | App wakes immediately, first position 0 s old [measured] |
| Crash, `exit`, kill by the system | Not reliable: relaunched in 2 of 6 attempts [measured] | Relaunched in 9 of 9 attempts, after 2.5 to 6.4 s, in the background [measured] |
| Configuration for our use | `activityType = .otherNavigation`: "cycling, scooters, trains, boats", also walking [SDK] | `.otherNavigation`. iOS 27 adds `.maritime` for "vehicular activities on the water" [SDK] |

Apple explains the difference as follows:

- `allowsBackgroundLocationUpdates`: when it is true and the updates start in the foreground, "Core Location configures the system **to keep the app running** to receive continuous background location updates" ([docs](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates)).
- The newer API: "Core Location **does not take measures to keep apps running continuously** when it has nothing to deliver to them" ([WWDC24 10212](https://developer.apple.com/videos/play/wwdc2024/10212/)). "At times your app might transition from the background running state to the suspended state" ([WWDC23 10180](https://developer.apple.com/videos/play/wwdc2023/10180/)).
- When the sensors report the phone as stationary, the newer API pauses by itself: "When the stationary property is set, you will stop getting updates until the device moves again" ([Apple, forum, 2025-12](https://developer.apple.com/forums/thread/810433)). "For now there is no other way to receive locations once stationary is detected" ([forum, 2024-09](https://developer.apple.com/forums/thread/763696)). In that thread, the pause came after about 10 minutes [report].
- A traveller who waits 20 minutes for a bus is in exactly this situation.

**Required settings.** Since iOS 16.4, the system may suspend an app that uses low accuracy and a distance filter. For continuous updates, "`distanceFilter` must not be set, or set to `kCLDistanceFilterNone`", "`desiredAccuracy` must be `kCLLocationAccuracyHundredMeters` or better" ([Apple, forum, 2023-03](https://developer.apple.com/forums/thread/726945)). Our `LocationService` uses a 10 m filter, which suits the lists but not live guidance. `pausesLocationUpdatesAutomatically` is true by default, and under When In Use authorisation a pause "ends access to location changes until the app launches again" ([docs](https://developer.apple.com/documentation/corelocation/cllocationmanager/pauseslocationupdatesautomatically)), so it must be false. With it set to false, an iPhone 15 on iOS 26 stood still for 20 minutes with the app in the background, and tracking resumed by itself when the phone moved again ([others](https://github.com/MerginMaps/mobile/pull/4813)).

**A Live Activity does not replace the session in our case.** Apple says that an app with a Live Activity receives updates "without any other additional setup" (WWDC23 10180). In our tests, 2 of 2 fresh launches stopped receiving positions 10 s after the app first went to the background, with `insufficientlyInUse`, although the Live Activity was present. Updates continued when the app was launched or opened a second time [measured, cause unknown]. With a session, updates continued every time.

**`CLServiceSession`** declares which authorisation and accuracy a feature needs. Iterating over `liveUpdates` creates one implicitly, unless `NSLocationRequireExplicitServiceSession` is set ([docs](https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background)). Creating one explicitly made no difference in our tests [measured]. The app already requests authorisation after a tap, so we would need an explicit session at most to request precise location. `showsBackgroundLocationIndicator` applies only to apps with Always authorisation: under When In Use, the indicator is always shown [SDK].

A third-party page claims that iOS 27 stops `.otherNavigation` after 30 minutes. We did not see this in 36 minutes on 27.0 [measured], and the [release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) do not mention Core Location.

### When the app is suspended or terminated

| Event | Location updates afterwards | Live Activity | What the traveller sees |
|---|---|---|---|
| Suspended because no positions arrive (newer API only) | Resume with the first movement | Stays, becomes `stale` after its stale date | Nothing in the meantime |
| Crash, `exit(0)`, SIGKILL | App relaunched in the background in about 3 s; session, positions, network and Live Activity continue [measured] | Found again in `Activity.activities` [measured] | A gap of 3 to 7 s |
| **Swiped away in the app switcher** | **Ended.** Not relaunched in two attempts, of 2 and 5 minutes, while moving [measured] | Leaves the Dynamic Island, stays on the lock screen, `stale` 2 minutes after its last update [measured] | The safety-net notification; the button on the Live Activity |
| Phone restarted | Ended [inferred] | Not tested | - |
| App updated or reinstalled | Relaunched in the background [measured, for an installation from Xcode] | - | On a physical phone, the blue location indicator can stay until a restart ([report](https://developer.apple.com/forums/thread/840628)) |

- Apple: "Your app will remain visible in this way until location updates are stopped or your app is **killed by the user**" [SDK, `CLLocationManager.h`]. WWDC23 lists "user close" among the cases that the system recovers "in most cases". The simulator does not recover it: `locationd` logs `isUserKill: 1` and never relaunches the app. One developer observed the opposite on an iPhone with iOS 27.2 ([report](https://github.com/anhtuank7c/expo-background-geolocation/pull/57)). Do not rely on either behaviour.
- **After a relaunch by the system, the app must resume its session and updates immediately**: "only a few seconds after the app is launched again" (WWDC24 10212), and a session "which is not resumed immediately on next run will end" [SDK, `CLBackgroundActivitySession.h`]. This belongs in `App.init` or `didFinishLaunching`, before any asynchronous work.
- `UIApplication.applicationState` in `didFinishLaunching` is `.background` even when a person opens the app [measured], so it does not reveal who launched the app. The saved journey must decide: if live guidance was running, resume it.
- The launch option `.location` is deprecated in iOS 26 [SDK].
- Files that the app reads after such a relaunch must not use the `.complete` file protection: such a file "is accessible only when the device is unlocked". The default protection is suitable ([docs](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files)).

### Underground, trains, boats

| Environment | What is known |
|---|---|
| Metro | "Satellite and terrestrial signals cannot penetrate the ground" ([study in London, 2019](https://www.mdpi.com/1424-8220/19/19/4184)). iOS then derives the position from Wi-Fi and cell towers, and can be **wrong while reporting good accuracy**: "a location update with a high-accuracy value but with the coordinates around point A when the user is actually around point B" ([report](https://developer.apple.com/forums/thread/781287), [worse since iOS 26.1](https://developer.apple.com/forums/thread/802721), search extract) |
| How Transit handles it | A model based on the accelerometer counts stations without a signal. It is right 90% of the time and was trained on rides by Transit's staff ([Transit](https://blog.transitapp.com/go-underground/)). Not for a first version |
| Train | The windows of a Chinese high-speed train blocked 39% of the GPS signals and reduced signal strength by up to 20 dB-Hz, and the error grew by 2.7 to 4.8 m, with a geodetic receiver ([study, 2020](https://link.springer.com/article/10.1186/s43020-020-00013-z), search extract). We found no measurement with an iPhone |
| On foot | Three phones from 2017 were within 10 m about 95% of the time ([study](https://onlinelibrary.wiley.com/doi/10.1155/2017/6750346), search extract). We found no comparison between a phone in a pocket and one in the hand |

`CLLocation` also provides `speed` with `speedAccuracy`, which browsers hide or blend with other values. The engine derives speed from successive positions. Port that logic unchanged, record both values and compare them later [inferred].

### Battery

Apple publishes no figures, only guidance: "Requesting higher accuracy than you need causes Core Location to power up additional hardware" ([Energy Guide](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/LocationBestPractices.html)), and `kCLLocationAccuracyBestForNavigation` "only while the device is plugged in" ([docs](https://developer.apple.com/documentation/corelocation/kcllocationaccuracybestfornavigation)).

| Measured by others | Phone | Result | In % per hour, our calculation |
|---|---|---|---|
| High-accuracy location, indoors, black screen, app in the foreground ([study, 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13211051/)) | iPhone 14 Pro | "about 30 min per percent", but also "∼30 h" in total: the two figures do not agree | 2 to 3.3 |
| The same | iPhone 13 Pro | "20 min" per percent, "20 h" in total | 3 to 5 |
| The same without any sensor | 14 Pro, 13 Pro | 55 h, 51 h | 1.8, 2.0 |
| The same with an accuracy of 100 m | 13 Pro | "up to 20 h of additional runtime" | - |
| 12 h in the background, 10 m versus 100 m ([test, 2015](https://evgenii.com/blog/power-consumption-of-location-services-in-ios/)) | iPhone 6 Plus | 22% versus 4% | 1.8 versus 0.3 |

Two hours of live guidance may therefore cost **4 to 10% of the battery** for location alone, on phones from 2021 and 2022, including the phone's baseline consumption [inferred, from a test that stood still indoors]. Radio, network requests and the Live Activity add to that.

**Possible savings.** During an hour-long ride, nothing needs 5 m accuracy. `desiredAccuracy` can be relaxed to 100 m until about 10 minutes before the stop where the traveller gets off. It must not be relaxed further, because of the iOS 16.4 behaviour described above. However, the engine ignores positions with an accuracy worse than 100 m, and cell-based positions between two stations can be worse than that. Measure the simple version on a phone first, then decide.

**Updating the Live Activity costs more than running live guidance.** CPU time per minute on the locked simulator [measured]:

| | One update per second | One update every 30 s |
|---|---|---|
| Our app, with logging and network; the first column also with one position per second | 0.2 s | 0.1 s |
| Our extension, which draws the Live Activity | 6.4 s | 0.2 s |
| Render server (`backboardd`) | 16.1 s | 0.3 s |
| Other system processes | 1.9 s | 0.7 s |

The absolute values are those of a Mac. The ratio is what matters: each update wakes the extension and redraws the lock screen.

## 2. Live Activity without a push server

| Question | Answer |
|---|---|
| Start | Only from the foreground. From the background it fails with `visibility` [measured]. A `LiveActivityIntent`, which backs a button, may start one from the background ([docs](https://developer.apple.com/documentation/appintents/liveactivityintent)) |
| Update from the background | Works with the location background mode: 36 minutes at one update per second, 1 to 31 ms each [measured] |
| Update frequency | Apple publishes no limit for updates made by the app. "We purposely discourage and throttle update frequencies similar to a now playing experience", and other background types "can allow for more frequent updates, but this behavior is not explicitly supported" ([Apple, forum, 2024](https://developer.apple.com/forums/thread/748569)). The update budget and `NSSupportsLiveActivitiesFrequentUpdates` concern push updates |
| Size | 4 KB in total. 3,095 bytes were delivered, 5,095 were **dropped without an error to the app**, with only a line in the system log: "Payload maximum size exceeded" [measured] |
| 8-hour limit | The system schedules the end exactly 8 h after the start [measured in its log]. The Live Activity then stays on the lock screen for up to 4 h more ([docs](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)) |
| `staleDate` | Takes effect even when the app is not running, but not earlier than **2 minutes after the last update**: with 30 s and 60 s, the Live Activity became stale after 120 s [measured] |
| First use | Below the Live Activity, the lock screen asks "Vuoi consentire le attività in tempo reale da ...?" (whether to allow Live Activities from the app). The prompt makes the Live Activity much taller. Updates continue in the meantime, and after half an hour without an answer the prompt was gone [measured] |
| Dimmed screen | A countdown shows "9:--" and drops the seconds [measured]. "The system doesn't perform animations on Always-On displays" ([HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities)). Show minutes, never seconds |
| Dynamic Island | On the locked screen it shows two elements: the system's location indicator first, then our Live Activity in its `minimal` presentation [measured, in the accessibility tree and in one screenshot]. This is the same with the session, with `CLLocationManager` and with neither. Over another app it shows one pill with both parts of the `compact` presentation, about 62 points wide [measured on a video, with live guidance running]. Both presentations must convey something useful: the minutes or the number of stops left |
| Landscape | New in iOS 27: the compact and minimal presentations also appear in landscape, and `isDynamicIslandLimitedInWidth` reports when space is limited ([WWDC26 223](https://developer.apple.com/videos/play/wwdc2026/223/)) |
| Buttons | Run in the app's process, which the system launches when needed. `authenticationPolicy` is `alwaysAllowed` by default: "to run at any time, including when the device is locked" ([docs](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy)). Some developers were nevertheless asked to unlock ([report](https://developer.apple.com/forums/thread/801072), search extract). The simulator has no passcode |
| **Button after the app was swiped away** | After a tap on the locked screen, the app launched, the session was refused for 0.1 s and then became active, and positions and network resumed. The app stayed alive for the next 2 minutes while stationary [measured] |
| Apple Watch | The Live Activity appears in the Smart Stack automatically. "Update synchronization is budgeted", and with a poor connection "Start, End, and alerting updates are prioritized" ([WWDC24 10068](https://developer.apple.com/videos/play/wwdc2024/10068/)) |
| CarPlay | Appears automatically, without a CarPlay entitlement and without buttons. An alert becomes a notification at the bottom when the dashboard is hidden ([WWDC25 216](https://developer.apple.com/videos/play/wwdc2025/216/)). `supplementalActivityFamilies([.small])` provides a dedicated layout for Watch and CarPlay |
| `relevanceScore` | Only ranks several Live Activities of the same app. We have one |
| End | End it as soon as the journey ends. As for how long it stays visible, "in most cases, 15 to 30 minutes is adequate" (HIG) |

One known bug to avoid: on iOS 27.0.1, ActivityKit can block indefinitely when an app observes push tokens at launch ([report](https://github.com/braze-inc/braze-swift-sdk/issues/205)). We do not request a push token.

## 3. Alerts

### Alert channels with the phone in a pocket

| Channel | Breaks through Focus and scheduled summary | Ignores the silent switch | Requires | In the background |
|---|---|---|---|---|
| Notification, `active` | No | No | Permission | Works [measured] |
| **Notification, `timeSensitive`** | **Yes** ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)) | No | Permission, entitlement: **paid account** | Works. Without the entitlement it is treated as a normal notification, without an error [measured] |
| Critical alert | Yes | Yes | Apple's approval: "extremely rare", "health and safety" (HIG) | Not an option for us |
| Live Activity alert | The system assigned it the urgency "Time-Sensitive" **without any entitlement** [measured, in its log] | Not known | Live Activities allowed | Works [measured] |
| AlarmKit | "Overrides both a device's focus and silent mode" ([docs](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)) | Yes | Its own permission, no entitlement | Not proven: the simulator denied the permission without a prompt |
| Core Haptics | - | - | - | No: the engine stops when "the user has put your app in the background" ([docs](https://developer.apple.com/documentation/corehaptics/preparing-your-app-to-play-haptics)) |
| `AudioServices`, vibration | - | - | - | Not documented. Some apps use it ([report](https://github.com/it-is-i-lobster-tail/wind-run/pull/43), search extract). A simulator has no vibration motor |
| Speech, custom sounds | - | Yes, category `.playback` [SDK] | `audio` background mode | See [In-app speech](#in-app-speech) |

- **In silent mode, vibration is all that remains**, and a system setting determines whether a notification then vibrates ([Apple Support](https://support.apple.com/en-gb/127222)). We cannot choose the pattern: a notification has no equivalent of the "long" vibration that the web app uses for "Scendi alla prossima" (get off at the next stop).
- Time-sensitive notifications are for an event that is "happening now or will happen within an hour" (HIG). An alert to get off qualifies; a turn does not.
- HIG: "don't use push notifications alongside Live Activities for the same updates". We interpret this as one alert per event: the Live Activity updates silently, and the notification makes the sound.

**Why a notification and not a Live Activity alert.** A notification stays in Notification Centre, Siri can read it aloud, its vibration is familiar, and it works when Live Activities are turned off. In favour of the Live Activity alert are Apple Watch, CarPlay and time-sensitive urgency without a paid account. Each takes one line of code, so test both on real journeys.

### AirPods

When the phone is locked and a notification is time sensitive, "Siri plays a tone, then announces the notification automatically" ([Apple Support](https://support.apple.com/en-gb/102536)). This provides speech without an audio session, if the traveller has turned the setting on. The title alone must therefore be a complete instruction: "Scendi alla prossima: Rovereto" (get off at the next stop: Rovereto).

### In-app speech

- `AVSpeechSynthesizer` needs the `audio` mode in the background: playback is refused "usually because of a lack of audio key in its Info.plist" [SDK, `AudioSessionTypes.h`]. Mapbox requires `audio` and `location` ([docs](https://docs.mapbox.com/ios/navigation/api/2.23.1/)).
- While an app was using that mode, updates to its Live Activity were refused: "Process is only playing background media so is forbidden to update activity" ([report in the thread](https://developer.apple.com/forums/thread/748569); one commenter says that it has worked since iOS 18.3).
- The simulator spoke from the background without the mode. That proves nothing, because its audio session is a different implementation (`AVAudioSessionImpl_Simulator`) [measured].
- If we add speech: category `.playback`, mode `.voicePrompt`, options `.duckOthers` and `.interruptSpokenAudioAndMixWithOthers`, active only during the sentence, then `setActive(false, .notifyOthersOnDeactivation)` ([Apple's guide for navigation apps](https://developer.apple.com/library/archive/documentation/Audio/Conceptual/AudioSessionProgrammingGuide/AudioGuidelinesByAppType/AudioGuidelinesByAppType.html)). Speech would be the best channel for turns on foot, so it is the first thing to look at after the first version.

### The safety net

The safety net is a notification scheduled for "in 3 minutes" and rescheduled every 30 s with the same identifier. It fires only if the app stops postponing it. In a test with a delay of 30 s, rescheduled every 10 s, it arrived on time after the app had been swiped away [measured]. Its text is "La guida si è fermata. Apri TransitMesh per continuare" (guidance has stopped, open TransitMesh to continue). Without it, a traveller who swipes the app away on a train gets no warning.

A notification with a location trigger (`UNLocationNotificationTrigger`) works with When In Use authorisation, because "the system actually monitors the regions" ([docs](https://developer.apple.com/documentation/usernotifications/unlocationnotificationtrigger)). It could therefore announce "Scendi" (get off) even when the app is not running. The simulator accepted it but never delivered it, neither when passing through the region at 35 m/s nor when staying in it for 75 s [measured]. Test it on a phone before relying on it.

## 4. Network

- While location updates are running, the regular `URLSession` works: 37 of 37 requests succeeded in 36 minutes, the last one after 36 [measured]. No background session or background task is needed.
- This works because the app is not suspended. "Using location updates in order to perform arbitrary functions like trying to keep a web socket active is not a valid use case" ([Apple, forum](https://developer.apple.com/forums/thread/763696)). Requesting the status of the traveller's ride every 20 to 60 s is part of live guidance; a permanent connection would not be.
- After a gap, the request in progress can fail with a lost connection. The client already retries it once.

## 5. Screen

Set `isIdleTimerDisabled = true` only while the live guidance page is in the foreground, as Apple allows for "mapping apps" ([docs](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled)). The web app needed the screen on. Here it is only a convenience: keep it on while walking with the map, but not on a train. The system restores the idle timer when the app leaves the foreground [inferred].

## 6. Permissions, review, privacy

**Order of the prompts after a tap on "Avvia"**, each preceded by a sentence of explanation: location; precise location, if only approximate location is allowed; notifications. Without location, nothing keeps the app alive in the pocket. Live guidance then works only while the app is open, with buttons as on the web, and can schedule time-based notifications before the screen turns off.

| Key | Text |
|---|---|
| `NSLocationWhenInUseUsageDescription` | "Per mostrarti cosa parte vicino a te, per iniziare un viaggio da dove sei e, quando avvii la guida, per accompagnarti anche con lo schermo spento." |
| `NSLocationTemporaryUsageDescriptionDictionary`, new key `Guidance` | "Per dirti dove girare e quando scendere serve la posizione esatta, fino alla fine del viaggio." |
| `UIBackgroundModes` | `location` |
| `NSSupportsLiveActivities` | yes |

- Temporary precise location does not expire while the phone is in the pocket: it "will remain as long as the background location indicator remains enabled" [SDK]. With approximate location alone, position-based guidance is not possible: the system delivers updates rarely, and they can be up to 20 minutes old [SDK].
- **Guideline 2.5.4**: apps "may only use background services for their intended purposes: VoIP, audio playback, location, task completion, local notifications, etc." Rejections usually concern apps that declare the mode and have no feature that needs it (search extracts of several threads), in one case "despite clear UI, in-app onboarding, video, and detailed notes" ([report](https://developer.apple.com/forums/thread/826849), search extract). Therefore, declare the mode only in the version that ships live guidance, explain it in the review notes and add a video. The reviewer is not in Italy, so "Avvia" must be available far from the origin.
- **5.1.1**: a privacy policy is required in the App Store and in the app, even when nothing is collected. "Ensure your purpose strings clearly and completely describe your use of the data." **5.1.5**: consent is required before location is used or sent. **2.4.2**: "Apps should not rapidly drain battery" ([guidelines](https://developer.apple.com/app-store/review/guidelines/), read in part).
- **App Privacy label.** "Collect" means sending data off the device so that it can be read "for a period longer than what is necessary to service the transmitted request in real time" ([Apple](https://developer.apple.com/app-store/app-privacy-details/)). Live guidance changes nothing here: the refresh of the rides carries no position, only a new search does, and a recorded track stays on the phone until the traveller shares it. "Data Not Collected" is accurate if the server and whatever sits in front of it retain no positions. The project owner has to confirm that.

## 7. What each environment supports

| | Simulator | Free account and an iPhone | Paid account |
|---|---|---|---|
| Background location, session, relaunch | Logic yes, quality no | Yes | - |
| Live Activity started by the app | Yes | Yes [inferred: no entitlement exists for it] | - |
| Notifications, `active` | Yes | Yes | - |
| **Time-sensitive notifications** | Yes, with the entitlement | **No** | **Yes** |
| Critical alerts, CarPlay app | - | No | Only with Apple's approval |
| Push | - | No | Yes |
| App groups | Yes | Yes | - |
| Vibration, silent switch, Focus, AirPods, Watch | No | Yes | - |
| Battery (Power Profiler, on the phone without a Mac: [WWDC25 226](https://developer.apple.com/videos/play/wwdc2025/226/)) | No | Yes | - |
| TestFlight | - | No | Yes |

Xcode includes a list of which account types may use each capability (`DVTPortalCachedPortalCapabilities.json`, `validTeamTypes`): time-sensitive notifications, push and critical alerts exclude `XCODE_FREE_PROGRAM`; app groups do not. AlarmKit, Live Activities and background location are not in the list. An app signed with a free account expires after 7 days.

**The first tests on real journeys therefore need only an iPhone and a free account.** Until there is a paid account, the Live Activity alert is the only candidate that may break through a Focus.

## 8. Measurements

The test app read its switches from a file and logged one line per event. `simctl location start` simulated a route from Trento to Rovereto. Locking, swiping and tapping were done through the device tool. "Kill" means SIGKILL to our app's process.

| Test | Result |
|---|---|
| Newer API, session, locked, moving | 36 min in the background, 2,171 positions, no gap over 3 s (the app logs any longer gap), 0 suspensions, 37 of 37 requests |
| The same, no new position | Last position 09:34:21.1, `locationd` releases its hold on the app 09:34:31.1, suspended 09:34:31.2. Woken at 09:36:24.5 by movement |
| `CLLocationManager`, no new position | Keeps running, observed for 99 s |
| Both and a session, signal lost (`simctl location clear`) | 31 min 49 s without a position: 0 suspensions, 65 of 65 requests, Live Activity up to date, notification delivered after 31 min. Signal back at 10:49:37: first position in the same second, 0 s old |
| Kill in the background, 2 each | Newer API with session 2.9 and 3.0 s. Both with session 2.5 and 3.1 s. Both without session 2.7 and 3.3 s. `CLLocationManager` with session: once 2.5 s, once never. Without session: never |
| Crash; `exit(0)`; kill of a process that the system had launched | 6.4 s; 2.7 s; 3 s. `CLLocationManager` alone after `exit(0)`: 2.6 s; with session: never |
| Swiped away | Never relaunched (2 attempts). The safety-net notification arrived on time, 30 s after it was last postponed. Live Activity stale after 2 min |
| Button on the lock screen after that | App running in the background, position after 0.2 s, stayed alive with the phone stationary |
| Notification from the background | Accepted in 3 to 12 ms, shown on the lock screen, sound requested; labelled "TEMPESTIVA" (time sensitive) with the entitlement |
| Live Activity: 3,095 and 5,095 bytes; start from the background | Accepted; dropped silently; `visibility` |
| Core Haptics in the simulator | `supportsHaptics` false |

These measurements have limits. The simulator runs the real `locationd`, `runningboardd` and `liveactivitiesd` of iOS 27.0, so the suspension and relaunch rules should hold on a phone. It has no GPS, no motion sensors (`stationary` never became true), no memory pressure, no thermal limits, no passcode and no vibration motor, and its audio code is different. iOS 26 was not tested, because its runtime is not installed.

## 9. Implications for the app

**New components.** One service that owns live guidance (`GuidanceSession`, created in `App.init`), a second mode for `LocationService` (which discards the positions from `liveUpdates`, because otherwise each one arrives twice), one extension for the Live Activity, and the engine in `Domain`. No app group is needed: ActivityKit carries the state, and the buttons run in the app.

**The web engine is ported unchanged; only what surrounds it differs:**

| Web | iPhone |
|---|---|
| The engine receives `hidden` when the page goes away and `visible` when it comes back | Moving to the background is **not** `hidden`, because positions keep arriving. Send the pair only for a real gap: the one-second clock jumped by more than `HIDDEN_S` (20 s), or the app was relaunched |
| After a pause: locate the traveller again, and ask them to confirm where they are on the journey | Rare. A relaunch takes 3 to 7 s, less than `HIDDEN_S`, so with the saved **state** the engine continues without asking. The web app saves only the journey |
| No signal: the clock keeps going, "dovrebbe essere" (should be) | The same, and it works in the pocket, because `CLLocationManager` keeps the app running |
| The screen stays on, or live guidance stops | Only for the map |
| Refreshes stop while the page is hidden | Refreshes continue, every 20 to 60 s as in `getNeeds` |
| Half an hour after the end of the journey, the app stops sending requests | **Location updates must stop then too**, otherwise a forgotten app drains the battery |
| Journey kept for 12 hours | The Live Activity ends after 8. For a night train, a "Continua" (continue) button on it could start a new one, in a later version |

**Messages.** The three signals of `messages.ts` become two:

| Signal on the web | Messages | On the iPhone |
|---|---|---|
| Sound, urgent | `leave_now`, `arriving`, `canceled`, `change_lost`, `next_off`, `last_stop`, `passed`, `off_route` | Time-sensitive notification with sound, plus the Live Activity. The identifier is the alert key, including the stop, so a repeated alert replaces the previous one |
| Short vibration | `missed`, `gone`, `delay`, `late_risk`, `rerouted`, `change_risk`, `stay_on`, `boarded`, `at_stop`, `off_here`, `arrived` | Live Activity only, plus a haptic in the foreground. Find out on real journeys whether `missed` and `gone` need more |
| Soft tone | `turn` | Live Activity only. Travellers would silence a notification for every corner on the first day |

A notification that is no longer true (for example, because the traveller got off) is removed from the lock screen.

**The Live Activity** shows one instruction, the line, the minutes as a self-updating time (`Text(timerInterval:)`) and the number of stops left. It is updated when one of these changes, about once a minute. Its `staleDate` is 3 minutes ahead. Once that is reached, the Live Activity shows "Guida ferma: apri TransitMesh" (guidance stopped: open TransitMesh). It has one button that matches the phase: "Sono a bordo" (I am on board) or "Sono sceso" (I got off).

**Order of work.** First the engine with its fixtures, then the session in the foreground, then the background with the Live Activity and notifications, then tests on real journeys. The first two steps do not depend on anything in this document.

## 10. Open questions that need a phone

| Question | How to find out | Acceptance criterion |
|---|---|---|
| Battery use in one hour of walking, one on a train, one on the metro | Power Profiler on the phone, and the percentage before and after, screen off | Under 5% per hour |
| Does it run for 3 hours in a pocket, with music and camera in use | Our log, count the gaps | No gap over 20 s that the engine does not notice |
| Phone stationary for 30 minutes at a stop | The same | The "Sta arrivando" alert arrives |
| Position on regional trains, high-speed trains, the metro in Rome and Milan, the vaporetto (water bus) | Record tracks, including `speed` and `speedAccuracy` | They become fixtures |
| Wrong positions with a small accuracy radius in the metro | The same tracks | The engine does not announce "Scendi" too early |
| Which alert is noticeable in the pocket: silent mode, Focus, summary, Always-On | Notification and Live Activity alert, ten each | 10 of 10 noticed |
| Siri in AirPods, with Italian text | By ear | Understood without the phone |
| Button on the lock screen with a passcode | One tap | No unlocking |
| Swipe in the app switcher, phone restart, "Consenti una volta" (Allow Once), Low Power Mode | One attempt each | The safety-net notification arrives |
| Does the notification with a location trigger arrive when the app is not running, and how late | The second-to-last stop of a bus ride | Decides whether we use it |
| Live Activity after an hour of one update per minute | Look at it | Never older than its `staleDate` |

## Not verified

- **Pages that did not open.** Apple's forum refuses many readers: threads 802721, 801072, 825427, 826849, 840628 and those on 2.5.4 are known only from search extracts or from the list of threads. Threads 726945, 748569, 763696, 781287, 784409, 810433 and 863104 were read.
- **The 2024-09 post on "stationary"** is by a user called siraj123. The header of the session was written by a Siraj Abidi of Apple. They are probably the same person, but the post is not marked as coming from Apple.
- **AlarmKit.** Nothing could be proven: the simulator answered `denied` in four attempts, without showing a prompt. Alarms that came late or not at all on locked phones have been reported ([thread](https://developer.apple.com/forums/thread/825427), search extract).
- **Why a Live Activity alone was not enough** after the first launch.
- **iOS 26.** All tests ran on 27.0.
- **Free account.** We inferred from the list in Xcode that Live Activities and the location background mode work with it.
- **Guidelines.** Read without the last part of the page.
