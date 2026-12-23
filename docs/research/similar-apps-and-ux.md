# Similar apps and user experience: what the evidence says

Research date: 2026-12-23. Purpose: give the person who designs the screens and flows of TransitMesh for iOS a base of facts, with the strength of each one.

## 0. How to read this document

Every claim carries a mark for the kind of evidence:

| Mark | Meaning |
|---|---|
| **[P]** | Peer reviewed study. "Abstract" or "full text" says how much was read |
| **[R]** | Survey or report that is not peer reviewed, with its sample if it is published |
| **[C]** | Statement or documentation of the company that makes the product |
| **[S]** | App store reviews, counted by us (details in section 2) |
| **[E]** | Expert review, guideline or press article |
| **[X]** | Search engine extract only: the page itself was not opened. Treat as a lead |
| **[I]** | Inference of the author of this document |

No app was opened and no screenshot was studied. What is said about interfaces comes from help pages, store pages and reviews. This matters most for part 1: see "Limits".

### The short version

1. People open a transit app mostly to answer "when do I leave, and how long do I wait". Departures near me come before trip planning.
2. In 2026 two national apps made a map the first thing people see in a task (SBB for the trip in progress, Rejseplan for the home). Reviews of both are full of people asking for the list back.
3. The worst rated Italian apps fail on slowness, tickets and accounts. The best known one, Moovit, fails on adverts that cover the departure time. We have none of these by design: this is the open space.
4. Real-time information is worth about 1.5 to 2 minutes of waiting, and wrong real-time information destroys trust. How sure a time is must be visible.
5. Several famous numbers are weaker than they look. The "400 ms Doherty threshold" is not in the text it is credited to.

---

## 1. Similar apps, flow by flow

### a. Opening the app: what leaves near me now

| App | First screen | Without location, or for another place |
|---|---|---|
| Transit | "A map with your location and a list of nearby transit lines including their next departure time": 0 taps [C, [help](https://help.transitapp.com/article/93-how-to-use-transit)]. The list is sorted by proximity [C, [FAQ](https://transitapp.com/faqs-en)] | Search a place, long press, "Show nearby lines" [C, same page] |
| Apple Maps | Map. Nearby Transit has to be added to Places, then tap it, then tap a stop [C, [guide](https://support.apple.com/guide/iphone/ipha44f57caa/ios)] | Search a stop |
| Rejseplan (Denmark, new in October 2026) | Current location on an interactive map, with "Leave now" [E, [Mobilsiden](https://mobilsiden.dk/?p=293220)] | Reviewers complain that the start keeps going back to the current location [S, 3 of 100] |
| Öffi | Built around nearby stations, live departures, trip planner and network plans [C, [F-Droid](https://f-droid.org/en/packages/de.schildbach.oeffi/)] | Not documented |
| Citymapper | Not described in its store page. It offers "Save Home, Work and your go-to stops or stations" [C, [App Store](https://apps.apple.com/gb/app/citymapper/id469463298)] | Not documented |

- Best practice found: Transit. Map and list together, and the answer is already in the list.
- Why it is the right question: 73% of 488 OneBusAway users looked for the next real arrival "without consideration of the published schedule" [P, full text, [Ferris 2010](https://doi.org/10.1145/1753326.1753597)]. In a survey of 172 users the top questions were when to leave, how long the wait is, and how long until the next one if I miss this [P, full text, [Kay 2016](https://doi.org/10.1145/2858036.2858558)].
- Rejseplan says 80% of its users open the app only to leave straight away [C, reported by [Mobilsiden](https://mobilsiden.dk/?p=293220)]. The method is not published.

### b. Map with stops

- Apple's guideline: "Cluster overlapping points of interest to improve map legibility", and use the muted map style when your own content must stand out [E, [Apple HIG, Maps](https://developer.apple.com/design/human-interface-guidelines/maps)].
- Nielsen Norman Group (NN/g) disagrees on one common form of clustering: after a usability study of store finders it says that clusters like those of Redfin "should not be implemented" on phones, that pins are often too small to touch, and that the list should be the default view [E, [NN/g 2014](https://www.nngroup.com/articles/mobile-maps-locations/); number of participants not given].
- No controlled study was found that says how many stops a phone map can show. The paper often cited for this, [Burigat and Chittaro 2008](https://doi.org/10.1007/978-3-540-37110-6_2), proposes an algorithm to merge icons and measures its speed; it has no test with users [full text]. A 2019 preprint says clustering is overused to hide slow maps [E, abstract, [Fürhoff](https://doi.org/10.7287/peerj.preprints.27858v3)].
- Vehicles: Transit shows vehicles on the map of a chosen line, with crowding on the vehicle icon [C, [help](https://help.transitapp.com/article/445-how-to-track-departures-on-your-transit-line)].
- Italian review of "Muoversi in Trentino": two stops with the same name on the map and no way to know which direction each one serves [S]. A Transit reviewer says the same about directions [S].
- Exact zoom levels and icon sets of the apps were **not verified**.

### c. Stop page

| Question | What the best ones do |
|---|---|
| Grouping | Transit groups by line. A swipe on the row changes direction. A tap gives later departures and the vehicle [C, [help](https://help.transitapp.com/article/93-how-to-use-transit)]. OneBusAway shows one row per bus, sorted by time [P, Kay 2016] |
| Real time mark | Transit: "two pulsating waves next to the countdown". Without waves the time is greyed and comes from the timetable [C, [help](https://help.transitapp.com/article/445-how-to-track-departures-on-your-transit-line)] |
| Real time by colour | Google Maps: green on time, orange early, red delayed, black "Not updating in real time" [C, [help](https://support.google.com/maps/answer/6142130?hl=en)] |
| Cancelled trips | Transit keeps them in the list as "Cancelled", or "Likely cancelled", and marks "Skips this stop" [C, same help page] |
| Platform | The most praised thing in Trenìt! reviews together with delays: "Indica immediatamente il binario" [S, Italy]. SBB reviewers ask for "which platform do I change to" above all [S] |
| Alerts | Transit: a small triangle next to the line; only serious alerts on the first screen [C, [help](https://help.transitapp.com/article/96-get-notifications-about-disruptions-on-your-line)] |

- Countdown or clock time: **no study that compares the two was found**. One Citymapper review explains the problem of countdown alone: "Means constantly having to look at your phone" [S, UK].
- Colour alone fails. A Moovit user says the black times "only confuse", another says the green ones are not real [S, Italy]. WCAG says that colour must not be the only way to give information [E, [WCAG 1.4.1](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)].

### d. Search

- One field is the norm at the start: Transit has a search bar on top of the first screen for addresses, stops, lines and calendar events, and the origin is the current location, changed with a tap [C, [help](https://help.transitapp.com/article/94-plan-a-trip-from-a-to-b)].
- Transit puts an "instant ETA" box near the bar, a guess of where you are going [C, same page].
- What goes wrong when search changes [S, Rejseplan, Denmark, 100 reviews]: the app forgets the usual stations, the start jumps back to the current location, there are more taps than before, "via" and "departures from" are gone or hidden.
- SBB: searching "Central" to "Bellevue" from Zürich proposes Bellevue in Geneva [S, one review]. In a search over all of Italy this risk is larger: nearness must count [I].
- AVM Venezia: a reviewer who does not know the name of the stop cannot go on, because the app asks for the exact stop [S].

### e. Plan options

| Option | Transit | Google Maps | Apple Maps | Others |
|---|---|---|---|---|
| Leave now / leave at / arrive by | Behind "Leave Now" [C] | Behind "More" [C] | Behind "Time and Options" [C] | A Trenitalia review takes a star off because "arrive by" is missing [S] |
| Means | List of modes and "Options" | Options | "Turn off any type you don't want to use" | Citymapper reviews ask for "no buses" or "only bus and tram" [S, at least 2] |
| Walking speed | In the settings, not in the search [C, [help](https://help.transitapp.com/article/549-how-to-use-go)] | Not documented | Not documented | A reviewer says that SBB now reads Apple Health and gives very long change times to a person who does not carry the phone [S] |
| Minimum time for changes | Not documented | Not documented | Not documented | DB offers it [C, [bahn.de](https://www.bahn.de/bahnbusiness/faq/umstiegszeit-verlaengern), X]. SBB reviewers complain that theirs went away [S, 1] |

Sources: [Transit](https://help.transitapp.com/article/94-plan-a-trip-from-a-to-b), [Google](https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DiOS), [Apple](https://support.apple.com/guide/iphone/ipha44f57caa/ios).

Pattern: time is one tap away and always visible as a label ("Leave now"). All the rest is behind one "Options" button.

### f. Results

- The help pages do not list all the fields of a row, so a full comparison of rows was **not possible** without opening the apps.
- Ordering: Google says the most important factors are "your mode preference, trip durations, and sometimes price" [C, [help](https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DiOS)].
- DB Navigator has a filter "Nur fahrbare Verbindungen" that hides connections with cancellations or changes that cannot be reached [C, [bahn.de](https://www.bahn.de/service/mobile/db-navigator)].
- Bahn-Vorhersage puts a percentage on each connection: the chance that all changes work. Direct trips are marked "Direkt". The page warns that a high score "ist jedoch keine Garantie" [C, [bahnvorhersage.de](https://bahnvorhersage.de/)].
- Transit gives at most three results to those who do not pay [C, [Royale FAQ](https://help.transitapp.com/article/362-royale-faq)].
- Complaints about results [S]: odd routes with useless changes (Citymapper), totals that are too optimistic because they leave out part of the time (Citymapper), only the tightest change shown and not the safer one (SBB), connections in the past shown first (DB).
- Rejseplan 2026: critics say that large map cards leave room for only a few options [E, [Mobilsiden](https://mobilsiden.dk/nyheder/apps-sociale-medier/kritikken-hagler-ned-over-ny-rejseplan-app/)].

### g. Journey detail: the clearest lesson of this research

- In spring 2026 SBB Mobile made the map the default view of a saved trip. **30 of the 250 Swiss reviews we took (12%, May to December 2026) complain about it**, more than any other single interface choice [S]. One sentence for all: "Ich möchte doch nur die Verbindung sehen".
- What they want at a glance when changing: arrival platform, departure platform, time. Not the shape of the route [S].
- SBB partly went back. It answered in the store that the list is now the default until the trip starts [X, developer answers]; a September 2026 review celebrates the old view [S]. Complaints go on until the end of November [S].
- Some reviewers like the map as a second view, for example to walk between platforms [S].
- Google Maps lets the traveller pick a later departure inside the trip, and "your current and future transit times automatically update" [C, [help](https://support.google.com/maps/answer/6142130?hl=en)]. Transit does the same for each leg [C, [help](https://help.transitapp.com/article/549-how-to-use-go)]. DB has "Alternativen suchen" [C].
- Sharing: Transit's link shows followers "your exact origin and destination, your live location" [C, same page]. Useful, but private data.

### h. Delays, uncertainty and alerts

- Point times without uncertainty give false precision; people still want one number to read at a glance [P, full text, Kay 2016].
- The need that apps serve worst: "What is the chance OBA is showing the correct arrival status?" [P, Kay 2016, 172 users]. The worst experience people tell is the bus that is always "9 minutes away" and never comes.
- Alert fatigue is real in 2026:
  - Rejseplan: the old app let users filter by kind of event, the new one is "alt eller intet" (all or nothing). The company admits it does not work as it should [E, [Mobilsiden](https://mobilsiden.dk/nyheder/apps-sociale-medier/ny-rejseplan-app-spammer-pendlere-med-notifikationer/)].
  - Trenitalia: 11 reviews of 250 speak of notifications, about half of them of copies of the same message, one reports 35 in 4 hours. Another person turned them off and now misses the useful ones [S].
- Good practice: Transit asks for the hours; the default is Monday to Friday, 7 to 9 and 16 to 19 [C, [help](https://help.transitapp.com/article/96-get-notifications-about-disruptions-on-your-line)].

### i. Shared vehicles

- Transit shows docks as pins with a level for the bikes available and a lightning mark for electric ones. In a plan it says which stations to use, and a tap on another pin changes the route [C, [help](https://help.transitapp.com/article/100-unlock-a-bikeshare-bike)].
- To ride: "Unlock in [app]". Most places send to the app of the operator [C, same page].
- The open standard for this is GBFS: `rental_uris.ios` opens the operator's app on that vehicle or station, `rental_apps.ios.store_uri` is the store page when the app is missing [C, [GBFS](https://github.com/MobilityData/gbfs/blob/master/gbfs.md)]. The field is optional, so the button must also work without it.
- Offline, Transit removes bikes and scooters from the results [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)].
- No good evidence was found on how many people combine shared vehicles and public transport in one app in Italy.

### j. Saved places and recents: does the evidence support them in a first version?

**Yes, but a small version, and recents before favourites.** The evidence is medium, not strong.

- For: when Rejseplan stopped remembering, reviewers noticed: 5 of 100 ask for saved stations, routes or the last search [S]. An SBB reviewer calls favourite destinations "pretty much the core use-case" [S]. Every leading app has home, work or pinned lines [C].
- Against overvaluing it: hardly anybody praises favourites (1 Moovit review of 150) [S]. Smart card studies show that regular travel is very unequal between people [P, abstract, [Manley 2016](https://doi.org/10.1007/s11116-016-9747-x), 640 million transactions, London]. A Beijing study is quoted as finding no regular pattern for 64% of cards in one month [X].
- Order that follows [I]:
  1. **Recents, automatic.** They need no work from the person and serve also the irregular ones.
  2. **Home and Work**, as two places. All the leaders have them.
  3. **Favourite stop**, best with line and direction, because "when is my next bus" is the most frequent question.
  4. **Favourite lines** only when there are alerts for lines. Alone they add little.

### k. Offline and slow network

| App | Behaviour |
|---|---|
| Transit | Timetables, maps and the planner work offline from timetable data. No real time, alerts or shared vehicles [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)] |
| Citymapper | Keeps saved trips and the last departures. When the network is "too slow" it changes by itself to timetable departures [C, [offline page](https://citymapper.com/news/1196/offline-support)] |
| Google Maps | "Transit, bicycling, or walking directions are unavailable" offline [C, [help](https://support.google.com/maps/answer/6291838?hl=en&co=GENIE.Platform%3DiOS)] |
| Apple Maps | Offline maps include directions for "riding transit" in some areas [C, [support](https://support.apple.com/en-us/105084)] |

Reviews rarely ask for offline (4 of about 1,400), but all four are concrete: tunnels, metro stations, weak signal [S]. People may write "slow" when the cause is the network [I].

### l. Accessibility

- Reviews by blind and low vision people are few but severe, and the same in all countries [S]:
  - Moovit, Italy, October 2026: the VoiceOver focus "salta continuamente".
  - Citymapper, UK, November 2026: "fundamentally inaccessible with Voiceover".
  - SBB, September 2026: the calendar button has no label.
  - Trenitalia, June 2026: with a screen reader the month cannot be changed when buying; no dark mode or high contrast for people with low vision (December 2026).
  - Muoversi in Trentino: 4 of 47 reviews in six years, the last one says nothing has changed since the first.
- What is declared in the App Store: TfL Go and SBB declare VoiceOver, contrast and "differentiate without colour alone" ([TfL Go](https://apps.apple.com/gb/app/tfl-go-plan-pay-travel/id1419541638), [SBB](https://apps.apple.com/ch/app/sbb-mobile/id294855237)). Moovit, Citymapper, Trenitalia and Trenìt! have declared nothing [C, store pages].
- Studies [P]:
  - 13 blind and deaf-blind people: the two values are independence and safety; for deaf-blind people short messages work best ([Azenkot 2011](https://doi.org/10.1145/1978942.1979424), full text).
  - 6 blind people, five weeks: the most useful facts about a stop are its position relative to the crossing, its name and where the sign stands ([StopInfo 2014](https://doi.org/10.1145/2661334.2661378), full text).
  - 24 legally blind people: Google Maps brought them close enough to the stop only 52% of the times, with a mean gap of 7 m ([Pundlik 2023](https://arxiv.org/abs/2309.10940), abstract, preprint). The last metres are not solved by GPS.

---

## 2. What users praise and what they complain about

### How the reviews were read

Source: public App Store review feeds, most recent first, read on 2026-12-23. 13 apps, 1,394 reviews. About 1,200 were read one by one, most of them only in their first 200 to 330 characters. The counts come from word patterns on the full texts, corrected by reading where the text says "by reading". The feed is unstable: some pages came back empty, so the periods have holes. **People who write reviews are not all users**: for the big apps the average rating in the store is far better than the recent reviews.

| App and store | Reviews | Period | 1 to 3 stars | Store average |
|---|---|---|---|---|
| Moovit, Italy | 150 | Jul to Dec 2026 | 75 | 4.5 |
| Trenitalia, Italy | 250 | May to Dec 2026 | 217 | 4.6 |
| Trenìt!, Italy | 50 | Oct 2025 to Dec 2026 | 4 | 4.8 |
| ATM Milano, Italy | 50 | Nov to Dec 2026 | 46 | 1.9 |
| Atac Roma, Italy | 47 | Jan to Apr 2026 | 41 | 1.8 |
| TO Move (GTT Torino), Italy | 50 | Sep to Dec 2026 | 48 | 1.4 |
| AVM Venezia, Italy | 50 | Jun 2024 to Dec 2025 | 50 | 1.5 |
| Muoversi in Trentino, Italy | 47 | 2020 to 2026 | 40 | 2.2 |
| Citymapper, UK | 150 | Sep to Nov 2026 | 46 | 4.8 |
| Transit, USA | 50 | 2 to 9 Dec 2026 | 30 | 4.6 |
| SBB Mobile, Switzerland | 250 | May to Dec 2026 | 198 | 3.1 |
| DB Navigator, Germany | 150 | 2 to 22 Dec 2026 | 110 | 4.4 |
| Rejseplan, Denmark | 100 | 18 Nov to 21 Dec 2026 | 94 | 3.3 |

### Complaints by theme

Shares are of the 1 to 3 star reviews of that app.

| Theme | Where and how often | One voice |
|---|---|---|
| Adverts that cover the answer | Moovit 37 of 75 (49%) | "Se l'autobus è previsto tra un minuto, si rischia addirittura di perderlo" (Moovit, Italy) |
| Wrong or invented times | Citymapper about 29 of 46 including bad routes, Transit about 15 of 30, Moovit about 20 of 75 (all by reading) | "I relied on the times previously and ended up waiting for a bus that never arrived" (Citymapper, UK) |
| Redesign worse than before | Rejseplan 61 of 94 (65%), ATM 19 of 46 (41%), Trenitalia at least 22 of 217 say that the old one was better, SBB map view 30 of all 250 | "Giv os den gamle app tilbage" (give us the old app back; Rejseplan, Denmark) |
| Slow, frozen, does not open | TO Move 11 of 48, Trenitalia 31 of 217 (14%), Moovit 10 of 75, SBB 18 of 198 | "Mentre carica il bus é già partito" (Moovit, Italy) |
| Payment, tickets, refunds | TO Move 79%, ATM 76%, AVM 54%, Trenitalia 43%, Atac 41% | "Ho comprato un biglietto. Ora ho 1,5€ di meno" (Atac, Italy) |
| Login and account | Trenitalia 31 of 217 (14%), Atac 5 of 41 | "Errore generico" (Atac, Italy) |
| Paywall and subscription | Transit about 6 of 30, Moovit up to 18 of 75 | "Everything convenient is now behind a paywall" (Transit, USA) |
| Location or Bluetooth always on | SBB 19 of 198 (mostly for its automatic ticket) | "Location muss immer an sein" (SBB, Switzerland) |
| Too many notifications | Trenitalia 9 of 217, Rejseplan (press) | "8/10 notifiche identiche" (Trenitalia, Italy) |
| Accessibility | 9 clear complaints in all, in 5 apps | See 1.l |

### Praise by theme

- **Simple, fast, to the point.** Trenìt!: 46 of 50 reviews have 4 or 5 stars, and the reasons given are simplicity, platform, delays, and trains of all companies in one search. "Meglio di Trenitalia" [S, Italy]. It is a small sample, but it is the closest thing to our promise in the Italian store.
- **All operators in one place.** Also praised in Transit (Los Angeles) and Citymapper ("I was using 8 different apps") [S].
- **Confidence in unknown cities.** The main praise for Citymapper: 104 of 150 reviews have 4 or 5 stars [S, UK].

### The redesigns people disliked

| Case | What happened | What to take from it |
|---|---|---|
| Rejseplan, October 2026 | New app on a new platform, map first, tested with 20,000 pilot users [C]. Storm of 1 star reviews [E, [6 Oct](https://mobilsiden.dk/nyheder/apps-sociale-medier/kritikken-hagler-ned-over-ny-rejseplan-app/), [7 Oct](https://mobilsiden.dk/nyheder/apps-sociale-medier/efter-kritik-af-opdatering-nu-svarer-rejseplanen-igen/)] | A big pilot does not protect. More taps for the daily task is what hurts |
| SBB Mobile, 2022 and 2026 | The 2022 redesign kept the touch timetable [X, PCtipp] and was called "gentle" by its designers [C, [Unic](https://www.unic.com/en/magazine/sbb-mobile-app-design-principles)]. The anger we measured is about the map view of spring 2026 | We found no proof of a revolt in 2023, although it is often mentioned |
| DB Navigator, 2022 to 2024 | New app beside the old one, still full of errors at first, tickets could not be moved [E, [t3n, Oct 2022](https://t3n.de/news/deutsche-bahn-next-db-navigator-1506501/)] | In December 2026 the complaints are mostly about finding tickets and about the trains, not about that redesign [S] |
| Trenitalia, 2026 | Reviewers call it nicer and slower, more taps to open the ticket [S] | Looks do not pay for lost speed |
| ATM Milano, November 2026 | The QR code became smaller and the gates do not read it [S, 35 of 46 speak of tickets or QR] | One detail can break the main use |
| Citymapper under Via, from March 2023 | The paid features became free and adverts came in [E, [TechCrunch](https://techcrunch.com/2023/05/02/citymapper-lowers-the-paywall-for-premium-features-but-keeps-a-monthly-subscription-for-removing-ads)] | By reading, 13 of 46 low reviews say "it used to be better", because of times and routes, not of looks. The cause cannot be proved from outside |

### Not reached

Google Play pages gave no text, Reddit threads could not be found through search, AppleVis refuses automatic readers. A search extract suggests that adverts are also the first complaint about Moovit on Google Play [X].

---

## 3. Published research

### 3.1 Real-time information and waiting

| Study | Sample | Finding |
|---|---|---|
| [Watkins 2011](https://doi.org/10.1016/j.tra.2011.06.010) [P, abstract] | Riders at Seattle bus stops | Riders with real time say their typical wait is 7.5 minutes, the others 9.9. In the model real time takes 0.7 minutes (13%) off the perceived wait. They also wait almost 2 minutes less in reality. Without it, people feel the wait as longer than it is |
| [Brakewood 2014](https://doi.org/10.1016/j.tra.2014.09.003) [P, full text of the manuscript] | Before and after with control group, 107 and 110 people, Tampa | Usual wait: 1.79 minutes less with real time, 0.21 without. Less anxiety and frustration. **No change in the number of trips** |
| [Ferris 2010](https://doi.org/10.1145/1753326.1753597) [P, full text] | 488 users who chose to answer | 92% more satisfied, 91% say they wait less. The first reason is the end of uncertainty (38% of comments) |
| [Brakewood and Watkins 2019](https://doi.org/10.1080/01441647.2018.1472147) [P, abstract] | Review of the literature | Main benefit: shorter waits. Then shorter trips through better choices, and more use |
| [Gooze 2013](https://doi.org/10.3141/2351-11) [P, abstract] | OneBusAway users | "Riders on average will ride less when they have experienced errors". Letting them report the error, and solving it, softens the damage |

### 3.2 Showing uncertainty

- [Kay 2016](https://doi.org/10.1145/2858036.2858558) [P, full text]: 172 people in the survey, 541 in the experiment. Dot plots with few dots give estimates with about 1.15 times less variance than density curves. Less quoted: many felt "overwhelmed", and **most of those who commented doubted they could use the charts while walking to the stop**.
- The same paper gives a cheap substitute: the age of the data. Expert users already use it to judge the risk.
- [Fernandes 2018](https://doi.org/10.1145/3173574.3173718) [P, abstract]: with 50 dots, decisions were worth 97% of the best possible, 5 points more than without uncertainty. Text gave worse and less stable results, which depended on the probability chosen.
- What this means: uncertainty helps decisions, but the charts were tested sitting down. There is no field test in an app. For a first version use words, marks and ranges, and keep charts for an experiment [I].

### 3.3 What people weigh when they choose a route

| Item | Value in minutes on board | Source |
|---|---|---|
| 1 minute walking | 1.68 in Europe; a 2026 review suggests 1.5 to 1.75 instead of the old 2 | [Wardman 2013](https://eprints.whiterose.ac.uk/id/eprint/225392/) [conference paper, full text]; [Wardman 2026](https://doi.org/10.1016/j.tra.2026.104925) [P, abstract, 2,872 values, 606 studies, 52 countries] |
| 1 minute waiting | 1.80 in Europe; same suggestion | Same |
| 1 minute waiting at a change | 1.84 | Wardman 2013 (26 values) |
| 1 minute late at the destination | **4.1** | Wardman 2013 (37 values) |
| One change, only the bother, London Underground | 3.7 to 5.4, but about 30% of people feel almost nothing and 10% more than 14 | London Transport 1988 and 1995, in [Wardman and Hine 2000](https://eprints.whiterose.ac.uk/2075/1/ITS208_WP546_uploadable.pdf) [R, full text] |
| One change, bus | 3 to 4 minutes of waiting, on top of the real wait | Same (studies of the seventies) |
| One change, suburban rail | 13 if the connection is guaranteed, 20 with a 10% chance that it is 5 minutes late, 39 if that delay is 30 minutes | Same (MVA 1987) |
| Very crowded vehicle | Time counts 2.23 times; a trip on a crowded bus feels almost 6 minutes longer | [Kapatsila 2025](https://doi.org/10.1007/s11116-025-10585-x) [P, abstract, Transit users in Vancouver] |

- Changes are not all equal: the cost varies a lot between stations and platforms ([Guo and Wilson 2011](https://doi.org/10.1016/j.tra.2010.11.002) [P, abstract], 303 movements in 17 stations).
- The most useful line for our design: **the risk of missing the connection costs more than the change itself** (13 against 39).

### 3.4 Maps and colour

- Travellers trust the drawn map more than their own experience: the length on the tube map counts twice as much as travel time ([Guo 2011](https://doi.org/10.1016/j.tra.2011.04.001) [P, abstract], London 1998 to 2005). A drawing changes choices.
- One colour for each route gives more accurate route tracing than one colour for each trunk, but only against some kinds of difficulty ([Lloyd 2018](https://doi.org/10.1007/978-3-319-91376-6_38) [P, abstract], 285 people, New York map). It says nothing about colour blind people.
- About 8% of men of European origin and 0.4% of women have a red-green deficiency ([Birch 2012](https://pubmed.ncbi.nlm.nih.gov/22472762/) [P, X]). Red and green for "late" and "on time" is the worst pair for them.

### 3.5 Response times: famous numbers and their real sources

- **0.1, 1 and 10 seconds**: Nielsen, who cites Miller 1968 and Card 1991 [E, [NN/g](https://www.nngroup.com/articles/response-times-3-important-limits/)]. A synthesis of old work, not an experiment. Good as an order of magnitude.
- **"Doherty threshold, 400 ms"**: [Laws of UX](https://lawsofux.com/doherty-threshold/) credits it to a 1982 IBM paper by Doherty and Thadhani. We searched the [reproduction of that text](https://jlelliotton.blogspot.com/p/the-economic-value-of-rapid-response.html): **no 400 ms is there** (figures not checked). It says that below one second work goes faster, with small groups (15 engineers, 5 forecasters) at terminals of 1982. Do not quote it as a law.
- **Skeleton screens**: the study usually cited found better average scores but no "significant differences in any of the comparisons" ([Mejtoft 2018](https://doi.org/10.1145/3232078.3232086) [P, abstract]). They are not a substitute for speed.

### 3.6 Sheets, hands, permissions

- Bottom sheets: do not stack them, give a visible close button, do not replace a flow of pages with sheets ([NN/g 2023](https://www.nngroup.com/articles/bottom-sheet/) [E], from their observations, no numbers). Apple agrees: one sheet at a time, a grabber when it can be resized ([HIG, Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) [E]).
- Both speak of sheets that open over a page. The permanent panel over a map, as in Apple Maps, was not studied in anything we found.
- One hand: of 780 people seen touching the screen in the street, 49% used one hand, 36% cradled the phone, 15% used two ([Hoober 2013](https://www.uxmatters.com/mt/archives/2013/02/how-do-users-really-hold-mobile-devices.php) [R]). Phones were smaller; people change grip all the time.
- Permission: a reason in the request raised acceptance by 12% (Tan, CHI 2014, reported by [NN/g](https://www.nngroup.com/articles/permission-requests/) [E]). Apple says to ask when the function is used, not at launch, unless the app cannot work without it ([HIG, Privacy](https://developer.apple.com/design/human-interface-guidelines/privacy) [E]).

### 3.7 Italy

Moovit's reports are the only Italian data found. Average wait in 2022: 14 minutes, 16 in Rome [C, [report 2022](https://moovit.com/it/blog/disponibile-il-report-di-fine-anno-2022-di-moovit/)]. What would make people travel more (January 2021, in the pandemic): 48% less crowded vehicles, 27% safer, 25% shorter trips [C, [report 2020](https://moovit.com/it/press-releases/report-2020-di-moovit/)]. The number of answers is not published and Moovit sells real-time systems.

---

## 4. Consequences for our app

### 4.1 Design rules

**1. The first screen answers "what leaves near me" with no taps.**
Evidence: Ferris 2010, Kay 2016, Transit. Strength: **strong** for the question, medium for the layout.
Screen: list of departures from the nearest stops, visible together with the map, not under it.

**2. The list is the content, the map is the support.**
Evidence: 30 of 250 SBB reviews, Rejseplan, NN/g. Strength: **strong** for the trip in progress, medium for the home.
Screen: the panel opens at about half height with at least three departures readable. Trip detail opens as a list. The view the person chooses is remembered.

**3. The daily task never costs an extra tap.**
Evidence: Rejseplan, SBB and Trenitalia reviews. Strength: **medium**.
Screen: write down the taps for "next bus from my stop" and "go home" and test them at every release. Target: 0 and 2.

**4. Always say if a time is real or from the timetable, with a shape and a word, not only a colour.**
Evidence: Transit, Moovit reviews, WCAG, 8% of men. Strength: **strong**.
Screen: wave symbol for live, plain grey time and "da orario" for the rest. VoiceOver says "in tempo reale" or "da orario".

**5. Never show old real time as if it were fresh.**
Evidence: Gooze 2013, Kay 2016 (freshness), wrong times are the first or second complaint in 3 apps. Strength: **strong** that errors hurt, medium for the remedy.
Screen: "aggiornato 40 s fa". After a limit (start with 2 minutes, to be tested) the live mark goes away and the time goes back to the timetable.

**6. Show countdown and clock time together.**
Evidence: Kay (a number to read at a glance), one Citymapper review; no comparative study. Strength: **weak**.
Screen: "4 min" large, "10:10" small. Over 60 minutes only the clock.

**7. Cancelled trips stay in the list, struck through, with the next good one below.**
Evidence: Transit, DB reviews on cancelled stops. Strength: **medium**.
Screen: "Cancellata" as a word, time struck through, never a silent disappearance.

**8. Group departures by line and direction, and always write the direction.**
Evidence: Transit, reviews on stops with the same name. Strength: **medium**; a switch to order by time serves big stations [I].
Screen: one row per line and direction with the next three times. On the map and in search, stops with the same name carry "verso ...".

**9. Platform is a first class fact.**
Evidence: Trenìt! praise, SBB complaints. Strength: **medium**.
Screen: platform in the departure row and in both halves of every change. A changed platform has a word and a mark.

**10. One search field for stops, places and lines; from the current location; easy to change.**
Evidence: Transit, Rejseplan complaints on the start that resets. Strength: **medium**.
Screen: "Dove vuoi andare?". The start is a visible second field. A start chosen by hand is never overwritten.

**11. In search, nearness and size of the place come first, and the town is always written.**
Evidence: SBB "Bellevue", national coverage [I]. Strength: **weak**.
Screen: "Garibaldi, Milano, metro, 300 m". Icon and word for the kind of result.

**12. Recents are automatic and appear before typing.**
Evidence: Rejseplan (5 of 100), section 1.j. Strength: **medium**.
Screen: tap on the field: Home, Work, then the last places and trips. They can be deleted, and stay on the phone.

**13. The app works fully without location.**
Evidence: Apple, NN/g, complaints on "always on". Strength: **medium**.
Screen: without permission: search, recents, favourites and the map of the last area. Ask when the person taps "Vicino a me", with one sentence of reason. Never ask "always" outside live guidance.

**14. Time is visible, the other options are behind one button that says what is on.**
Evidence: three leading apps do so; "arrive by" is asked for. Strength: **medium**.
Screen: chip "Parti ora" (leave, arrive) and chip "Opzioni", which becomes "Opzioni: senza bus" when something is changed.

**15. Rank by how the trip feels, not by minutes only.**
Evidence: section 3.3. Strength: **strong** that walking, waiting and changes weigh more; medium for the exact numbers, mostly British.
Screen: start with walking 1.7, waiting 1.8, each change about 5 minutes in town and more for trains. Label the choices: "più veloce", "meno cambi", "meno a piedi".

**16. Tell the risk of each change, and offer the safer trip.**
Evidence: 13 against 39 minutes (MVA 1987), late arrival counts 4 times, SBB reviews. Strength: **medium**.
Screen: "Cambio stretto: 4 min" in the results row, and the next connection if it is missed ("dopo questo: 10:42").

**17. A results row holds six facts and no more.**
Evidence: Rejseplan complaints on clutter and large cards; no study on the right set. Strength: **weak**.
Screen: leave and arrive times, duration, lines in order, changes, minutes on foot, state (live, late, tight). Crowding and price only if known. At least four rows without scrolling at normal text size.

**18. A departure inside the trip can be changed in place.**
Evidence: Google, Transit, DB. Strength: **medium** (three leaders, no study).
Screen: tap on the leg, choose a later departure, the rest is calculated again.

**19. Uncertainty in words and ranges first, charts later.**
Evidence: Kay (doubts of people who walk), Fernandes. Strength: **medium**.
Screen: "tra 6 e 9 min" when the prediction is weak; one number when the vehicle is near and the data fresh.

**20. Few alerts, each one once, only for what I am doing or chose.**
Evidence: Rejseplan, Trenitalia, Transit hours. Strength: **medium**.
Screen: choice of kind (cancelled, delay over N minutes, platform) and hours. The same event replaces its notification, it does not add one. One language.

**21. Guidance starts and stops only when the person says so.**
Evidence: 4 Citymapper reviews in autumn 2026 on trips or Live Activities that start alone or do not stop; Apple's guidance (at most eight hours, end at once) [E, [HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities)]. Strength: **medium**.
Screen: button "Avvia", a clear "Termina" in the app and at arrival an automatic end.

**22. The answer appears at once, then it gets better.**
Evidence: slowness is a complaint in every low rated app we read; Nielsen's limits; Apple "Show something as soon as possible". Strength: **medium** (that speed matters is certain, the thresholds are conventions).
Screen: touch answered within 0.1 s; departures within 1 s, from saved data if needed with its age; over 1 s show what is being loaded and leave the rest usable. Never cover the times while loading.

**23. Offline shows the last known data and says so.**
Evidence: Transit, Citymapper; four reviews on tunnels. Strength: **medium** for saved trips, weak for a full offline planner.
Screen: the open trip and the favourite stops are saved. Banner "Sei offline: orari salvati alle 9:12". Slow network counts as offline after a few seconds.

**24. Accessible from the first release, as a condition to publish.**
Evidence: section 1.l, WCAG, Apple. Strength: **strong**.
Screen: every row is one VoiceOver element with a full sentence; the focus does not move when times refresh; everything on the map is also in the list; text up to 200%; targets of 44 points; lines have name and shape besides colour; dark mode and high contrast. Declare it in the App Store.

**25. Shared vehicles are a layer that is off by default on the map, and one tap to the operator's app.**
Evidence: Transit, GBFS. Strength: **weak** (one app, no user study).
Screen: vehicles only from close zoom; in the plan "Apri in ..." with the exact vehicle; if the link is missing, the store page.

### 4.2 Do not do this

| Do not | Evidence |
|---|---|
| Open the trip detail on a map | SBB, 30 of 250 reviews. Strong |
| Put adverts, offers, rating requests or full screens between the person and the time | Moovit 49% of low reviews; two DB reviews on rating requests. Strong |
| Put basic departures behind payment | Transit, about 6 of 30. Medium |
| Ask for an account to see departures or plan | Atac and Trenitalia logins. Medium |
| Use only colour for late, live or line | WCAG, 8% of men, Moovit. Strong |
| Repeat the same notification, or offer "all or nothing" | Rejseplan, Trenitalia. Medium |
| Reset the start, the options or the chosen view | Rejseplan, SBB. Medium |
| Read walking speed from Health in silence | One SBB review. Weak, but easy to avoid |
| Stack sheets on sheets | NN/g, Apple. Medium |
| Hide stops in numbered bubbles as the only answer to density | NN/g against, Apple in favour of merging pins that overlap. Contradictory: test it. Better show fewer stops, important ones first [I] |
| Quote "400 ms" or a "thumb zone" as proof | Section 3.5 and 3.6 |
| Replace a habit with a redesign without a way back | Four national or city apps in 2026. Medium |

### 4.3 What to build first

| Order | Feature | Why |
|---|---|---|
| 1 | Departures near me and stop page, with live mark, age of data, cancelled trips, platform | Most frequent question, strongest evidence |
| 2 | Search across all operators with recents | "All in one" is the praise of Trenìt!, Transit and Citymapper |
| 3 | Plan with leave and arrive, ranking by feel, tight change warning | Section 3.3 |
| 4 | Trip detail as a list, with later departures in place | SBB lesson |
| 5 | Accessibility and speed budget | Conditions, not features. Hard to add later |
| 6 | Home, Work and favourite stop | Small cost, medium evidence |
| 7 | Saved trip and last departures offline | Few requests, but it also hides a slow network |
| 8 | "Report a wrong time" | Gooze 2013: reporting softens the damage of errors |

### 4.4 What the evidence does not support, for now

- **Favourite lines, folders, custom icons**: nobody asked. Lines make sense with alerts.
- **Probability charts**: good in experiments, never tested in the street.
- **Full offline planner**: 4 requests in about 1,400 reviews.
- **Crowding**: it changes choices (Kapatsila 2025), but only if the data exist and are right. A Swiss reviewer calls the SBB figures always too low. Leave room for it, do not promise it.
- **Moving vehicles on the general map**: no evidence of benefit found. On the chosen line, yes.
- **Tickets**: the largest source of anger in all the Italian apps. Staying out is an advantage.
- **Guess of the destination, social features, statistics of trips**: only company statements.
- **Live guidance**: useful according to the companies that offer it, but no study was read. Build it after the basics, with rule 21.

### 4.5 Questions to test with real people

1. Half height list with map, or full list with a map button, as the first screen?
2. By line and direction, or by time, at a large station?
3. "4 min" alone or "4 min, 10:10"?
4. How do people read "tra 6 e 9 min"?
5. Which words are clear in Italian for timetable data: "da orario", "previsto", "programmato"?

Five to eight people for each round find the big problems [I]; for numbers use the beta version with a survey.

---

## 5. Limits of this research

- **The apps were not opened.** Rows of results, map zoom levels, icons and number of taps come from help pages, which can be old or incomplete. Flows b and f are the least covered. An hour with Transit, Citymapper, SBB and Trenìt! on a phone would fill the gap.
- **Reviews are biased**: angry people write more, and recent weeks weigh more (strikes, updates, December). Do not compare percentages between apps: periods and samples differ. Patterns of words miss some cases and catch wrong ones; the counts are estimates, with an error of a few reviews each way. One person did the reading, with no second check.
- Most reviews were read only in their first lines. Translations from German, Danish and French are ours.
- The Apple feeds returned empty pages at times. Transit has only 50 reviews of one week, too few for conclusions. MATO (Torino) gave nothing.
- **Google Play, Reddit and AppleVis are missing.** The experience of blind travellers rests on a dozen reviews and three small studies.
- **Papers**: full text read in part for Kay, Ferris, Brakewood 2014, Azenkot, StopInfo, Burigat, Wardman 2013 and Wardman and Hine; only the abstract for the others, and for Birch only a search extract. Bibliographic data were checked on Crossref, Semantic Scholar or the page of the paper.
- **Place and age**: waiting studies come from Seattle and Tampa, 2009 to 2013. Costs of changes come from Britain, some from the seventies and eighties. Nothing Italian and peer reviewed was found.
- Seattle samples are young and male (Ferris: 70% men).
- Company figures (Moovit, Rejseplan, Transit) have no published method.
- Not studied, though in the list of candidates: Roma Mobilità, MATO, WienMobil, Fahrplan CH, Bus Torino, MooneyGo.
- About 80 requests were made to Apple's public services. No reviewer names are kept in this document.
