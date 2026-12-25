# Live guidance on an iPhone in the pocket

Research of 2026-12-24. Xcode 27.0 (27A266a), iOS 27.0 SDK. Proofs on a throwaway app in an iPhone 17 simulator with iOS 27.0, on an Apple M4 Max. No iPhone was used.

Each claim says where it comes from: **[measured]** by us in that simulator, **[docs]** page of Apple, **[SDK]** comment in a header of the installed SDK, **[WWDC]** transcript, **[Apple, forum]** answer of an Apple engineer, **[others]** measured by others, **[report]** a developer describes what happened to them, **[inferred]** our conclusion. "Search extract" means that the page itself could not be opened, only its text in a search result.

## The answer

**Yes, it can work with "when in use", the screen off and no server of ours that pushes.** Five things decide whether it does:

1. **The newer location API is not enough on its own.** `CLLocationUpdate.liveUpdates` lets the system suspend the app 10 s after the last position [measured]. Standing at a stop or in a tunnel, the guidance would stop thinking: no refresh, no "sta arrivando". `CLLocationManager` keeps the app running without any position [measured, docs].
2. **`CLLocationManager` is not enough either.** Only `liveUpdates` brings the app back reliably after a crash or a kill, in about 3 s [measured, SDK]. So use both, with a `CLBackgroundActivitySession`.
3. **Who swipes the app away ends the guidance.** Nothing starts it again [measured]. Two things survive: a notification that was set before, and the button of the Live Activity, which revives everything, also from the lock screen [measured].
4. **No speech and no audio background mode in the first version.** An app that plays in the background may lose the updates of its Live Activity [Apple, forum; report]. Alerts are time sensitive notifications, which Siri can read into AirPods by itself [docs].
5. **The Dynamic Island leaves us one narrow pill next to the camera**, with room for a symbol and a number [measured on a video of an iPhone 18 Pro in the simulator, a screenshot does not contain it]. The lock screen is the real page of the guidance.

What is still open is in the last section, and all of it needs a phone and a street: battery, vibration in the pocket, the quality of the position in trains and metro.

## Decisions proposed

| # | Decision | Alternatives | Confidence |
|---|---|---|---|
| 1 | `CLLocationManager` for the positions, `liveUpdates` next to it only to be started again, one `CLBackgroundActivitySession` | Only one of the two APIs; Live Activity without a session | High in the simulator, to repeat on a phone |
| 2 | "When in use" only, exact position asked for the journey when only the approximate one is allowed | "Always" | High |
| 3 | `desiredAccuracy` best, no distance filter, no automatic pause, `.otherNavigation` | Less accuracy on long rides, after a measurement | High, battery unknown |
| 4 | Live Activity fed by the app, changed only when what it shows changes | Push server; an update each second | High |
| 5 | "Do something now": one time sensitive notification, and the Live Activity changes without a sound | Alert of the Live Activity; AlarmKit; critical alerts | Medium, a phone decides |
| 6 | A notification that we keep pushing back, as a safety net | Nothing | High |
| 7 | No speech, no Core Haptics in the background | `audio` background mode | High |
| 8 | The state of the engine on the disk, not only the journey | Find the traveller again after each restart | High |

## 1. Position in the background

### Which API

| | `CLLocationManager` | `CLLocationUpdate.liveUpdates` |
|---|---|---|
| Who asks for the background | `allowsBackgroundLocationUpdates = true`, `location` in `UIBackgroundModes` | A `CLBackgroundActivitySession` that is held, same background mode |
| Moving, screen locked | Goes on | Goes on: 2,171 positions in 36 minutes, no gap over 3 s [measured] |
| **No new position** (still, tunnel) | **App keeps running**: 0 suspensions in 32 minutes without a position, all 65 requests to the network answered [measured, with both APIs and a session; alone for 99 s] | **Suspended 10.0 s after the last position**, for as long as nothing comes (we stopped at 114 s) [measured] |
| Movement again | - | App wakes up at once, first position 0 s old [measured] |
| Crash, `exit`, kill by the system | Not reliable: started again in 2 of 6 tries [measured] | Started again in 9 of 9 tries, after 2.5 to 6.4 s, in the background [measured] |
| Configuration for us | `activityType = .otherNavigation`: "cycling, scooters, trains, boats", also walking [SDK] | `.otherNavigation`. iOS 27 adds `.maritime` for "vehicular activities on the water" [SDK] |

Why, in Apple's words:

- `allowsBackgroundLocationUpdates`: when it is true and the updates start in the foreground, "Core Location configures the system **to keep the app running** to receive continuous background location updates" ([docs](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates)).
- The newer API: "Core Location **does not take measures to keep apps running continuously** when it has nothing to deliver to them" ([WWDC24 10212](https://developer.apple.com/videos/play/wwdc2024/10212/)). "At times your app might transition from the background running state to the suspended state" ([WWDC23 10180](https://developer.apple.com/videos/play/wwdc2023/10180/)).
- On the phone that sensors see as still, it pauses by itself: "When the stationary property is set, you will stop getting updates until the device moves again" ([Apple, forum, 2025-12](https://developer.apple.com/forums/thread/810433)). "For now there is no other way to receive locations once stationary is detected" ([forum, 2024-09](https://developer.apple.com/forums/thread/763696)). In that thread it came after about 10 minutes [report].
- A person who waits 20 minutes for a bus is that case.

**Settings that must not be forgotten.** Since iOS 16.4 the system may suspend an app with low accuracy and a distance filter. For continuous positions, "`distanceFilter` must not be set, or set to `kCLDistanceFilterNone`", "`desiredAccuracy` must be `kCLLocationAccuracyHundredMeters` or better" ([Apple, forum, 2023-03](https://developer.apple.com/forums/thread/726945)). Our `LocationService` has a filter of 10 m today: right for the lists, wrong for the guidance. `pausesLocationUpdatesAutomatically` is true by default, and for "when in use" a pause "ends access to location changes until the app launches again" ([docs](https://developer.apple.com/documentation/corelocation/cllocationmanager/pauseslocationupdatesautomatically)): it must be false. With it false, an iPhone 15 on iOS 26 that stood still for 20 minutes in the background went on by itself ([others](https://github.com/MerginMaps/mobile/pull/4813)).

**A Live Activity alone is not a session for us.** Apple says that with one the app receives updates "without any other additional setup" (WWDC23 10180). Here, in 2 of 2 fresh starts the positions ended 10 s after the first time in the background, with `insufficientlyInUse`, although the Live Activity was there. They went on when the app was started or opened a second time [measured, cause unknown]. With a session it worked each time.

**`CLServiceSession`** says which permission and which accuracy a feature needs. Whoever reads `liveUpdates` gets one without asking for it, unless `NSLocationRequireExplicitServiceSession` is set ([docs](https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background)). With and without one of our own we saw no difference [measured]. We ask with a tap already, so we need it at most to ask for the exact position. `showsBackgroundLocationIndicator` is only for apps with "always": with "when in use" the mark is always there [SDK].

A page of a third party says that iOS 27 stops `.otherNavigation` after 30 minutes. We saw nothing of it (36 minutes with it on 27.0) [measured], and the [release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) have no word on Core Location.

### When the app goes away

| What happens | Position after it | Live Activity | What the traveller gets |
|---|---|---|---|
| Suspended for lack of positions (newer API only) | Comes back with the first movement | Stays, `stale` after its date | Nothing in between |
| Crash, `exit(0)`, SIGKILL | App started again in the background in about 3 s; session, positions, network and Live Activity go on [measured] | Found again in `Activity.activities` [measured] | A gap of 3 to 7 s |
| **Swiped away in the app switcher** | **Ended.** Not started again in two tries, 2 and 5 minutes long, while moving [measured] | Leaves the island, stays on the lock screen, `stale` 2 minutes after its last change [measured] | The safety notification; the button of the Live Activity |
| Phone restarted | Ended [inferred] | Not tried | - |
| App updated or installed again | Started again in the background [measured, for an installation from Xcode] | - | On a phone the blue mark can stay until a restart ([report](https://developer.apple.com/forums/thread/840628)) |

- Apple: "Your app will remain visible in this way until location updates are stopped or your app is **killed by the user**" [SDK, `CLLocationManager.h`]. WWDC23 counts "user close" among the cases that it recovers "in most cases". The simulator does not: `locationd` writes `isUserKill: 1` and never starts the app. One developer saw the contrary on an iPhone with iOS 27.2 ([report](https://github.com/anhtuank7c/expo-background-geolocation/pull/57)). Do not build on either.
- **After a start by the system the app must take everything again at once**: "only a few seconds after the app is launched again" (WWDC24 10212), and a session "which is not resumed immediately on next run will end" [SDK, `CLBackgroundActivitySession.h`]. This belongs in `App.init` or `didFinishLaunching`, before anything asynchronous.
- `UIApplication.applicationState` in `didFinishLaunching` is `.background` also when a person opens the app [measured]. It cannot tell who started it. The saved journey must decide: a guidance was running, so go on.
- The launch option `.location` is deprecated in iOS 26 [SDK].
- What must be read after such a start may not have the file protection `.complete`: such a file "is accessible only when the device is unlocked". The default is right ([docs](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files)).

### Underground, trains, boats

| Place | What is known |
|---|---|
| Metro | "Satellite and terrestrial signals cannot penetrate the ground" ([study in London, 2019](https://www.mdpi.com/1424-8220/19/19/4184)). iOS then places the phone by Wi-Fi and cells, and can be **wrong with a good accuracy**: "a location update with a high-accuracy value but with the coordinates around point A when the user is actually around point B" ([report](https://developer.apple.com/forums/thread/781287), [worse since iOS 26.1](https://developer.apple.com/forums/thread/802721), search extract) |
| What Transit did about it | A model on the accelerometer that counts stations without a signal, right 90% of the time, trained on rides of its staff ([Transit](https://blog.transitapp.com/go-underground/)). Not for a first version |
| Train | The windows of a Chinese high-speed train took away 39% of the GPS signals and up to 20 dB-Hz, and the error grew by 2.7 to 4.8 m, with a geodetic receiver ([study, 2020](https://link.springer.com/article/10.1186/s43020-020-00013-z), search extract). No measurement with an iPhone was found |
| On foot | Three phones of 2017 were within 10 m about 95% of the time ([study](https://onlinelibrary.wiley.com/doi/10.1155/2017/6750346), search extract). Nothing found that compares pocket and hand |

`CLLocation` also has `speed` with `speedAccuracy`, which the browser hides or mixes. The engine computes the speed from positions. Port it as it is, record both, compare later [inferred].

### Battery

Apple gives no numbers, only rules: "Requesting higher accuracy than you need causes Core Location to power up additional hardware" ([Energy Guide](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/LocationBestPractices.html)), and `kCLLocationAccuracyBestForNavigation` "only while the device is plugged in" ([docs](https://developer.apple.com/documentation/corelocation/kcllocationaccuracybestfornavigation)).

| Measured by others | Phone | Result | In % per hour, our computation |
|---|---|---|---|
| Position with high accuracy, indoors, black screen, app in front ([study, 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13211051/)) | iPhone 14 Pro | "about 30 min per percent", but also "∼30 h" in all: the two do not agree | 2 to 3.3 |
| The same | iPhone 13 Pro | "20 min" per percent, "20 h" in all | 3 to 5 |
| The same without any sensor | 14 Pro, 13 Pro | 55 h, 51 h | 1.8, 2.0 |
| The same with an accuracy of 100 m | 13 Pro | "up to 20 h of additional runtime" | - |
| 12 h in the background, 10 m against 100 m ([test, 2015](https://evgenii.com/blog/power-consumption-of-location-services-in-ios/)) | iPhone 6 Plus | 22% against 4% | 1.8 against 0.3 |

So two hours of guidance may cost **4 to 10% of the battery** for the position alone, on phones of 2021 and 2022, with what the phone needs anyway [inferred, from a test that stood still indoors]. Radio, requests and Live Activity come on top.

**Where we can save.** On a ride of an hour nothing needs 5 m of accuracy. `desiredAccuracy` can go to 100 m until about 10 minutes before the stop to get off, and must not go lower, because of iOS 16.4. But the engine ignores positions worse than 100 m, and between two stations cells can be worse. First measure the simple version on a phone, then decide.

**The Live Activity costs more than the guidance.** Processor time of a minute on the locked simulator [measured]:

| | One update a second | One update in 30 s |
|---|---|---|
| Our app, with log and network, the first also with a position a second | 0.2 s | 0.1 s |
| Our extension, which draws the card | 6.4 s | 0.2 s |
| Render server (`backboardd`) | 16.1 s | 0.3 s |
| Other processes of the system | 1.9 s | 0.7 s |

The absolute values are of a Mac. The proportion is the message: each update wakes the extension and draws the lock screen again.

## 2. Live Activity without a server

| Question | Answer |
|---|---|
| Start | Only from the foreground. From the background it fails with `visibility` [measured]. A `LiveActivityIntent`, that is a button, may start one from the background ([docs](https://developer.apple.com/documentation/appintents/liveactivityintent)) |
| Change from the background | Works with the location mode: 36 minutes at one a second, 1 to 31 ms each [measured] |
| How often | No number exists for changes by the app. "We purposely discourage and throttle update frequencies similar to a now playing experience", and other background types "can allow for more frequent updates, but this behavior is not explicitly supported" ([Apple, forum, 2024](https://developer.apple.com/forums/thread/748569)). The budget and `NSSupportsLiveActivitiesFrequentUpdates` are about push |
| Size | 4 KB together. 3,095 bytes arrived, 5,095 were **dropped without an error to the app**, only a line in the system log: "Payload maximum size exceeded" [measured] |
| 8 hours | The system plans the end exactly 8 h after the start [measured in its log]. Then it stays on the lock screen for up to 4 h more ([docs](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)) |
| `staleDate` | Works also when the app is dead. Not earlier than **2 minutes after the last change**: with 30 s and 60 s the card became stale after 120 s [measured] |
| First time | Under the card the lock screen asks "Vuoi consentire le attività in tempo reale da ...?" It makes the card much taller. Changes go on meanwhile, and after half an hour without an answer the question was gone [measured] |
| Screen that dims | A countdown shows "9:--", the seconds go [measured]. "The system doesn't perform animations on Always-On displays" ([HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities)). Say minutes, never seconds |
| Island | On the locked screen two elements, first the mark of the location, then we, in the form `minimal` [measured, in the accessibility tree and in one screenshot]. So with the session, with `CLLocationManager` and with neither. Over another app one pill with the two parts of `compact`, about 62 points wide [measured on a video, with the guidance running]. Both have to say something: the minutes or the stops that are left |
| Landscape | New in iOS 27: compact and minimal show also there, and `isDynamicIslandLimitedInWidth` tells when there is little room ([WWDC26 223](https://developer.apple.com/videos/play/wwdc2026/223/)) |
| Buttons | Run in the process of the app, which is started when needed. `authenticationPolicy` is `alwaysAllowed` by default: "to run at any time, including when the device is locked" ([docs](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy)). Some developers were asked to unlock all the same ([report](https://developer.apple.com/forums/thread/801072), search extract). The simulator has no passcode |
| **Button with the app swiped away** | Tap on the locked screen: app started, session refused for 0.1 s and then active, positions and network again, and it stayed alive for the next 2 minutes, standing still [measured] |
| Apple Watch | The card appears by itself in the Smart Stack. "Update synchronization is budgeted", and with a bad connection "Start, End, and alerting updates are prioritized" ([WWDC24 10068](https://developer.apple.com/videos/play/wwdc2024/10068/)) |
| CarPlay | By itself, without an entitlement for CarPlay, without buttons. An alert becomes a notification at the bottom when the dashboard is hidden ([WWDC25 216](https://developer.apple.com/videos/play/wwdc2025/216/)). `supplementalActivityFamilies([.small])` gives Watch and CarPlay a layout of their own |
| `relevanceScore` | Only orders several Live Activities of one app. We have one |
| End | At once when the journey ends; "in most cases, 15 to 30 minutes is adequate" for how long it stays (HIG) |

A known fault to keep away from: on iOS 27.0.1 ActivityKit can block for ever when push tokens are watched at launch ([report](https://github.com/braze-inc/braze-swift-sdk/issues/205)). We ask for no token.

## 3. Alerts

### What can be heard and felt with the phone in the pocket

| Channel | Breaks through Focus and summary | Ignores the silent switch | Needs | In the background |
|---|---|---|---|---|
| Notification, `active` | No | No | Permission | Works [measured] |
| **Notification, `timeSensitive`** | **Yes** ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)) | No | Permission, entitlement: **paid account** | Works. Without the entitlement it is treated as a normal one, without an error [measured] |
| Critical alert | Yes | Yes | Apple's consent: "extremely rare", "health and safety" (HIG) | Not for us |
| Alert of the Live Activity | The system gave it the urgency "Time-Sensitive" **without any entitlement** [measured, in its log] | Not known | Live Activity allowed | Works [measured] |
| AlarmKit | "Overrides both a device's focus and silent mode" ([docs](https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit)) | Yes | Own permission, no entitlement | Not proven: the simulator refused the permission without asking |
| Core Haptics | - | - | - | No: the engine stops when "the user has put your app in the background" ([docs](https://developer.apple.com/documentation/corehaptics/preparing-your-app-to-play-haptics)) |
| `AudioServices`, vibration | - | - | - | Not documented. Some apps use it ([report](https://github.com/it-is-i-lobster-tail/wind-run/pull/43), search extract). A simulator has no motor |
| Speech, own sounds | - | Yes, category `.playback` [SDK] | `audio` background mode | See below |

- **In silent mode the vibration is all that is left**, and whether a notification vibrates then is a setting of the person ([Apple Support](https://support.apple.com/en-gb/127222)). We cannot choose the pattern: the "long" vibration of the web for "Scendi alla prossima" does not exist for a notification.
- Time sensitive is for an event that is "happening now or will happen within an hour" (HIG). To get off fits, a turn does not.
- HIG: "don't use push notifications alongside Live Activities for the same updates". We read it as: one alert for one event. The card changes silently, the notification sounds.

**Why the notification and not the alert of the card.** It stays in the list, it can be read by Siri, it vibrates in a way that people know, and it works when Live Activities are off. For the alert of the card speak the Watch, CarPlay and the urgency without a paid account. Both are one line of code: try both in the street.

### AirPods

When the phone is locked and a notification is time sensitive, "Siri plays a tone, then announces the notification automatically" ([Apple Support](https://support.apple.com/en-gb/102536)). This gives us speech without an audio session, when the person has turned it on. So the title alone must be a full instruction: "Scendi alla prossima: Rovereto".

### Speech of our own

- `AVSpeechSynthesizer` in the background needs the `audio` mode: playing is refused "usually because of a lack of audio key in its Info.plist" [SDK, `AudioSessionTypes.h`]. Mapbox asks for `audio` and `location` ([docs](https://docs.mapbox.com/ios/navigation/api/2.23.1/)).
- With that mode in use, updates of the Live Activity were refused: "Process is only playing background media so is forbidden to update activity" ([report in the thread](https://developer.apple.com/forums/thread/748569), one reader says that it works since iOS 18.3).
- The simulator spoke from the background without the mode. That proves nothing: its audio session is another implementation (`AVAudioSessionImpl_Simulator`) [measured].
- When we want it: category `.playback`, mode `.voicePrompt`, options `.duckOthers` and `.interruptSpokenAudioAndMixWithOthers`, active only during the sentence, then `setActive(false, .notifyOthersOnDeactivation)` ([Apple's guide for navigation apps](https://developer.apple.com/library/archive/documentation/Audio/Conceptual/AudioSessionProgrammingGuide/AudioGuidelinesByAppType/AudioGuidelinesByAppType.html)). For turns on foot it would be the best channel, so it is the first thing to look at after the first version.

### The safety net

A notification for "in 3 minutes", set again every 30 s with the same identifier, comes only when nobody pushes it back. With 30 s, set again every 10 s, it arrived on time after the app had been swiped away [measured]. Text: "La guida si è fermata. Apri TransitMesh per continuare". Without it, who swipes the app away on a train is told nothing.

A notification tied to a place (`UNLocationNotificationTrigger`) works with "when in use", because "the system actually monitors the regions" ([docs](https://developer.apple.com/documentation/usernotifications/unlocationnotificationtrigger)), so it could say "Scendi" with the app dead. In the simulator it was accepted and never came, passing by at 35 m/s and standing in the region for 75 s [measured]. To try on a phone before anybody relies on it.

## 4. Network

- While the position runs, the normal `URLSession` works: 37 of 37 requests in 36 minutes, the last one after 36 [measured]. No background session, no background task.
- It works because the app is not suspended. "Using location updates in order to perform arbitrary functions like trying to keep a web socket active is not a valid use case" ([Apple, forum](https://developer.apple.com/forums/thread/763696)). Asking how our own ride stands, every 20 to 60 s, is part of the guidance; a permanent connection would not be.
- After a gap, the running request can fail with a lost connection. The client repeats it once already.

## 5. Screen

`isIdleTimerDisabled = true` only while the page of the guidance is in front, as Apple allows for "mapping apps" ([docs](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled)). On the web it was needed, here it is a comfort: on foot with the map yes, on a train no. The system sets it back when the app leaves the front [inferred].

## 6. Permissions, review, privacy

**Order at "Avvia"**, each with a sentence before it: position; exact position, when only the approximate one is allowed; notifications. Without the position nothing keeps the app alive in the pocket: the guidance then works only while it is open, with the buttons as on the web, and can set notifications by the clock before the screen goes off.

| Key | Text |
|---|---|
| `NSLocationWhenInUseUsageDescription` | "Per mostrarti cosa parte vicino a te, per iniziare un viaggio da dove sei e, quando avvii la guida, per accompagnarti anche con lo schermo spento." |
| `NSLocationTemporaryUsageDescriptionDictionary`, new key `Guidance` | "Per dirti dove girare e quando scendere serve la posizione esatta, fino alla fine del viaggio." |
| `UIBackgroundModes` | `location` |
| `NSSupportsLiveActivities` | yes |

- A temporary exact position does not end in the pocket: it "will remain as long as the background location indicator remains enabled" [SDK]. With the approximate one alone there can be no guidance by position: the system gives it rarely and up to 20 minutes old [SDK].
- **Guideline 2.5.4**: apps "may only use background services for their intended purposes: VoIP, audio playback, location, task completion, local notifications, etc." The usual refusal is for apps that declare the mode and have no feature that needs it (search extracts of several threads), once "despite clear UI, in-app onboarding, video, and detailed notes" ([report](https://developer.apple.com/forums/thread/826849), search extract). So: declare the mode only in the version that has the guidance, explain it in the notes, add a video. The reviewer is not in Italy: "Avvia" must be possible far from the start.
- **5.1.1**: a privacy policy in the App Store and in the app, also when nothing is collected. "Ensure your purpose strings clearly and completely describe your use of the data." **5.1.5**: consent before location is used or sent. **2.4.2**: "Apps should not rapidly drain battery" ([guidelines](https://developer.apple.com/app-store/review/guidelines/), read in part).
- **Label.** "Collect" means sending data off the device so that it can be read "for a period longer than what is necessary to service the transmitted request in real time" ([Apple](https://developer.apple.com/app-store/app-privacy-details/)). The guidance changes nothing here: the refresh of the rides carries no position, only a new search does, and a recorded track stays on the phone until the traveller shares it. "Data Not Collected" stands if the server and what is in front of it keep no positions. The owner has to confirm that.

## 7. What needs what

| | Simulator | Free account and an iPhone | Paid account |
|---|---|---|---|
| Position in the background, session, restart | Logic yes, quality no | Yes | - |
| Live Activity from the app | Yes | Yes [inferred: no entitlement exists for it] | - |
| Notifications, `active` | Yes | Yes | - |
| **Time sensitive notifications** | Yes, with the entitlement | **No** | **Yes** |
| Critical alerts, CarPlay app | - | No | Only with Apple's consent |
| Push | - | No | Yes |
| App groups | Yes | Yes | - |
| Vibration, silent switch, Focus, AirPods, Watch | No | Yes | - |
| Battery (Power Profiler, on the phone without a Mac: [WWDC25 226](https://developer.apple.com/videos/play/wwdc2025/226/)) | No | Yes | - |
| TestFlight | - | No | Yes |

Who may use a capability is written in the list that Xcode itself brings (`DVTPortalCachedPortalCapabilities.json`, `validTeamTypes`): time sensitive, push and critical alerts leave out `XCODE_FREE_PROGRAM`, app groups do not. AlarmKit, Live Activities and location in the background are not in it. A free signature lasts 7 days.

**So the first journeys in the street need only an iPhone and a free account.** Until there is a paid one, the alert of the Live Activity is the only candidate that may break through a Focus.

## 8. What was measured here

One app, its switches in a file, a log line for each event, route Trento to Rovereto from `simctl location start`. Lock, swipe and taps through the device tool. "Kill" is SIGKILL to the process of our app.

| Test | Result |
|---|---|
| Newer API, session, locked, moving | 36 min in the background, 2,171 positions, no gap over 3 s (a longer one is written in the log), 0 suspensions, 37 of 37 requests |
| The same, no new position | Last position 09:34:21.1, `locationd` gives up its hold 09:34:31.1, suspended 09:34:31.2. Woken at 09:36:24.5 by movement |
| `CLLocationManager`, no new position | Runs on, 99 s watched |
| Both and a session, signal lost (`simctl location clear`) | 31 min 49 s without a position: 0 suspensions, 65 of 65 requests, card up to date, notification after 31 min. The signal back at 10:49:37: first position in the same second, 0 s old |
| Kill in the background, 2 each | Newer API with session 2.9 and 3.0 s. Both with session 2.5 and 3.1 s. Both without session 2.7 and 3.3 s. `CLLocationManager` with session: once 2.5 s, once never. Alone: never |
| Crash; `exit(0)`; kill of a process that the system had started | 6.4 s; 2.7 s; 3 s. `CLLocationManager` alone after `exit(0)`: 2.6 s; with session: never |
| Swiped away | Never started again (2 tries). The safety notification came on time, 30 s after it was last pushed back. Card stale after 2 min |
| Button on the lock screen after that | App up in the background, position after 0.2 s, alive with a still phone |
| Notification from the background | Accepted in 3 to 12 ms, shown on the lock screen, sound asked for; "TEMPESTIVA" above it with the entitlement |
| Live Activity: 3,095 and 5,095 bytes; start from the background | Accepted; dropped in silence; `visibility` |
| Core Haptics in the simulator | `supportsHaptics` false |

What these numbers do not say: a simulator runs the real `locationd`, `runningboardd` and `liveactivitiesd` of iOS 27.0, so the rules of suspension and restart should hold. It has no GPS, no motion sensors (`stationary` never became true), no memory pressure, no thermal limits, no passcode, no motor, and other code for audio. iOS 26 was not tried: its runtime is not installed.

## 9. What follows for us

**New parts.** One service that owns the guidance (`GuidanceSession`, made in `App.init`), a second way of using `LocationService` (the positions of `liveUpdates` are thrown away, else each one comes twice), one extension for the card, the engine in `Domain`. No app group: ActivityKit carries the state, and the buttons run in the app.

**The engine is ported as it is; what changes is around it:**

| Web | iPhone |
|---|---|
| `hidden` when the page goes away, `visible` when it comes back | Going to the background is **not** `hidden`: the position goes on. The pair is sent only for a real gap: the clock of the second jumped by more than `HIDDEN_S` (20 s), or the app was started again |
| After a pause: find the traveller, and ask | Rare. A restart takes 3 to 7 s, less than `HIDDEN_S`, so with the saved **state** the engine goes on without a question. The web saves only the journey |
| No signal: the clock goes on, "dovrebbe essere" | The same, and it works in the pocket, because `CLLocationManager` keeps the app running |
| Screen kept on, or the guidance stops | Only for the map |
| Refresh stops with the page hidden | Goes on, every 20 to 60 s as in `getNeeds` |
| Half an hour after the end nothing is asked any more | **Then the position must stop too**, else an app that nobody looks at drains the battery |
| Journey kept for 12 hours | The card ends after 8. For a night train a button "Continua" on it can start a new one, later |

**Messages.** The three signals of `messages.ts` become two:

| Signal of the web | Which | On the iPhone |
|---|---|---|
| Sound, urgent | `leave_now`, `arriving`, `canceled`, `change_lost`, `next_off`, `last_stop`, `passed`, `off_route` | Time sensitive notification with sound, and the card. The identifier is the key of the alert, with the stop in it, so a repetition replaces the old one |
| Short vibration | `missed`, `gone`, `delay`, `late_risk`, `rerouted`, `change_risk`, `stay_on`, `boarded`, `at_stop`, `off_here`, `arrived` | The card only. In front also a haptic. In the street find out whether `missed` and `gone` need more |
| Soft tone | `turn` | The card only. A notification for each corner would be silenced on the first day |

A notification that is not true any more (the traveller got off) is removed from the lock screen.

**The card** says one instruction, the line, the minutes as a time that counts by itself (`Text(timerInterval:)`), the stops left. It changes when one of these changes, about once a minute. `staleDate` 3 minutes ahead; when it is reached the card says "Guida ferma: apri TransitMesh". One button that fits the phase: "Sono a bordo" or "Sono sceso".

**Order of the work.** Engine with its fixtures, then the session in the foreground, then the background with card and notifications, then the street. The first and the second need nothing from this page.

## 10. What nobody can know without a phone

| Question | How to find out | Good enough |
|---|---|---|
| Battery in one hour of walking, one of train, one of metro | Power Profiler on the phone, and the percentage before and after, screen off | Under 5% per hour |
| Does it run for 3 hours in a pocket, with music and camera in use | Our log, counted gaps | No gap over 20 s that the engine does not notice |
| Still phone for 30 minutes at a stop | The same | "Sta arrivando" comes |
| Position in regional trains, high-speed trains, metro of Rome and Milan, vaporetto | Record tracks, also with `speed` and `speedAccuracy` | They become fixtures |
| Wrong positions with a small radius in the metro | The same tracks | The engine does not say "Scendi" too early |
| Which alert is felt in the pocket: silent mode, Focus, summary, Always-On | Notification and alert of the card, ten each | 10 of 10 felt |
| Siri in AirPods, with Italian texts | By ear | Understood without the phone |
| Button on the lock screen with a passcode | One tap | No unlocking |
| Swipe in the app switcher, restart of the phone, "Consenti una volta", Low Power Mode | One try each | The safety notification comes |
| Does the notification tied to a place come with the app dead, and how late | Last stop but one of a bus | Decides whether we use it |
| Live Activity after an hour of one update a minute | Look at it | Never older than its `staleDate` |

## Not verified

- **Pages that did not open.** Apple's forum refuses many readers: threads 802721, 801072, 825427, 826849, 840628 and those on 2.5.4 are known from search extracts or from the list of threads. Threads 726945, 748569, 763696, 781287, 784409, 810433 and 863104 were read.
- **The post of 2024-09 on "stationary"** is by a user called siraj123. The header of the session was written by a Siraj Abidi of Apple: probably the same person, not marked as such.
- **AlarmKit.** Nothing could be proven: the simulator answered `denied` in four tries, without showing a prompt. Alarms that came late or not at all on locked phones are reported ([thread](https://developer.apple.com/forums/thread/825427), search extract).
- **Why a Live Activity alone did not count** in the first start.
- **iOS 26.** All tests ran on 27.0.
- **Free account.** That a Live Activity and the location mode work with it is deduced from the list in Xcode.
- **Guidelines.** Read without the last part of the page.
