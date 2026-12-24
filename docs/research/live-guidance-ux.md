# Live guidance: how the best apps accompany a traveller, and what ours should do

Research date: 2026-12-24. Purpose: give the person who builds the live guidance ("Avvia") the facts, with the strength of each one, and a proposal that fits the engine we already have. It continues [similar-apps-and-ux.md](similar-apps-and-ux.md): "R n" is a rule of that document (R 1 to R 25), "G n" a rule of this one.

## 0. How to read this document

| Mark | Meaning |
|---|---|
| **[P]** | Peer reviewed study. "Abstract" or "full text" says how much was read |
| **[R]** | Report, thesis or survey that is not peer reviewed, with its sample if it is published |
| **[C]** | Statement or documentation of the company that makes the product |
| **[S]** | App store reviews, counted by us (section 2) |
| **[E]** | Expert review, guideline or press article |
| **[X]** | Search engine extract only: the page itself was not opened. Treat as a lead |
| **[T]** | Read in the code of our web guidance, at the commit `fa4defc` |
| **[I]** | Inference of the author of this document |

No app was opened on a phone. What is said of screens comes from help pages, press and reviews. "Not found" means that the pages we read do not say it, not that the app lacks it.

### The short version

1. **The alert to get off is what people love.** 57 reviews praise being told when to get off or to change, with 4.9 stars on average. It is also what costs the most when it fails: 20 reviews tell of an alert that did not come or came at the wrong moment.
2. **A wrong guess must be easy to correct.** 16 reviews, 14 of them of Transit: people are on the bus and the app does not know it, or the opposite, and there is no way to say so. Our taps answer it, except in one case (section 5).
3. **A late vehicle is not a missed one.** Six angry reviews (1.5 stars) are about an app that says "you missed it" while the bus is turning the corner.
4. **It must end by itself.** 12 reviews tell of a guidance that starts alone or cannot be stopped, two of them of a Live Activity of Citymapper that stays on the iPhone after the trip.
5. **Few words, each one once.** London played a sentence at every stop for four weeks: 817 complaints and no effect that could be measured.
6. **Say "should be" when it is a guess.** The team of Transit took "get off now" out of its alerts underground for this reason. Our engine already does the same.
7. The proposal: one page in the panel with one instruction, one Live Activity from "Avvia" to the arrival, four sounds in a normal journey with one bus, everything else silent.

---

## 1. What the apps do

### 1.1 App by app

| App | Start | On the way | Lock screen | End and correction |
|---|---|---|---|---|
| **Transit, GO** | From a planned trip or from a line; only for trips that leave in the next 60 minutes. Not for "multimodal trips". Who is already on board picks the line | "Go in … minutes", "Hurry up!", "5…4…3…2..more stops", "Your stop is next!", "This is your stop!" | The whole trip. "Your phone will wake only to alert you when it's time to take action". The Dynamic Island grows "if you need to get off soon or hurry" | Ends alone at the destination. The X only makes it small. Another departure with a tap. All [C, [help](https://help.transitapp.com/article/549-how-to-use-go)] |
| **Citymapper, GO** | Button on a trip | One promise: "We'll not send you unnecessary alerts. But the one we will send you is an alert when to get off" [C, [page on GO](https://content.citymapper.com/news/517/go-your-personal-trip-assistant)] | Another content in each phase: on foot the next turn and the live departures, "so you know if you can get a coffee on the way"; waiting the next departure, the carriage, delays; on board the stops to go and an alert before the last one [C, [2022 page](https://content.citymapper.com/news/2553/citymapper-introduces-ios-lock-screen-navigation)] | "Missed a bus for a snack break? Citymapper instantly adjusts your steps" [C, [2025](https://content.citymapper.com/news/2826/2025-thats-a-wrap)]. End and correction not described |
| **Moovit** | "Start" on a trip | Alert when the stop approaches "and again when it's time to get off" [C, [2015](https://www.masstransitmag.com/technology/press-release/12145871/moovit-moovit-adds-live-directions-and-get-off-notifications)] | The alerts come with a locked phone, while the app is not closed [C, same page]. No Live Activity found | Its notification channel "live navigation" also carries adverts [S, 2 reviews] |
| **MVGO (Munich), "Live-Modus", July 2026** | "Start" on a journey | Countdown to the moment to leave, change times every 20 s, a dot on the list of stops. Without GPS the dot becomes grey and stays at the last place. A tap offers other ways on, **and the first journey stays** [C, [press](https://www.swm.de/unternehmen/presse/pressemitteilungen/2026/07-2026/mvg-mvgo-live-modus)] | Since December 2026 cancellations and other ways, also in the Dynamic Island [C, store notes] | A bar at the bottom of the app brings back to the trip [C, press] |
| **NS (Netherlands), December 2026** | Saved trip, by train only. The Live Activity appears 15 minutes before the departure | No guidance on foot | Phase over a timeline (walk, wait, train), countdown to the next point, platform, time to change, side of the doors; a cancelled train offers a new plan. Also on the Watch by itself [E, [iCulture](https://www.iculture.nl/nieuws/ns-app-live-activiteiten/), [Treinreiziger](https://www.treinreiziger.nl/ns-biedt-nu-live-reisinfo-op-vergrendelscherm-iphone/)] | Not found |
| **SBB Mobile** | Trip saved or ticket bought | Notified "when it's time to board, alight or change" [C, [SBB](https://www.sbb.ch/en/travel-information/apps/sbb-mobile/functions/single-journey.html)]; five minutes before a change, with the platform [S] | There is one, but a traveller writes that it stays on "7 Halte" instead of counting [X, SBB community] | Not found |
| **Google Maps** | "Start" on a route, on Android since 2017 | "A notification that tell you when to transfer or get off" [C, [Google](https://blog.google/products-and-platforms/products/maps/never-miss-your-stop-again-step-step-directions-transit-navigation/)] | Live Activities seen by some users in 2024 [E, [9to5Google](https://9to5google.com/2024/07/17/google-maps-live-activities-iphone/)] | The help pages of today do not mention any guidance on public transport |
| **Apple Maps** | "Tap Go or Steps" [C, [guide](https://support.apple.com/guide/iphone/ipha44f57caa/ios)] | Nothing more is documented | Not documented for public transport | On the Watch the turn alerts are for "driving, cycling, or walking directions" [C, [guide](https://support.apple.com/guide/watch/apdea7480950/watchos)]: public transport is not named |
| **DB Navigator** | Saved trip | Notifications of changes, a preview of the trip, a widget [C, [bahn.de](https://www.bahn.de/service/mobile/db-navigator)] | No Live Activity found; a reviewer asks for it in December 2026 [S] | Not found |
| **ÖPNV Navigator (Germany)** | From one hour before | The leg of the moment, from the position of the phone | Live Activity [E, [iphone-ticker](https://www.iphone-ticker.de/oepnv-navigator-aufgewertet-live-aktivitaeten-wagenreihung-und-mehr-230238/)] | Not found |
| **Entur, Trainline, UK Bus Checker, TfL Go, Öffi, Trenìt!, Trenitalia** | No guidance found in the store pages [C] | Travellers of Öffi and of Vienna ask for it [S] | | |

A reviewer of the trade calls the Live Activity of Transit "the best use of the Dynamic Island that I've seen": the stops tick down at the top of the screen while one reads the news, and the island grows two stops before and again at the stop [E, [MacStories 2024](https://www.macstories.net/reviews/transit-is-still-the-best-designed-transit-app-on-the-iphone-in-2024/)].

### 1.2 Moment by moment

- **When it starts.** Always with a tap of the traveller, or for a trip that was saved. The window goes from 15 minutes (NS) to 60 (Transit).
- **On foot.** The next turn, and next to it what matters more: whether the vehicle can still be caught (Citymapper, MVGO).
- **Waiting.** Minutes to the vehicle. Only Transit tells to hurry.
- **On board.** Stops, not minutes. Nobody shows the turns of the bus.
- **Before getting off.** Two schools: one alert (Citymapper) or two, some stops before and at the stop (Transit, Moovit).
- **At a change.** Time, platform, the other ways on. MVGO keeps the first journey while it shows the others.
- **Underground.** Transit counts the stations with the motion sensors: right about 90% of the time within one station [C, [blog](https://blog.transitapp.com/go-underground/)]. Its team says what it changed in the words: a yellow banner, "it's important to say don't necessarily get off when we tell you to", and the alert that said "get off now" now says to pay attention, "your stop is coming up" [C, automatic transcript of a [talk of 2026](https://pycon.de/archive/2026/talks/using-sensor-fusion-and-ml-to-navigate-underground-when-gps-fails/)].
- **Without a network.** GO of Transit goes on with the timetable, and the alert to get off with the GPS [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)].
- **Turning it off.** Transit has a bell inside the trip: reminder to leave, voice, voice only with headphones [C]. Nobody documents a way to say "I am not on board".
- **Battery and privacy.** Transit: about 5% for 20 minutes "glued to your phone", the position is never shared with other riders [C].

---

## 2. What travellers say

### How the reviews were read

Source: the public review feed of the App Store and the public list of Google Play, most recent first, on 2026-12-24. **40,924 texts, 38,970 of Google Play and 1,954 of the App Store**, of 21 apps, in Italian, English and German, with some in Dutch, Norwegian and French. No names were kept.

- The feed of Apple answered empty most of the time. **So nearly all the numbers below are of Android.** The behaviour of the guidance is the same idea, the lock screen is not.
- Patterns of words chose about 1,000 texts that could speak of the guidance (get off, GO, live, lock screen, vibration, voice, battery, position, on foot, on board, underground). They were read in a window of 250 to 430 characters around the word, some in full. By reading they became 229 marks; a script checked that each one belongs to one text that is really there.
- What the patterns miss is not counted. The numbers are lower limits, and one person did the reading.
- Citymapper: 5,176 texts, mean 4.1 stars. Moovit: 4,926, mean 2.5. Transit: 2,227, mean 3.3, of which 1,592 in English between 31 August and 23 December 2026.

### Counts

| What they say | Reviews | Mean stars | Where |
|---|---|---|---|
| **It tells me when to get off, or to change** (praise) | **57** | 4.9 | Citymapper 45, SBB 5, Transit 4, Moovit 3. By the language of the store: German 26, English 22, Italian 9 |
| The alert did not come, or comes only sometimes | 13 | 2.4 | Citymapper 6, Transit 3, SBB 2, Moovit 1, VBB 1 |
| The alert came at the wrong moment | 7 | 2.7 | Citymapper 5: right after boarding, three stops early, by the timetable in a jam, at home |
| They ask for such an alert | 5 | 3.2 | Öffi, SBB, Transit, WienMobil |
| **The app is wrong about "on board", or I cannot tell it** | **16** | 2.7 | Transit 14, Citymapper 1, Moovit 1 |
| "You missed it", and it was only late | 6 | 1.5 | Transit 5, Google Maps 1 |
| The guidance is gone when I leave the app, or in the middle of the trip | 11 | 2.5 | Transit 8, Moovit 2, VBB 1. Some of it is Android closing apps |
| **It starts alone, does not end, or cannot be stopped** | **12** | 1.9 | Citymapper 5, Moovit 5, Transit 1, Google Maps 1 |
| Too many notifications, or one that comes back when it is swiped away | 7 | 2.6 | Transit 5, Citymapper 2 |
| Vibrations on foot that cannot be turned off | 5 | 2.6 | Google Maps 3, Citymapper 2 |
| The arrow or the map points the wrong way on foot | 17 | 2.5 | Citymapper 10, Google Maps 6, Transit 1 |
| Adverts over the trip, or in the channel of the guidance | 6 | 1.5 | Moovit 6 |
| Voice: praise 7, problems 6 | 13 | 4.9 and 2.8 | Praise for headphones; problems: too quiet, too fast, works "50/50" |
| Battery: complaints 28, praise 3 | 31 | 2.2 (complaints) | Citymapper 13 and the 3 praises, Transit 8, Moovit 7. SBB has 26 more, about its automatic ticket |
| The position is asked for always, or without it nothing works | 11 | 1.5 | Moovit 5, Citymapper 3, Transit 2, Öffi 1 |
| They ask for the trip on the lock screen, or praise it | 8 | 4.0 | Citymapper 4, Transit 2, DB 1, NS 1 |

### Voices

- "I'm not apprehensive anymore to take bus without knowing where to get out as it will vibrate before the stop" (Citymapper, English, 5 stars).
- "ti dicono di scendere anche quando sei distratto" (they tell you to get off also when your mind is elsewhere; Citymapper, Italian, 5 stars).
- "I have autism and love that this app tells exactly what bus I need to catch […] how many stops until I need to get off" (Citymapper, 5 stars). A second one, autistic with ADHD, praises the voice of Transit.
- "quando salgo sull'autobus la notifica «scendi la prossima fermata» si presenta appena sono salito" (it comes as soon as I get on; Citymapper, Italian).
- "could y'all add a feature that lets me tell the app I'm not on a bus when it thinks I am?" (Transit, 4 stars).
- "who are you to tell me i should wait an hour for the next bus when the bus is literally turning a corner and was just a few minutes late" (Transit, App Store USA, 1 star).
- "ho chiuso una corsa ma mi notifica sempre di scendere" (I ended a trip and it still tells me to get off; Moovit, Italian, 1 star).
- "the persistent notification on iPhone doesn't disappear when completing journeys and is hard to remove" (Citymapper, App Store UK, 1 star).
- "la navigazione a piedi è resa insopportabile per continue vibrazioni del telefono che non si possono disattivare" (Google Maps, Italian, 2 stars).
- "Die Navigation ist nur optisch, nicht aber akustisch möglich. Was sie für Blinde und Seheingeschränkte nutzlos macht" (only for the eye, useless for blind people; VBB, German, 1 star, spelling corrected).

Italian reviews speak little of guidance: Italians write about adverts and wrong times. Of 1,642 texts on Moovit from Italy only a handful are about it, nearly all negative.

---

## 3. Published research

### 3.1 The alert to get off

| Study | Sample | Finding |
|---|---|---|
| [Flores and Manduchi 2018](https://escholarship.org/uc/item/0x5980c8) [P, full text of the manuscript] | 4 blind people on real buses | The warning when the bus reaches **the stop before** was liked by all: "this alone is worth the price of the app". It gives time to "tie up loose ends". One wanted to choose how early (5 stops), one to ask how many stops are left. What was said can be heard again: useful in the noise. The warning that the bus **arrives**, 5 seconds before, came too late for all four. They proposed from 10 seconds to 5 minutes before; one of them, when it leaves the stop before |
| [Bolechala 2010](https://digitalcommons.usf.edu/etd/1576/) [R, thesis, abstract] | 3 adults with disabilities | They pulled the cord at the right stops, and got off only when the phone told them ("Get ready", "Pull the cord now!") |
| [Azenkot 2011](https://doi.org/10.1145/1978942.1979424) [P, full text] | 13 blind and deaf-blind people, 237 drivers | "I have to breathe down the driver's neck to make sure I don't miss my stop". 211 of the 237 drivers want an app that says when the stop is near |
| [Mirzaei and others](https://par.nsf.gov/servlets/purl/10063454) [P, full text] | 7 blind or low vision people | They want to be told at the right stop, when the vehicle arrives and when the next stop comes, with few commands and everything adjustable |
| [Guide Dogs 2014](https://www.politicshome.com/members/article/too-many-people-heading-for-a-destination-unknown) [R, through a press page] | 818 people with sight loss, UK | 65% missed their stop at least once in six months |

**No study was found that compares how many stops before an alert should come.** The four people above, Transit (two stops, then one) and one Citymapper reviewer (three stations, then shortly before) are all there is.

### 3.2 On foot

- Landmarks are "by far the most predominant navigation cue"; distances and names of streets are used little ([May 2003](https://doi.org/10.1007/s00779-003-0248-5) [P, abstract]).
- 40 people of 50 to 69 years walked two routes of 800 m, with a paper map and with the voice of Apple Maps: same time, but more relaxed with the voice. They could not judge "300 m", wanted banks and traffic lights in the words, and the instruction "just before or slightly ahead of the turning point" ([2025](https://doi.org/10.1038/s41598-025-30590-5) [P, full text]).
- When 52 people could ask for the next instruction themselves, the moment depended on age, sense of direction, length of the street and buildings ([Golab 2022](https://doi.org/10.1080/13875868.2021.1942474) [P, full text]). In a virtual town they asked after 45% of the way to the next corner, on average ([Giannopoulos 2017](https://doi.org/10.4230/LIPIcs.COSIT.2017.16) [P, full text]). So the next turn must stand on the screen long before it is told [I].
- 66 people: those with a GPS map walked farther and slower and stopped more often than those with paper, because they stared at the screen ([Ishikawa 2008](https://doi.org/10.1016/j.jenvp.2007.09.002) [P, through a [digest](https://www.bps.org.uk/research-digest/dont-ditch-your-paper-maps-just-yet)]). Old phones.
- Vibration in an app used in daily life: chosen in a third of the trips, with less distraction ([Pielot 2012](https://doi.org/10.1145/2207676.2208728) [P, abstract]).

### 3.3 Trust, interruption, wrong guesses

- False alarms hurt more than misses: people obey less **and** watch less ([Dixon 2007](https://doi.org/10.1518/001872007X215656) [P, abstract], 32 students at a simulation).
- 15 people had 63.5 notifications a day ([Pielot 2014](https://doi.org/10.1145/2628363.2628364) [P, abstract]). Also a useful one can disturb, depending on what one is doing ([Mehrotra 2016](https://doi.org/10.1145/2858036.2858566) [P, abstract], 20 people).
- **A sentence at every stop.** London added "Please hold on, the bus is about to move" to all its buses for four weeks: 1,040 contacts, 817 of them complaints, half about the moment in which it came; no effect on injuries. The operator's own reading: people "zone out" ([TfL 2018](https://foi.tfl.gov.uk/FOI-1346-1819/180327%20Bus%20Safety%20Announcement%20Outcome.pdf) [R, full text]).
- "User as a sensor": an app for blind travellers in a station **asks** whether they are in the tunnel, because position fails there. Its authors: "one should never count on accurate localization everywhere". All seven kept the phone in the hand, although they did not have to ([RouteNav 2023](https://pmc.ncbi.nlm.nih.gov/articles/PMC10691587/) [P, full text]).

### 3.4 What people ask themselves, phase by phase

In a field test with 36 passengers in Germany ([Hörold, Mayas, Krömker](https://openaccess.cms-conferences.org/publications/book/978-1-4951-2099-2/article/978-1-4951-2099-2_11) [R, full text]):

| Phase | Questions |
|---|---|
| On board | Where am I? When do I get off? Must I press the button? How do I get to the next vehicle? What do I do if something goes wrong now? |
| Change | Which way? How much time? Where exactly does it stop? |

The list of stops with the own position was used the most on board, to see where one is and when to press the button. At the change many read the signs and not the app, sometimes with detours and missed vehicles.

---

## 4. What Apple asks

All from the Human Interface Guidelines and the documentation, read on 2026-12-24.

- **Live Activities** ([HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities), October 2026): for tasks with a beginning and an end, at most eight hours. "Alert people only for essential updates that require their attention". An alert lights the screen, plays the sound of a notification and opens the island. "Don't use push notifications alongside Live Activities for the same updates." No sensitive information on the lock screen. Prefer one button at most. End it at once, and let the summary stay for a time in proportion to the activity. Offer an App Shortcut to start it.
- Heights from 84 to 160 points. In the island each side of the camera has about 52 points, and sometimes only a circle of 28.
- **A button of a Live Activity does nothing on a locked phone** until the person is recognised ([WidgetKit](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)).
- After its `staleDate` the system marks a Live Activity as out of date ([ActivityKit](https://developer.apple.com/documentation/activitykit/activitycontent/staledate)): the lock screen need not lie when the app has died.
- **Notifications** ([HIG](https://developer.apple.com/design/human-interface-guidelines/managing-notifications)): "Time Sensitive" is for something that happens now or within an hour. It passes a Focus, not the silent switch. With compatible headphones and a locked phone Siri reads it aloud by itself, when Announce Notifications is on ([support](https://support.apple.com/en-us/102536)).
- **Haptics** ([HIG](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)): short, for events, always with the same meaning, "make haptics optional".
- **Not documented:** whether the alert of a Live Activity passes a Focus, and what it does with the silent switch on. This decides which way the alert to get off must take (section 7.5).

---

## 5. What our engine already does, and what it lacks

Already right, against the evidence above [T]:

- One instruction at a time, with what follows in small. It shows the next turn as soon as the last one is over, and tells it once, 25 seconds before.
- Two alerts at most to get off: one stop earlier only when the last hop is short, then "alla prossima". They follow the position, and without a signal the clock, with other words: "La tua fermata, VENEZIA, dovrebbe essere la prossima: controlla il nome".
- It says that a vehicle arrives when it was seen at the stop before, at most a minute away: what the four travellers of Flores asked for.
- Each message has a key and comes once.
- A ride given up as missed can still come: who gets on it is taken back to it. **But the screen does not say so.**
- When it does not know, it asks. The traveller is always right.

What is missing, found while this proposal was written:

| # | Gap | Why it matters | What to do |
|---|---|---|---|
| 1 | On board the only tap is "Sono sceso". Who is still at the stop has none, and "Sono sceso" there says "Sei sceso prima della tua fermata?" and looks for another journey (tried in the engine) | The complaint of section 2 (16 reviews), and our own known limit: who waits 80 to 150 m from the point of a station | Show "Sono ancora alla fermata" until the vehicle has left the second stop. The engine takes the tap in that phase already and goes back to waiting (tried); only `view.ts` does not offer it |
| 2 | The ride that was given up is not in the view | Six reviews with 1.5 stars; "Perdi il …" can be wrong for who walks fast | Keep it in one line: "Se lo vedi ancora, sali: ti seguo lo stesso" |
| 3 | No short form of an instruction | The bar of the panel holds about 20 letters, one side of the island about 5 | The value of the view must allow "Gira a destra", "40 m", "4 ferm." without the name of the street |
| 4 | Half an hour after the end the web only stops asking | On a phone the position and the Live Activity would go on: 12 reviews | End the guidance there |
| 5 | A ride of one stop has no time for an alert | Known limit | Say it before: while waiting, the stop and the number of stops are on the screen |
| 6 | A station is called "Fermata Trento" | Nobody says so in Italian | "Stazione" for trains, when the texts are written in the app |

---

## 6. Limits of this research

- **Nothing was seen on a phone.** An hour with Transit, Citymapper and MVGO on an iPhone, on a real bus, would answer more than any page: what the island shows in each phase, how long, with which sound.
- **The reviews are of Android.** 38,970 of 40,924. The feed of Apple was nearly closed that day. Moovit, Transit and Google Maps are over represented in English and in the last months; the counts of two apps cannot be compared.
- "The guidance is gone" is partly a problem of Android, which closes apps in the background. iOS has other rules, and other ways to fail.
- Transit is a North American app: many of its complaints come from feeds without real time.
- No study tested an alert to get off with sighted people, how many stops before it should come, or a Live Activity in a journey. The samples of blind travellers are 3 to 13 people.
- Papers: only the abstract of May, Dixon, both of Pielot and Mehrotra. Ishikawa through a digest, Guide Dogs through a press page. AppleVis, Reddit and the community of SBB could not be opened.
- What Google Maps and Apple Maps show today during a journey by public transport on an iPhone was **not verified**.
- Our own guidance was never tried in the street. Every threshold is a starting value.

---

## 7. Proposal for our app

### 7.1 Rules

**G 1. The alert to get off comes first, before any other part.**
Evidence: 57 against 20 reviews; Flores 2018. Strength: **strong** that it matters, weak on the number of stops.
Screen: when the vehicle leaves the stop before; one stop earlier when the last hop is short. Never by the clock alone with sure words.

**G 2. In every phase one tap says where I am, in both directions.**
Evidence: 16 reviews; "user as a sensor". Strength: **strong**.
Screen: "Sono a bordo" and "Sono ancora alla fermata", "Sono sceso" and "Sono ancora a bordo". A bad position does not undo it.

**G 3. A late ride is never taken away from who waits for it.**
Evidence: 6 reviews with 1.5 stars; Dixon 2007. Strength: **medium**.
Screen: the next departure takes its place, silently, and the old one stays in one line.

**G 4. One instruction, large. Then what comes after it. Nothing else.**
Evidence: Citymapper, Hörold. Strength: **medium**.

**G 5. Every message once. On board silence is the normal state.**
Evidence: TfL 2018, 7 reviews, HIG. Strength: **strong**.
Screen: no sound for what the traveller sees or does themselves (at the stop, on board, arrived). What was swiped away never comes back.

**G 6. When it is a guess, the words say so.**
Evidence: Transit, Dixon 2007. Strength: **medium**.

**G 7. It lives as long as the journey: not less, not more.**
Evidence: 11 and 12 reviews; R 21; HIG. Strength: **strong**.
Screen: it goes on with the phone locked and after the system has closed the app. It ends at the arrival, at "Termina", or 30 minutes after the time of the arrival.

**G 8. On foot the direction comes from the movement, and is not shown when it is not known.**
Evidence: 17 reviews. Strength: **medium**.
Screen: who stands still, as in front of a station, needs the compass instead: a reviewer of Transit misses on Android what the iPhone does there.

**G 9. The lock screen has one number, and wakes only when there is something to do.**
Evidence: Transit, MacStories, HIG. Strength: **medium**.

**G 10. Position only from "Avvia" to the end, only "while using the app".**
Evidence: 11 reviews with 1.5 stars, R 13. Strength: **strong**.

**G 11. Nothing else travels in this channel.** No rating, no question about the crowd, no advert, no news of other lines.
Evidence: Moovit 6 reviews, Transit. Strength: **strong**.

### 7.2 From "Avvia" to the arrival

A real journey of our tests, from the centre of Mestre to Piazzale Roma with the bus 4L at 16:58. Times and words are those that the engine of the web gives when the simulated traveller of its tests makes it.

| Time | Phase | On the screen | Told | Felt |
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

Four sounds in 25 minutes, and none in the eleven minutes on board before the first alert to get off. A second ride adds two or three. In the same journey with a boat after it, to Rialto, there are six.

**The tap on "Avvia".**

- It stands in the bar at the bottom of the page "Viaggio", the only prominent button of that page. Not for journeys with a shared vehicle [T]; Transit leaves out "multimodal trips" too.
- Up to 60 minutes before the time to leave, as Transit; also for who is on the way already. For a later journey the bar says "Potrai avviare la guida dalle 17:20", with its day when it is another one. The web allows 12 hours; on a phone that would be hours of position for nothing. Strength: weak, to be tested.
- First time: the position ("Serve per guidarti e per dirti dove scendere."), then notifications ("Per avvisarti anche con il telefono in tasca"). If the position is refused, the guidance follows the clock and the taps, and says so. If notifications are refused: "Ti avviso solo con l'app aperta".
- At the first start one line under the instruction: "Guarda la strada e i cartelli prima del telefono."

### 7.3 The page

A page of the panel like the others: `PanelList`, one row with one element for the instruction, system buttons, no glass and no colour of ours. It opens at **half height**, because the map is a part of it on foot. The traveller's height is remembered (R 2).

| Height | What stands there |
|---|---|
| Low | The bar only: the instruction in short as the title ("Gira a destra"), its number as the subtitle ("tra 40 m"). This is what others call the small player |
| Half | Instruction, what comes next, the taps |
| Full | The same, then the stops still to come or the legs, then "Avvisi" |

- **"Termina" is a word in the bar**, always there. No question: "Avvia" starts it again and finds the traveller.
- "Back" does not end it. In "Viaggio" the bar then says "Torna alla guida". On every other page a system button over the map, near the one of the position, has the short instruction ("Scendi tra 4 ferm.") and brings back.
- When the alert to get off comes and the panel is low, it rises to half height. The only time that the panel moves by itself.
- The map follows on foot in the direction of the walk, and does not turn while the traveller stands. On board, north up, with the rest of the line. The mark is grey without a signal, as in MVGO. With "Reduce motion" always north up.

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

**Waiting.** Line and direction as they are written on the vehicle, to be read at arm's length. The stop to get off at is already here: it answers the first question on board, and it is the only warning for a ride of one stop ("Scendi a Rialto, alla prima fermata").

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

When the ride was replaced, one line more, for as long as the old one can still come: "Il bus 4L delle 16:58 risulta passato. Se lo vedi ancora, sali: ti seguo lo stesso."

**On board.** Stops, not minutes. The list of the stops is under it at full height, with the vehicle between two of them.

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

"Sono ancora alla fermata" goes away once the vehicle has left the second stop. After that only "Sono sceso" stays.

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

The alert is told by size (`largeTitle`), a symbol (`bell.fill`) and the words, not by a colour. Without a signal: "La tua fermata dovrebbe essere la prossima", "VENEZIA", "Controlla il nome della fermata."

**At a change** the time comes first, then the way, then the words to look for on the vehicle.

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

For a train without a platform in the data one line more: "Il binario è sui tabelloni." A platform that the feed knows takes its place (R 9).

### 7.4 Lock screen and Dynamic Island

**One Live Activity from "Avvia" to the arrival.** Its content changes with the phase, its form does not: small line, large line, one number, one line of what comes next. It shows names of stops, never the address or "Casa": on the last walk it says "Vai a destinazione".

| Phase | Lock screen | Island, left and right | Alone (minimal) |
|---|---|---|---|
| ready | **Parti tra 6 min** · bus 4L alle 16:58 · arrivo 17:12 | walker · "6 min" | 6 |
| walk | ↱ **Gira a destra, 40 m** · bus 4L tra 5 min, 2 min di anticipo | arrow · "40 m" | arrow |
| wait | **4L VENEZIA, tra 2 min** · 16:58 · scendi alla 7ª fermata | badge 4L · "2 min" | 2 |
| ride | **Scendi a VENEZIA, tra 5 fermate** · 17:11 · poi 106 m a piedi | badge 4L · "5 ferm." | 5 |
| off | **Scendi alla prossima, VENEZIA** · poi 106 m a piedi | bell · "Scendi" | bell |
| change lost | **Perdi il battello 2 delle 17:22** · apri per scegliere come proseguire | badge · "!" | ! |
| no signal | the same, with "secondo l'orario" in the small line | the same, grey | the same |
| done | **Sei arrivato** | gone | gone |

```
┌──────────────────────────────────────┐
│ A bordo del bus 4L      Arrivo 17:12 │
│ Scendi a VENEZIA                     │
│ tra 5 fermate                  17:11 │
│ ●━━━━━━━●───○───○───○───○───◎        │
└──────────────────────────────────────┘
```

- **How long.** From the tap on "Avvia". At the arrival it leaves the island at once and stays on the lock screen for one minute, like the page. At "Termina" it goes at once. Half an hour after the end of the journey the guidance ends by itself.
- **It wakes the phone only for the alerts of 7.5.** Every other change is silent.
- **The minutes count down by themselves**, drawn by the system from the time of the departure: an app that is late must not leave "2 min" standing.
- **It gets old visibly.** Each update sets when it is out of date (the next expected change and two minutes). Then: "Apri per aggiornare", without a number.
- **One button, only where the app does not know:** "Sono a bordo" after the time of the departure, "Sì" for the question. On a locked phone it works after Face ID, without opening the app.
- The Watch shows the same through the system, without an app of ours. Its text is the two sides of the island.
- **Longer than eight hours** (night trains): the system ends the Live Activity. The alerts must then come as notifications.

### 7.5 What is told

Three levels. The words are those of `messages.ts`: they were tried in the simulations, and the web says the same.

**Alert: sound and vibration, the screen lights up. There is something to do now.** With the app open the first alert to get off has a longer haptic of its own. On a locked phone iOS decides the vibration, and only the sound can be ours ([HIG](https://developer.apple.com/design/human-interface-guidelines/notifications)): one sound for the two alerts to get off, another one for the rest.

| When | Words |
|---|---|
| Time to leave | Parti ora per il bus 4L delle 16:58 |
| The vehicle has left the stop before, at most a minute away | Il bus 4L sta arrivando |
| Get off, one stop earlier when the hop is short | Scendi tra 2 fermate: VENEZIA |
| Get off | Scendi alla prossima: VENEZIA |
| The same, by the clock | La tua fermata, VENEZIA, dovrebbe essere la prossima: controlla il nome |
| Still on board after the stop | Hai passato la tua fermata. Scendi a Rialto |
| The ride is cancelled | Il bus 4L delle 16:58 è soppresso. Il prossimo passa alle 17:08 |
| The change is lost, on board | Perdi il battello 2 delle 17:22. Il prossimo passa alle 17:34 |
| Another road | Non sei più sul percorso previsto |

**Light tap: one haptic with the app open, nothing on a locked phone.**

| When | Words |
|---|---|
| Turn, 25 s before it | Tra 30 m gira a destra in Corso del Popolo |
| On board | Sei a bordo del bus 4L. Scendi a VENEZIA, tra 7 fermate |
| At the stop | Scendi qui: VENEZIA. Poi dopo 40 m gira a sinistra […] |
| New way on foot | Nuovo percorso a piedi; Nuovo percorso: torna indietro |

**Only written: the instruction changes, nothing is felt.**

| When | Words |
|---|---|
| At the stop | Sei alla fermata […]. Aspetta il bus 4L per VENEZIA |
| Another time | Il bus 4L ora passa alle 17:02 |
| Little time | Il bus 4L passa tra 3 min, ti mancano 200 m |
| Not caught, or gone | Non prendi il bus 4L delle 16:58. Il prossimo passa alle 17:08 |
| Tight change | Al cambio hai 6 min, 5 min di cammino: scendi pronto |
| The same train goes on | Resta a bordo: il treno prosegue per Bologna Centrale |
| Arrived | Sei arrivato |

Changes against the web:

1. **The tight change goes also into the alert to get off**, as its second sentence: "Scendi alla prossima: VENEZIA. Al cambio hai 6 min, 5 min di cammino." With the phone in the pocket the written one would be lost, and a sound of its own up to ten minutes before would leave nothing to do.
2. **"Non prendi il …" is silent**, because it can be wrong and there is nothing to do: the next one is already on the screen.
3. The last message stays on the page until the phase changes, with its age ("2 min fa"), and not for 12 seconds: who did not hear can read it again (Flores 2018).
4. "Tieni l'app aperta" is gone.

**How to turn it off.** Section "Avvisi" at the end of the page, the same in the settings: "Suoni" (on), "Vibrazione alle svolte" (on), "Avviso quando il mezzo arriva" (on). The alert to get off has no switch of its own: it is why people start the guidance. iOS can still silence everything.

**Which way the alerts take.** One way for each alert, never two (HIG). The alert of the Live Activity is the first choice: it opens the island and lights the screen. Before it is built, try on a phone: locked, with the silent switch, in a Focus, with headphones. If it does not vibrate in one of these, the two alerts to get off become a Time Sensitive notification, whose behaviour is documented, and the Live Activity changes silently at that moment. Without Live Activities, or after eight hours, all alerts are notifications. With another page of our app open, the banner of the system; a tap opens the guidance.

### 7.6 What a tap corrects

| Tap | In | What happens |
|---|---|---|
| Sono già a bordo | ready | Finds the ride that fits, goes on from there |
| Sono alla fermata | ready, on foot | Waiting; the position is believed no more than the traveller |
| Sono a bordo | on foot, waiting, unsure | On board, also of the ride given up as gone |
| **Sono ancora alla fermata** | unsure, **and on board until the second stop** (new) | Back to waiting |
| Aspetto il prossimo | long after the departure, without a signal | The next departure takes the place |
| Sono sceso | on board | At the right stop the walk begins; elsewhere another journey is looked for |
| Sono ancora a bordo | last walk, "sei sceso prima?" | Back on board |
| Cerca da qui | lost, or no way found | Other journeys, up to three, as rows of the list of journeys |

After the system has closed the app, one question and not a guess: "Sei a bordo del bus 4L?" with "Sì" and the other answers. It goes away when the way answers it, or after 30 seconds when one answer is likely.

### 7.7 When things go wrong

| Case | On the screen | Told |
|---|---|---|
| No signal on board | The stops go on with the clock; "Senza segnale: seguo l'orario." | "dovrebbe essere", and again with sure words once the position is back |
| No network | "Senza connessione: orari di 3 min fa." The alert to get off does not need it | Nothing |
| Late vehicle | New time in place, "+4 min" as elsewhere in the app | Only from 3 minutes, silent |
| Not there 5 minutes after its time | The next one; the old one in one line (G 3) | Silent |
| Cancelled | The next one, or journeys to choose | Alert |
| Change lost | The ride goes on; under it up to three journeys. **The first journey stays until one is chosen** | Alert, once |
| Better journey found | "Arrivi prima così:" and the row | Nothing |
| Stop missed | The next stop where there is time to press the button | Alert |
| Position refused | "Posizione non consentita: seguo l'orario e i tuoi tocchi." | By the clock, with the unsure words |

### 7.8 VoiceOver

- The instruction is one element with one sentence; the focus goes there when the page opens and never moves by itself. The taps are also actions of that element.
- **On foot:** "Gira a destra in Corso del Popolo, tra 170 metri. Bus 4L tra 5 minuti, arrivi con 2 minuti di anticipo."
- **Waiting:** "Bus 4L per Venezia, tra 2 minuti, alle 16 e 58, in tempo reale. Scendi a Venezia, alla settima fermata."
- **On board:** "Scendi a Venezia, tra 5 fermate. Arrivo alla fermata alle 17 e 11."
- **Before getting off:** "Scendi alla prossima fermata: Venezia. Poi cammina 106 metri."
- It announces by itself what the table 7.5 tells: an alert interrupts, the rest waits for the end of what is being read. A number that changes is never announced: the traveller finds it when they ask.
- On the lock screen each phase has one label with the same sentence. In the island "5 ferm." is read "Scendi tra 5 fermate".
- **We do not call it guidance for blind people.** The position leaves some metres open (R 24, section 1.l of the other document), and nobody who is blind has tried it. With testers the first questions are: every stop by name, a choice of how many stops before, and "ripeti".

### 7.9 Battery and privacy

- "While using the app" is enough. No "always", ever.
- On the page before the start, one sentence: "La posizione si usa solo durante la guida. Va al server solo quando serve un nuovo percorso." Not "resta sul telefono": a refresh sends no position, only the rides and since when somebody is at the stop [T], but a new walk or another journey starts from where the traveller is, like every search.
- No number for the battery before it is measured on a phone. Goal to measure against: 5% for 20 minutes, the figure of Transit.
- Nothing is kept after the end. No history of trips.

### 7.10 Left out, with the reason

- **Guessing the vehicle.** The chosen journey is the truth (decision of the owner). The taps are the way out.
- **"Hurry up", "Fai in tempo".** Messages that take turns are worse than silence; the time and the distance say it.
- **Stop by stop, by voice.** TfL. A switch for blind travellers, with them.
- **Our own voice.** 7 praises, 6 problems. A second step, off by default, only with headphones. VoiceOver reads already, and Siri can read a Time Sensitive notification.
- **Motion sensors underground, as in Transit.** Years of data and tests in the tunnels. The unsure words are the honest version.
- **Best carriage, exit, side of the doors.** Praised, but none of our feeds has them.
- **Ratings and questions during the trip, sharing the position, history of trips, points.** G 11, and private data.
- **An app for the Watch.** The system shows the Live Activity there. Look at that first.
- **A start hours before, or by itself.** 12 reviews. An App Shortcut ("Portami a casa") comes when the guidance has been tried in the street.
- **The camera with arrows on the street.** Nobody asked.

### 7.11 Order, and what to try with people

1. The page with its phases and taps, with the phone in the hand. The engine is ready.
2. The alert to get off with the phone locked, in the ways of 7.5. It decides whether the rest is worth building.
3. The Live Activity: on board first, then waiting, then on foot.
4. The search on the way (lost change), the shortcut, the voice.

To try, on the lines of Mestre and Rovereto:

1. Two alerts to get off, or one? Do people move at the first or at the second?
2. Is the sound of "sta arrivando" useful to who sees the road?
3. "Tra 5 fermate": do people count the stop where the bus does not halt?
4. Do they find "Sono a bordo" without being told, and do they need it?
5. 60 minutes before the departure: is it enough?
6. "5 ferm." in the island: is it understood, or is the number alone better?
