# Live guidance: how the best apps accompany travellers, and what ours should do

Research date: 2026-12-24. Purpose: give whoever builds live guidance (the "Avvia" button, "Start") the facts, the strength of each one, and a proposal that fits the engine we already have. This document continues [similar-apps-and-ux.md](similar-apps-and-ux.md): "R n" is a rule of that document (R 1 to R 25), "G n" a rule of this one.

## 0. How to read this document

| Mark | Meaning |
|---|---|
| **[P]** | Peer-reviewed study. "Abstract" or "full text" says how much was read |
| **[R]** | Report, thesis or survey that is not peer reviewed, with its sample if it is published |
| **[C]** | Statement or documentation from the company that makes the product |
| **[S]** | App store reviews, counted by us (section 2) |
| **[E]** | Expert review, guideline or press article |
| **[X]** | Search engine extract only: the page itself was not opened. Treat as a lead |
| **[T]** | Read in the code of live guidance in our web app, at commit `fa4defc` |
| **[I]** | Inference by the author of this document |

No app was opened on a phone. Descriptions of screens come from help pages, press and reviews. "Not found" means that the pages we read do not mention a feature, not that the app lacks it.

### The short version

1. **The alert to get off is what people love.** 57 reviews praise being told when to get off or to transfer, with 4.9 stars on average. It is also the most costly feature when it fails: 20 reviews describe an alert that did not come or came at the wrong moment.
2. **A wrong guess must be easy to correct.** In 16 reviews, 14 of them about Transit, people are on the bus and the app does not know it, or the opposite, and there is no way to tell it. Our correction buttons solve this, except in one case (section 5).
3. **A late vehicle is not a missed one.** Six angry reviews (1.5 stars) are about an app that says "you missed it" while the bus is turning the corner.
4. **Live guidance must end by itself.** 12 reviews describe guidance that starts on its own or cannot be stopped, two of them a Citymapper Live Activity that stays on the iPhone after the trip.
5. **Few messages, and each one only once.** London played an announcement at every stop for four weeks: 817 complaints and no measurable effect.
6. **Say "should be" when it is a guess.** The Transit team removed "get off now" from its underground alerts for this reason. Our engine already words guesses this way.
7. The proposal: one page in the panel with one instruction, one Live Activity from "Avvia" to arrival, four sounds in a normal journey with one bus, everything else silent.

---

## 1. What the apps do

### 1.1 App by app

| App | Start | On the way | Lock screen | End and correction |
|---|---|---|---|---|
| **Transit, GO** | From a planned trip or from a line; only for trips that leave in the next 60 minutes. Not for "multimodal trips". Travellers who are already on board pick the line | "Go in … minutes", "Hurry up!", "5…4…3…2..more stops", "Your stop is next!", "This is your stop!" | The whole trip. "Your phone will wake only to alert you when it's time to take action". The Dynamic Island expands "if you need to get off soon or hurry" | Ends automatically at the destination. The X only minimises it. A tap selects an alternative departure. All [C, [help](https://help.transitapp.com/article/549-how-to-use-go)] |
| **Citymapper, GO** | Button on a trip | One promise: "We'll not send you unnecessary alerts. But the one we will send you is an alert when to get off" [C, [page on GO](https://content.citymapper.com/news/517/go-your-personal-trip-assistant)] | Different content in each phase. On foot: the next turn and real-time departures, "so you know if you can get a coffee on the way". Waiting: the next departure, the carriage, delays. On board: the stops to go and an alert before the last one [C, [2022 page](https://content.citymapper.com/news/2553/citymapper-introduces-ios-lock-screen-navigation)] | "Missed a bus for a snack break? Citymapper instantly adjusts your steps" [C, [2025](https://content.citymapper.com/news/2826/2025-thats-a-wrap)]. End and correction not described |
| **Moovit** | "Start" on a trip | Alert when the stop approaches "and again when it's time to get off" [C, [2015](https://www.masstransitmag.com/technology/press-release/12145871/moovit-moovit-adds-live-directions-and-get-off-notifications)] | The alerts arrive while the phone is locked, as long as the app is not closed [C, same page]. No Live Activity found | Its notification channel "live navigation" also carries adverts [S, 2 reviews] |
| **MVGO (Munich), "Live-Modus", July 2026** | "Start" on a journey | Countdown to the moment to leave, departure times updated every 20 s, a dot on the list of stops. Without GPS the dot turns grey and stays at the last known position. A tap offers alternative routes, **and the original journey stays** [C, [press](https://www.swm.de/unternehmen/presse/pressemitteilungen/2026/07-2026/mvg-mvgo-live-modus)] | Since December 2026, cancellations and alternative routes, also in the Dynamic Island [C, store notes] | A bar at the bottom of the app leads back to the trip [C, press] |
| **NS (Netherlands), December 2026** | Saved trip, by train only. The Live Activity appears 15 minutes before departure | No guidance on foot | Current phase above a timeline (walk, wait, train), countdown to the next point, platform, transfer time, side of the doors; a canceled train offers a new plan. It also appears on the Watch automatically [E, [iCulture](https://www.iculture.nl/nieuws/ns-app-live-activiteiten/), [Treinreiziger](https://www.treinreiziger.nl/ns-biedt-nu-live-reisinfo-op-vergrendelscherm-iphone/)] | Not found |
| **SBB Mobile** | Trip saved or ticket bought | Notified "when it's time to board, alight or change" [C, [SBB](https://www.sbb.ch/en/travel-information/apps/sbb-mobile/functions/single-journey.html)]; five minutes before a transfer, with the platform [S] | There is one, but a traveller writes that it stays on "7 Halte" instead of counting down [X, SBB community] | Not found |
| **Google Maps** | "Start" on a route, on Android since 2017 | "A notification that tell you when to transfer or get off" [C, [Google](https://blog.google/products-and-platforms/products/maps/never-miss-your-stop-again-step-step-directions-transit-navigation/)] | Live Activities seen by some users in 2024 [E, [9to5Google](https://9to5google.com/2024/07/17/google-maps-live-activities-iphone/)] | The current help pages do not mention any live guidance on public transport |
| **Apple Maps** | "Tap Go or Steps" [C, [guide](https://support.apple.com/guide/iphone/ipha44f57caa/ios)] | Nothing more is documented | Not documented for public transport | On the Watch the turn alerts are for "driving, cycling, or walking directions" [C, [guide](https://support.apple.com/guide/watch/apdea7480950/watchos)]: public transport is not listed |
| **DB Navigator** | Saved trip | Notifications of changes, a preview of the trip, a widget [C, [bahn.de](https://www.bahn.de/service/mobile/db-navigator)] | No Live Activity found; a reviewer asks for it in December 2026 [S] | Not found |
| **ÖPNV Navigator (Germany)** | From one hour before | The current leg, based on the phone's position | Live Activity [E, [iphone-ticker](https://www.iphone-ticker.de/oepnv-navigator-aufgewertet-live-aktivitaeten-wagenreihung-und-mehr-230238/)] | Not found |
| **Entur, Trainline, UK Bus Checker, TfL Go, Öffi, Trenìt!, Trenitalia** | No live guidance found in the store pages [C] | Travellers who use Öffi, and travellers in Vienna, ask for it [S] | | |

A reviewer in the specialist press calls the Live Activity of Transit "the best use of the Dynamic Island that I've seen": the stops tick down at the top of the screen while the traveller reads the news, and the island expands two stops before the destination and again at the stop [E, [MacStories 2024](https://www.macstories.net/reviews/transit-is-still-the-best-designed-transit-app-on-the-iphone-in-2024/)].

### 1.2 Moment by moment

- **Starting.** Always with a tap by the traveller, or for a trip that was saved. The start window ranges from 15 minutes before departure (NS) to 60 (Transit).
- **On foot.** The next turn, and next to it the more important fact: whether the vehicle can still be caught (Citymapper, MVGO).
- **Waiting.** Minutes to the vehicle. Only Transit tells the traveller to hurry.
- **On board.** Stops, not minutes. No app shows the turns that the bus makes.
- **Before getting off.** Two schools: one alert (Citymapper), or two, some stops before and at the stop (Transit, Moovit).
- **At a transfer.** Time, platform, alternative connections. MVGO keeps the original journey while it shows the alternatives.
- **Underground.** Transit counts the stations with the motion sensors: right about 90% of the time within one station [C, [blog](https://blog.transitapp.com/go-underground/)]. Its team explains how it changed the wording: a yellow banner, "it's important to say don't necessarily get off when we tell you to", and the alert that said "get off now" now says to pay attention, "your stop is coming up" [C, automatic transcript of a [2026 talk](https://pycon.de/archive/2026/talks/using-sensor-fusion-and-ml-to-navigate-underground-when-gps-fails/)].
- **Without a network.** Transit's GO continues with the timetable, and uses GPS for the alert to get off [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)].
- **Turning it off.** Transit has a bell inside the trip: reminder to leave, voice, voice only with headphones [C]. No app documents a way to say "I am not on board".
- **Battery and privacy.** Transit: about 5% for 20 minutes "glued to your phone", and the position is never shared with other riders [C].

---

## 2. What travellers say

### How the reviews were read

Source: the public review feed of the App Store and the public list of Google Play, most recent first, on 2026-12-24. **40,924 reviews, 38,970 from Google Play and 1,954 from the App Store**, of 21 apps, in Italian, English and German, with some in Dutch, Norwegian and French. No names were kept.

- Apple's feed returned empty responses most of the time. **So nearly all the numbers below are for Android.** Live guidance follows the same idea on both platforms; the lock screen does not.
- Keyword patterns selected about 1,000 reviews that could be about live guidance (get off, GO, live, lock screen, vibration, voice, battery, position, on foot, on board, underground). We read a window of 250 to 430 characters around the keyword, and some reviews in full. This produced 229 annotations; a script checked that each one belongs to one review that is really in the data.
- Reviews that the patterns miss are not counted. The numbers are lower limits, and one person did the reading.
- Citymapper: 5,176 reviews, mean 4.1 stars. Moovit: 4,926, mean 2.5. Transit: 2,227, mean 3.3, of which 1,592 in English between 31 August and 23 December 2026.

### Counts

| What they say | Reviews | Mean stars | Where |
|---|---|---|---|
| **It tells me when to get off, or to transfer** (praise) | **57** | 4.9 | Citymapper 45, SBB 5, Transit 4, Moovit 3. By store language: German 26, English 22, Italian 9 |
| The alert did not come, or comes only sometimes | 13 | 2.4 | Citymapper 6, Transit 3, SBB 2, Moovit 1, VBB 1 |
| The alert came at the wrong moment | 7 | 2.7 | Citymapper 5: right after boarding, three stops early, by the timetable in a traffic jam, at home |
| They ask for such an alert | 5 | 3.2 | Öffi, SBB, Transit, WienMobil |
| **The app is wrong about "on board", or I cannot correct it** | **16** | 2.7 | Transit 14, Citymapper 1, Moovit 1 |
| "You missed it", when the vehicle was only late | 6 | 1.5 | Transit 5, Google Maps 1 |
| Live guidance disappears when I leave the app, or in the middle of the trip | 11 | 2.5 | Transit 8, Moovit 2, VBB 1. Some of these are Android closing apps |
| **It starts on its own, does not end, or cannot be stopped** | **12** | 1.9 | Citymapper 5, Moovit 5, Transit 1, Google Maps 1 |
| Too many notifications, or one that comes back when it is swiped away | 7 | 2.6 | Transit 5, Citymapper 2 |
| Vibrations on foot that cannot be turned off | 5 | 2.6 | Google Maps 3, Citymapper 2 |
| The arrow or the map points the wrong way on foot | 17 | 2.5 | Citymapper 10, Google Maps 6, Transit 1 |
| Adverts covering the trip, or in the live guidance notification channel | 6 | 1.5 | Moovit 6 |
| Voice: praise 7, problems 6 | 13 | 4.9 and 2.8 | Praise for use with headphones; problems: too quiet, too fast, works "50/50" |
| Battery: complaints 28, praise 3 | 31 | 2.2 (complaints) | Citymapper 13 complaints and all 3 praises, Transit 8, Moovit 7. SBB has 26 more, about its automatic ticket |
| The app asks for permanent access to the location, or does not work without the location | 11 | 1.5 | Moovit 5, Citymapper 3, Transit 2, Öffi 1 |
| They ask for the trip on the lock screen, or praise it | 8 | 4.0 | Citymapper 4, Transit 2, DB 1, NS 1 |

### In their own words

- "I'm not apprehensive anymore to take bus without knowing where to get out as it will vibrate before the stop" (Citymapper, English, 5 stars).
- "ti dicono di scendere anche quando sei distratto" (they tell you to get off even when your mind is elsewhere; Citymapper, Italian, 5 stars).
- "I have autism and love that this app tells exactly what bus I need to catch […] how many stops until I need to get off" (Citymapper, 5 stars). A second reviewer, autistic with ADHD, praises the voice of Transit.
- "quando salgo sull'autobus la notifica «scendi la prossima fermata» si presenta appena sono salito" (when I board the bus, the notification to get off at the next stop appears as soon as I am on; Citymapper, Italian).
- "could y'all add a feature that lets me tell the app I'm not on a bus when it thinks I am?" (Transit, 4 stars).
- "who are you to tell me i should wait an hour for the next bus when the bus is literally turning a corner and was just a few minutes late" (Transit, App Store USA, 1 star).
- "ho chiuso una corsa ma mi notifica sempre di scendere" (I ended a trip but it still tells me to get off; Moovit, Italian, 1 star).
- "the persistent notification on iPhone doesn't disappear when completing journeys and is hard to remove" (Citymapper, App Store UK, 1 star).
- "la navigazione a piedi è resa insopportabile per continue vibrazioni del telefono che non si possono disattivare" (walking navigation is made unbearable by constant vibrations of the phone that cannot be turned off; Google Maps, Italian, 2 stars).
- "Die Navigation ist nur optisch, nicht aber akustisch möglich. Was sie für Blinde und Seheingeschränkte nutzlos macht" (navigation is visual only, not audible, which makes it useless for blind and low vision people; VBB, German, 1 star, spelling corrected).

Italian reviews say little about live guidance: Italians write about adverts and wrong times. Of 1,642 reviews of Moovit from Italy only a handful are about it, nearly all negative.

---

## 3. Published research

### 3.1 The alert to get off

| Study | Sample | Finding |
|---|---|---|
| [Flores and Manduchi 2018](https://escholarship.org/uc/item/0x5980c8) [P, full text of the manuscript] | 4 blind people on real buses | All of them liked the warning when the bus reaches **the stop before** the destination: "this alone is worth the price of the app". It gives time to "tie up loose ends". One wanted to choose how early it comes (5 stops), one to ask how many stops are left. Announcements can be repeated, which is useful in noisy places. A second warning, at the boarding stop, says that the desired bus **arrives**. It came about 5 seconds before the bus, which was too late for all four. They proposed from 10 seconds to 5 minutes before; one of them suggested the moment when the bus leaves the previous stop |
| [Bolechala 2010](https://digitalcommons.usf.edu/etd/1576/) [R, thesis, abstract] | 3 adults with disabilities | They pulled the cord at the right stops, and got off only when the phone told them ("Get ready", "Pull the cord now!") |
| [Azenkot 2011](https://doi.org/10.1145/1978942.1979424) [P, full text] | 13 blind and deaf-blind people, 237 drivers | "I have to breathe down the driver's neck to make sure I don't miss my stop". 211 of the 237 drivers want an app that says when the stop is near |
| [Mirzaei and others](https://par.nsf.gov/servlets/purl/10063454) [P, full text] | 7 blind or low vision people | They want to be told that they are at the right stop, when the vehicle arrives and when the next stop is coming, with few commands and everything adjustable |
| [Guide Dogs 2014](https://www.politicshome.com/members/article/too-many-people-heading-for-a-destination-unknown) [R, through a press page] | 818 people with sight loss, UK | 65% missed their stop at least once in six months |

**No study was found that compares how many stops in advance an alert to get off should come.** The only evidence is the four people above, Transit (two stops, then one) and one Citymapper reviewer (three stations, then shortly before).

### 3.2 On foot

- Landmarks are "by far the most predominant navigation cue"; distances and street names are used little ([May 2003](https://doi.org/10.1007/s00779-003-0248-5) [P, abstract]).
- 40 people aged 50 to 69 walked two routes of 800 m, with a paper map and with the voice of Apple Maps. They took the same time, but were more relaxed with the voice. They could not judge "300 m", wanted banks and traffic lights mentioned in the instructions, and wanted each instruction "just before or slightly ahead of the turning point" ([2025](https://doi.org/10.1038/s41598-025-30590-5) [P, full text]).
- When 52 people could ask for the next instruction themselves, the moment depended on age, sense of direction, length of the street and buildings ([Golab 2022](https://doi.org/10.1080/13875868.2021.1942474) [P, full text]). In a virtual town they asked after 45% of the way to the next corner, on average ([Giannopoulos 2017](https://doi.org/10.4230/LIPIcs.COSIT.2017.16) [P, full text]). The next turn must therefore be on the screen long before it is announced [I].
- 66 people: those with a GPS map walked farther and slower and stopped more often than those with paper, because they stared at the screen ([Ishikawa 2008](https://doi.org/10.1016/j.jenvp.2007.09.002) [P, through a [digest](https://www.bps.org.uk/research-digest/dont-ditch-your-paper-maps-just-yet)]). The phones were old models.
- Vibration in an app used in daily life: chosen in a third of the trips, with less distraction ([Pielot 2012](https://doi.org/10.1145/2207676.2208728) [P, abstract]).

### 3.3 Trust, interruption, wrong guesses

- False alarms hurt more than misses: people comply less **and** monitor less ([Dixon 2007](https://doi.org/10.1518/001872007X215656) [P, abstract], 32 students in a simulation).
- 15 people had 63.5 notifications a day ([Pielot 2014](https://doi.org/10.1145/2628363.2628364) [P, abstract]). Even a useful one can disturb, depending on what the person is doing ([Mehrotra 2016](https://doi.org/10.1145/2858036.2858566) [P, abstract], 20 people).
- **An announcement at every stop.** London added "Please hold on, the bus is about to move" to all its buses for four weeks: 1,040 contacts, 817 of them complaints; around half of the complaints were about its timing; no effect on injuries. The operator's own interpretation: people "zone out" ([TfL 2018](https://foi.tfl.gov.uk/FOI-1346-1819/180327%20Bus%20Safety%20Announcement%20Outcome.pdf) [R, full text]).
- "User as a sensor": an app for blind travellers in a station **asks** whether they are in the tunnel, because positioning fails there. Its authors: "one should never count on accurate localization everywhere". All seven participants kept the phone in their hand, although they did not have to ([RouteNav 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10691587/) [P, full text]).

### 3.4 What people ask themselves in each phase

From a field test with 36 passengers in Germany ([Hörold, Mayas, Krömker](https://openaccess.cms-conferences.org/publications/book/978-1-4951-2099-2/article/978-1-4951-2099-2_11) [R, full text]):

| Phase | Questions |
|---|---|
| On board | Where am I? When do I get off? Must I press the button? How do I get to the next vehicle? What do I do if something goes wrong now? |
| Transfer | Which way? How much time? Where exactly does it stop? |

On board, passengers mostly used the list of stops that shows their own position, to see where they were and when to press the button. At the transfer many read the signs and not the app, sometimes with detours and missed vehicles.

---

## 4. What Apple's guidelines ask for

All from the Human Interface Guidelines and the documentation, read on 2026-12-24.

- **Live Activities** ([HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities), October 2026): for tasks with a beginning and an end, at most eight hours. "Alert people only for essential updates that require their attention". An alert lights up the screen, plays the notification sound and expands the island. "Don't use push notifications alongside Live Activities for the same updates." No sensitive information on the lock screen. Prefer one button at most. End the activity as soon as the task ends, and keep the summary visible for a time in proportion to the activity. Offer an App Shortcut to start it.
- Heights range from 84 to 160 points. In the island each side of the camera has about 52 points, and sometimes only a circle of 28.
- **A button in a Live Activity does nothing on a locked phone** until the person is authenticated ([WidgetKit](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)).
- After its `staleDate` the system marks a Live Activity as out of date ([ActivityKit](https://developer.apple.com/documentation/activitykit/activitycontent/staledate)), so the lock screen need not show false information when the app has died.
- **Notifications** ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)): "Time Sensitive" is for something that happens now or within an hour. It breaks through a Focus, but does not override the silent switch. With compatible headphones and a locked phone, Siri reads it aloud automatically when Announce Notifications is on ([support](https://support.apple.com/en-us/102536)).
- **Haptics** ([HIG](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)): short, for events, always with the same meaning, "make haptics optional".
- **Not documented:** whether the alert of a Live Activity breaks through a Focus, and what it does with the silent switch on. This decides how the alert to get off must be delivered (section 7.5).

---

## 5. What our engine already does, and what it lacks

The engine already does the following, in line with the evidence above [T]:

- It gives one instruction at a time, with the next step in small text. It shows the next turn as soon as the last one is over, and announces it once, 25 seconds before.
- It gives at most two alerts to get off: one stop earlier only when the last hop is short, then "alla prossima" (at the next stop). They follow the position. Without a signal they follow the clock, with different wording: "La tua fermata, VENEZIA, dovrebbe essere la prossima: controlla il nome" (your stop should be the next one: check the name).
- It announces that a vehicle is arriving once the vehicle has been seen at the previous stop and is at most a minute away. All four participants in Flores and Manduchi asked for an arrival warning earlier than the one they tried, and one of them suggested the moment when the bus leaves the previous stop.
- Each message has a key and is given once.
- A ride that the engine gave up as missed can still come, and a traveller who boards it is put back on it. **But the screen does not say so.**
- When the engine does not know, it asks. The traveller is always right.

Gaps found while writing this proposal:

| # | Gap | Why it matters | What to do |
|---|---|---|---|
| 1 | On board the only button is "Sono sceso" (I got off). A traveller who is still at the stop has no button to say so. Tapping "Sono sceso" there shows "Sei sceso prima della tua fermata?" (did you get off before your stop?) and searches for another journey (tried in the engine) | This is the complaint of section 2 (16 reviews), and our own known limit: travellers who wait 80 to 150 m from the coordinates of a station | Show "Sono ancora alla fermata" (I am still at the stop) until the vehicle has left the second stop. In that phase the engine already accepts the tap and goes back to waiting (tried); only `view.ts` does not offer it |
| 2 | The view does not show the ride that was given up | Six reviews with 1.5 stars; "Perdi il …" (you will miss the …) can be wrong for someone who walks fast | Keep it in one line: "Se lo vedi ancora, sali: ti seguo lo stesso" (if you still see it, get on: I will follow you anyway) |
| 3 | There is no short form of an instruction | The bar of the panel holds about 20 letters, one side of the island about 5 | The view must also provide "Gira a destra", "40 m", "4 ferm." without the street name |
| 4 | Half an hour after the end of the journey, the web app only stops sending requests | On a phone, location updates and the Live Activity would continue: 12 reviews | End live guidance at that point |
| 5 | A ride of one stop leaves no time for an alert | Known limit | Say it earlier: during the wait, the screen shows the stop to get off at and the number of stops |
| 6 | A station is called "Fermata Trento" (Trento stop) | Nobody says this in Italian | Use "Stazione" for trains, when the app's strings are written |

---

## 6. Limits of this research

- **Nothing was seen on a phone.** An hour with Transit, Citymapper and MVGO on an iPhone, on a real bus, would answer more than any page: what the island shows in each phase, for how long, with which sound.
- **The reviews are from Android.** 38,970 of 40,924. Apple's feed returned almost nothing that day. Moovit, Transit and Google Maps are over-represented in English and in recent months; counts for different apps cannot be compared with each other.
- "Live guidance disappears" is partly a problem of Android, which closes apps in the background. iOS has other rules, and other ways to fail.
- Transit is a North American app: many of its complaints come from feeds without real-time data.
- No study tested an alert to get off with sighted people, how many stops in advance it should come, or a Live Activity during a journey. The samples of blind travellers are 3 to 13 people.
- Papers: only the abstract was read of May, Dixon, both Pielot papers and Mehrotra. Ishikawa was read through a digest, Guide Dogs through a press page. AppleVis, Reddit and the SBB community could not be opened.
- What Google Maps and Apple Maps currently show during a public transport journey on an iPhone was **not verified**.
- Our own live guidance has never been tried on a real journey. Every threshold is a starting value.

---

## 7. Proposal for our app

### 7.1 Rules

**G 1. The alert to get off comes first, before any other part.**
Evidence: 57 against 20 reviews; Flores 2018. Strength: **strong** that it matters, weak on the number of stops.
Screen: alert when the vehicle leaves the previous stop; one stop earlier when the last hop is short. When only the clock supports the alert, never word it as certain.

**G 2. In every phase one tap says where I am, in both directions.**
Evidence: 16 reviews; "user as a sensor". Strength: **strong**.
Screen: "Sono a bordo" (I am on board) and "Sono ancora alla fermata" (I am still at the stop), "Sono sceso" (I got off) and "Sono ancora a bordo" (I am still on board). A bad position does not undo the tap.

**G 3. A late ride is never taken away from a traveller who waits for it.**
Evidence: 6 reviews with 1.5 stars; Dixon 2007. Strength: **medium**.
Screen: the next departure takes its place, silently, and the old one stays in one line.

**G 4. One instruction, large. Then what comes after it. Nothing else.**
Evidence: Citymapper, Hörold. Strength: **medium**.

**G 5. Each message is given only once. On board, silence is the normal state.**
Evidence: TfL 2018, 7 reviews, HIG. Strength: **strong**.
Screen: no sound for what travellers see or do themselves (at the stop, on board, arrived). A message that was swiped away never comes back.

**G 6. When it is a guess, the wording says so.**
Evidence: Transit, Dixon 2007. Strength: **medium**.

**G 7. Live guidance lasts exactly as long as the journey.**
Evidence: 11 and 12 reviews; R 21; HIG. Strength: **strong**.
Screen: it continues with the phone locked and after the system has closed the app. It ends on arrival, when the traveller taps "Termina" (End), or 30 minutes after the arrival time.

**G 8. On foot the direction comes from movement, and is hidden when it is not known.**
Evidence: 17 reviews. Strength: **medium**.
Screen: a traveller who stands still, for example in front of a station, needs the compass instead: a reviewer of Transit on Android misses what the iPhone does there.

**G 9. The lock screen has one number, and lights up only when there is something to do.**
Evidence: Transit, MacStories, HIG. Strength: **medium**.

**G 10. Use the location only from "Avvia" to the end, and only with "while using the app" access.**
Evidence: 11 reviews with 1.5 stars, R 13. Strength: **strong**.

**G 11. Nothing else uses this channel.** No rating, no question about crowding, no advert, no news about other lines.
Evidence: Moovit 6 reviews, Transit. Strength: **strong**.

### 7.2 From "Avvia" to arrival

This is a real journey from our tests, from the centre of Mestre to Piazzale Roma on bus 4L at 16:58. The times and messages are those that the web engine produces when the simulated traveller of its tests makes the journey.

| Time | Phase | On the screen | Message | Feedback |
|---|---|---|---|---|
| 16:49:05 | ready | **Parti tra 1 min.** Il bus 4L passa alle 16:58, la fermata è a 6 min a piedi | | |
| 16:50:15 | ready | **Parti ora** | Parti ora per il bus 4L delle 16:58 | **sound** |
| 16:53:00 | walk | **Gira a destra in Corso del Popolo, tra 170 m** | Three turns on the way, once each | light tap, if the app is open |
| 16:55:36 | wait | **4L VENEZIA, tra 2 min** | Sei alla fermata Corso del Popolo Mestrina. […] | |
| 16:57:00 | wait | in arrivo | Il bus 4L sta arrivando | **sound** |
| 16:58:21 | ride | **Scendi a VENEZIA, tra 7 fermate** | Sei a bordo del bus 4L. […] | light tap, if the app is open |
| 17:02:00 | ride | tra 5 fermate | | |
| 17:09:54 | off | **Scendi tra 2 fermate** | Scendi tra 2 fermate: VENEZIA | **sound**, long haptic |
| 17:11:47 | off | **Scendi alla prossima** | Scendi alla prossima: VENEZIA | **sound** |
| 17:12:26 | off | **Scendi qui.** Poi cammina 106 m | Scendi qui: VENEZIA. Poi dopo 40 m gira a sinistra […] | light tap, if the app is open |
| 17:13:46 | done | **Sei arrivato** | Sei arrivato | |

That is four sounds in 25 minutes, and none in the eleven minutes on board before the first alert to get off. A second ride adds two or three. The same journey followed by a boat to Rialto has six.

**Tapping "Avvia".**

- The button is in the bar at the bottom of the page "Viaggio" (Journey), and is the only prominent button of that page. It is not offered for journeys with a shared vehicle [T]; Transit excludes "multimodal trips" too.
- It is available up to 60 minutes before the time to leave, as in Transit, and also to travellers who are already on the way. For a later journey the bar says "Potrai avviare la guida dalle 17:20" (you can start live guidance from 17:20), with the day when it is not today. The web app allows 12 hours; on a phone that would mean hours of location updates for nothing. Strength: weak, to be tested.
- The first time, the app asks for the location ("Serve per guidarti e per dirti dove scendere."), then for notifications ("Per avvisarti anche con il telefono in tasca"). If the traveller denies the location, live guidance follows the clock and the taps, and says so. If the traveller denies notifications, it says "Ti avviso solo con l'app aperta" (I can alert you only while the app is open).
- At the first start one line appears under the instruction: "Guarda la strada e i cartelli prima del telefono." (look at the road and the signs before the phone).

### 7.3 The page

Live guidance is a page of the panel like the others: `PanelList`, one row with one accessibility element for the instruction, system buttons, no custom glass or colour. It opens at **half height**, because on foot the map is part of the guidance. The height that the traveller chooses is remembered (R 2).

| Height | What it shows |
|---|---|
| Low | The bar only: the short instruction as the title ("Gira a destra"), its number as the subtitle ("tra 40 m"). Other apps call this the mini player |
| Half | Instruction, what comes next, the correction buttons |
| Full | The same, then the remaining stops or the legs, then "Avvisi" (Alerts) |

- **"Termina" is a text button in the bar**, always visible. It asks for no confirmation: "Avvia" starts live guidance again and locates the traveller.
- "Back" does not end live guidance. The bar of "Viaggio" then says "Torna alla guida" (back to live guidance). On every other page a system button over the map, near the location button, has the short instruction ("Scendi tra 4 ferm.") and leads back.
- When the alert to get off comes and the panel is low, the panel rises to half height. This is the only time that the panel moves by itself.
- On foot the map follows the walking direction, and does not turn while the traveller stands still. On board, it points north and shows the rest of the line. The position marker is grey without a signal, as in MVGO. With "Reduce motion" the map always points north.

**On foot**

```
┌──────────────────────────────────────┐
│ ‹        Gira a destra       Termina │
│                                      │
│  ↱   Gira a destra                   │
│      in Corso del Popolo             │
│      tra 170 m                       │
│                                      │
│  Fermata Corso del Popolo Mestrina   │
│  a 240 m                             │
│  4L  tra 5 min  16:58                │
│  Arrivi con 2 min di anticipo        │
│                                      │
│ [Sono alla fermata] [Sono a bordo]   │
└──────────────────────────────────────┘
```

**Waiting.** Show the line and the direction as they are written on the vehicle, readable at arm's length. The stop to get off at is already shown here: it answers the first question that travellers have on board, and it is the only warning for a ride of one stop ("Scendi a Rialto, alla prima fermata").

```
│  Fermata Corso del Popolo Mestrina   │
│                                      │
│  4L  VENEZIA                         │
│  ◉ tra 2 min            16:58        │
│                                      │
│  È a 3 fermate da qui · 40 s fa      │
│  Scendi a VENEZIA, alla 7ª fermata   │
│  Dopo: 17:08, 17:18, 17:28           │
│                                      │
│ [Sono a bordo]                       │
```

When the engine has replaced the ride, one more line appears for as long as the old one can still come: "Il bus 4L delle 16:58 risulta passato. Se lo vedi ancora, sali: ti seguo lo stesso." (the 16:58 appears to have gone; if you still see it, get on: I will follow you anyway).

**On board.** Show stops, not minutes. At full height the list of stops is below the instruction, with the vehicle between two of them.

```
│  A bordo del bus 4L                  │
│                                      │
│  Scendi a VENEZIA                    │
│  tra 5 fermate                       │
│                                      │
│  Arrivo alla fermata alle 17:11      │
│                                      │
│ [Sono sceso] [Sono ancora            │
│               alla fermata]          │
```

"Sono ancora alla fermata" disappears once the vehicle has left the second stop. After that only "Sono sceso" remains.

**Before getting off**

```
│  A bordo del bus 4L                  │
│                                      │
│  ▲  Scendi alla prossima             │
│     VENEZIA                          │
│                                      │
│  Poi cammina 106 m. Dalla fermata    │
│  dopo 40 m gira a sinistra e         │
│  attraversa la strada al semaforo.   │
│                                      │
│ [Sono sceso]                         │
```

Size (`largeTitle`), a symbol (`bell.fill`) and the wording distinguish the alert, not a colour. Without a signal: "La tua fermata dovrebbe essere la prossima", "VENEZIA", "Controlla il nome della fermata."

**At a transfer** the time comes first, then the way, then the line and the direction to look for on the vehicle.

```
│  Cambio: hai 8 min                   │
│                                      │
│  ↱  Gira a destra                    │
│     e attraversa il ponte            │
│     tra 300 m                        │
│                                      │
│  Fermata Ferrovia "B" a 310 m        │
│  2  Rialto  tra 8 min   17:22        │
│  Arrivi con 4 min di anticipo        │
│                                      │
│ [Sono alla fermata] [Sono a bordo]   │
```

For a train whose platform is not in the data, add one line: "Il binario è sui tabelloni." (the platform is on the station boards). When the feed has the platform, show it there instead (R 9).

### 7.4 Lock screen and Dynamic Island

**One Live Activity from "Avvia" to arrival.** Its content changes with the phase, its layout does not: small line, large line, one number, one line for what comes next. It shows stop names, never the address or "Casa" (Home): on the last walk it says "Vai a destinazione" (go to the destination).

| Phase | Lock screen | Island, left and right | Minimal |
|---|---|---|---|
| ready | **Parti tra 6 min** · bus 4L alle 16:58 · arrivo 17:12 | walking figure · "6 min" | 6 |
| walk | ↱ **Gira a destra, 40 m** · bus 4L tra 5 min, 2 min di anticipo | arrow · "40 m" | arrow |
| wait | **4L VENEZIA, tra 2 min** · 16:58 · scendi alla 7ª fermata | badge 4L · "2 min" | 2 |
| ride | **Scendi a VENEZIA, tra 5 fermate** · 17:11 · poi 106 m a piedi | badge 4L · "5 ferm." | 5 |
| off | **Scendi alla prossima, VENEZIA** · poi 106 m a piedi | bell · "Scendi" | bell |
| missed connection | **Perdi il battello 2 delle 17:22** · apri per scegliere come proseguire | badge · "!" | ! |
| no signal | the same, with "secondo l'orario" in the small line | the same, grey | the same |
| done | **Sei arrivato** | removed | removed |

```
┌──────────────────────────────────────┐
│ A bordo del bus 4L      Arrivo 17:12 │
│ Scendi a VENEZIA                     │
│ tra 5 fermate                  17:11 │
│ ●━━━━━━━●───○───○───○───○───◎        │
└──────────────────────────────────────┘
```

- **Lifetime.** It starts with the tap on "Avvia". On arrival it leaves the island at once and stays on the lock screen for one minute, like the page. On "Termina" it disappears at once. Half an hour after the end of the journey, live guidance ends by itself.
- **It wakes the phone only for the alerts in section 7.5.** Every other update is silent.
- **The minutes count down by themselves**, drawn by the system from the departure time, so that an app that updates late does not leave "2 min" on the screen.
- **Stale content is marked as stale.** Each update sets the time when it becomes stale: two minutes after the next expected change. After that it shows "Apri per aggiornare" (open to refresh), without a number.
- **One button, only where the app does not know:** "Sono a bordo" after the departure time, "Sì" for the question. On a locked phone it works after Face ID, without opening the app.
- The Watch shows the same Live Activity through the system, without an app of our own. Its content is the two sides of the island.
- **Longer than eight hours** (night trains): the system ends the Live Activity. The alerts must then come as notifications.

### 7.5 Alerts and messages

There are three levels. The wording comes from `messages.ts`: it was tested in the simulations, and the web app uses the same.

**Alert: sound and vibration, the screen lights up. There is something to do now.** With the app open, the first alert to get off has a longer haptic of its own. On a locked phone iOS decides the vibration, and we can customise only the sound ([HIG](https://developer.apple.com/design/human-interface-guidelines/notifications)): one sound for the two alerts to get off, another one for the rest.

| When | Wording |
|---|---|
| Time to leave | Parti ora per il bus 4L delle 16:58 |
| The vehicle has left the previous stop, at most a minute away | Il bus 4L sta arrivando |
| Get off, one stop earlier when the hop is short | Scendi tra 2 fermate: VENEZIA |
| Get off | Scendi alla prossima: VENEZIA |
| The same, by the clock | La tua fermata, VENEZIA, dovrebbe essere la prossima: controlla il nome |
| Still on board after the stop | Hai passato la tua fermata. Scendi a Rialto |
| The ride is canceled | Il bus 4L delle 16:58 è soppresso. Il prossimo passa alle 17:08 |
| The connection is missed, while on board | Perdi il battello 2 delle 17:22. Il prossimo passa alle 17:34 |
| Off the planned route | Non sei più sul percorso previsto |

**Light tap: one haptic with the app open, nothing on a locked phone.**

| When | Wording |
|---|---|
| Turn, 25 s before it | Tra 30 m gira a destra in Corso del Popolo |
| On board | Sei a bordo del bus 4L. Scendi a VENEZIA, tra 7 fermate |
| At the stop to get off | Scendi qui: VENEZIA. Poi dopo 40 m gira a sinistra […] |
| New walking route | Nuovo percorso a piedi; Nuovo percorso: torna indietro |

**Silent: the instruction on the screen changes, with no sound or haptic.**

| When | Wording |
|---|---|
| At the boarding stop | Sei alla fermata […]. Aspetta il bus 4L per VENEZIA |
| New departure time | Il bus 4L ora passa alle 17:02 |
| Short of time | Il bus 4L passa tra 3 min, ti mancano 200 m |
| The ride cannot be caught, or has gone | Non prendi il bus 4L delle 16:58. Il prossimo passa alle 17:08 |
| Tight connection | Al cambio hai 6 min, 5 min di cammino: scendi pronto |
| The same train continues | Resta a bordo: il treno prosegue per Bologna Centrale |
| Arrived | Sei arrivato |

Differences from the web app:

1. **The tight connection is also part of the alert to get off**, as its second sentence: "Scendi alla prossima: VENEZIA. Al cambio hai 6 min, 5 min di cammino." With the phone in a pocket the traveller would miss the silent message, and a separate sound, up to ten minutes early, would come when there is nothing to do yet.
2. **"Non prendi il …" (you will not catch the …) is silent**, because it can be wrong and there is nothing to do: the next departure is already on the screen.
3. The last message stays on the page until the phase changes, with its age ("2 min fa"), instead of disappearing after 12 seconds: a traveller who did not hear it can read it again (Flores 2018).
4. "Tieni l'app aperta" (keep the app open) is removed.

**Turning it off.** The section "Avvisi" at the end of the page, repeated in the settings, has these switches: "Suoni" (sounds, on), "Vibrazione alle svolte" (vibration at turns, on), "Avviso quando il mezzo arriva" (alert when the vehicle arrives, on). The alert to get off has no switch of its own: it is why people start live guidance. iOS can still silence everything.

**Delivery of the alerts.** Each alert uses one channel, never two (HIG). The alert of the Live Activity is the first choice: it expands the island and lights up the screen. Before building it, test it on a phone: locked, with the silent switch on, in a Focus, with headphones. If it does not vibrate in one of these cases, the two alerts to get off become a Time Sensitive notification, whose behaviour is documented, and the Live Activity updates silently at that moment. Without Live Activities, or after eight hours, all alerts are notifications. When another page of our app is open, use the system banner; a tap opens live guidance.

### 7.6 What a tap corrects

| Tap | Available in | What happens |
|---|---|---|
| Sono già a bordo | ready | Finds the matching ride and continues from there |
| Sono alla fermata | ready, on foot | Waiting; the position does not override what the traveller says |
| Sono a bordo | on foot, waiting, unsure | On board, including on a ride that the app had given up as departed |
| **Sono ancora alla fermata** | unsure, **and on board until the second stop** (new) | Back to waiting |
| Aspetto il prossimo | long after the departure, without a signal | The next departure replaces the ride |
| Sono sceso | on board | At the right stop the walk begins; elsewhere the app searches for another journey |
| Sono ancora a bordo | last walk, "sei sceso prima?" | Back on board |
| Cerca da qui | lost, or no route found | Alternative journeys, up to three, as rows of the journey list |

After the system has closed the app, it asks one question instead of guessing: "Sei a bordo del bus 4L?" (are you on bus 4L?) with "Sì" and the other possible answers. The question disappears when the traveller's movement answers it, or after 30 seconds when one answer is likely.

### 7.7 When things go wrong

| Case | On the screen | Announcement |
|---|---|---|
| No signal on board | The stops advance with the clock; "Senza segnale: seguo l'orario." | "dovrebbe essere", then again with the definite wording once the position is back |
| No network | "Senza connessione: orari di 3 min fa." The alert to get off does not need the network | Nothing |
| Late vehicle | The new time replaces the old one, "+4 min" as elsewhere in the app | Silent, and only for delays of 3 minutes or more |
| Not there 5 minutes after its time | The next departure; the old one in one line (G 3) | Silent |
| Canceled | The next departure, or journeys to choose from | Alert |
| Missed connection | The ride continues; under it up to three journeys. **The original journey stays until the traveller chooses one** | Alert, once |
| Better journey found | "Arrivi prima così:" (you arrive earlier this way) and the row | Nothing |
| Stop missed | The next stop that leaves time to press the button | Alert |
| Location denied | "Posizione non consentita: seguo l'orario e i tuoi tocchi." | By the clock, with the uncertain wording |

### 7.8 VoiceOver

- The instruction is one element with one sentence; the focus goes there when the page opens and never moves by itself. The correction buttons are also actions of that element.
- **On foot:** "Gira a destra in Corso del Popolo, tra 170 metri. Bus 4L tra 5 minuti, arrivi con 2 minuti di anticipo."
- **Waiting:** "Bus 4L per Venezia, tra 2 minuti, alle 16 e 58, in tempo reale. Scendi a Venezia, alla settima fermata."
- **On board:** "Scendi a Venezia, tra 5 fermate. Arrivo alla fermata alle 17 e 11."
- **Before getting off:** "Scendi alla prossima fermata: Venezia. Poi cammina 106 metri."
- VoiceOver announces the messages of section 7.5 automatically: an alert interrupts the current speech, the rest waits for it to end. A number that changes is never announced: travellers find it when they look for it.
- On the lock screen each phase has one label with the same sentence. In the island "5 ferm." is read as "Scendi tra 5 fermate".
- **We do not call it guidance for blind people.** The position leaves the last few metres unresolved (R 24, section 1.l of the other document), and no blind person has tried it. The first questions for blind testers are: every stop by name, a choice of how many stops before, and "ripeti" (repeat).

### 7.9 Battery and privacy

- "While using the app" access is enough. Never ask for "always".
- The page before the start has one sentence: "La posizione si usa solo durante la guida. Va al server solo quando serve un nuovo percorso." (the location is used only during live guidance; it goes to the server only when a new route is needed). It must not say "resta sul telefono" (stays on the phone): a refresh sends no position, only the rides and the time at which the traveller reached the stop [T], but a new walk or another journey starts from where the traveller is, like every search.
- Give no number for battery use before it is measured on a phone. The target to measure against is 5% for 20 minutes, the figure of Transit.
- Nothing is kept after the end. No trip history.

### 7.10 Out of scope, and why

- **Guessing the vehicle.** The engine treats the chosen journey as the truth (decision of the project owner). If it is wrong, the traveller uses the correction buttons.
- **"Hurry up", "Fai in tempo" (you will make it).** Messages that switch back and forth between the two are worse than silence. The time and the distance on the screen are enough.
- **Announcing every stop by voice.** See the TfL evidence. Possibly a switch for blind travellers, designed with them.
- **Our own voice.** 7 reviews praise it, 6 report problems. A second step, off by default, only with headphones. VoiceOver already reads the page, and Siri can read a Time Sensitive notification.
- **Motion sensors underground, as in Transit.** This takes years of data and tests in the tunnels. The uncertain wording is the honest version.
- **Best carriage, exit, side of the doors.** Reviewers praise them, but none of our feeds has them.
- **Ratings and questions during the trip, location sharing, trip history, points.** G 11, and private data.
- **A Watch app.** The system shows the Live Activity there. Evaluate that first.
- **Starting hours before, or automatically.** 12 reviews. An App Shortcut ("Portami a casa", take me home) comes after live guidance has been tested on real journeys.
- **Camera view with arrows on the street.** Nobody asked for it.

### 7.11 Order of work, and what to test with people

1. The page with its phases and correction buttons, with the phone in the hand. The engine is ready.
2. The alert to get off with the phone locked, delivered as described in section 7.5. It decides whether the rest is worth building.
3. The Live Activity: on board first, then waiting, then on foot.
4. The search during the journey (missed connection), the shortcut, the voice.

To test, on the lines of Mestre and Rovereto:

1. Two alerts to get off, or one? Do people move at the first or at the second?
2. Is the sound of "sta arrivando" (arriving) useful to a traveller who can see the road?
3. "Tra 5 fermate" (in 5 stops): do people count a stop where the bus does not halt?
4. Do they find "Sono a bordo" without being told, and do they need it?
5. 60 minutes before the departure: is it enough?
6. "5 ferm." in the island: is it understood, or is the number alone better?
