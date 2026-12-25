# Similar apps and user experience: what the evidence says

Research date: 2026-12-23. Purpose: give whoever designs the screens and flows of TransitMesh for iOS a set of facts, and say how strong the evidence for each one is.

## 0. How to read this document

Every claim is marked with the kind of evidence behind it:

| Mark | Meaning |
|---|---|
| **[P]** | Peer-reviewed study. "Abstract" or "full text" says how much of it was read |
| **[R]** | Survey or report that is not peer reviewed, with its sample size if published |
| **[C]** | Statement or documentation from the company that makes the product |
| **[S]** | App store reviews, counted by us (details in section 2) |
| **[E]** | Expert review, guideline or press article |
| **[X]** | Search engine extract only: the page itself was not opened. Treat as a lead |
| **[I]** | Inference by the author of this document |

No app was opened and no screenshot was studied. Everything said here about interfaces comes from help pages, store pages and reviews. This matters most for section 1: see [Limits of this research](#5-limits-of-this-research).

### The short version

1. People open a transit app mostly to answer "when do I leave, and how long do I wait". Nearby departures come before trip planning.
2. In 2026 two national apps made a map the first thing people see in a task: SBB for the trip in progress, Rejseplan for the home screen. Reviews of both are full of people asking for the list back.
3. The worst-rated Italian apps fail on slowness, tickets and accounts. The best known, Moovit, fails on adverts that cover the departure time. Our design avoids all of these problems, and that is our opportunity.
4. Real-time information is worth about 1.5 to 2 minutes of waiting, and wrong real-time information destroys trust. The app must show how reliable a time is.
5. Several famous numbers are weaker than they look. The "400 ms Doherty threshold" does not appear in the text it is credited to.

---

## 1. Similar apps, flow by flow

### a. Opening the app: what leaves near me now

| App | First screen | Without location, or for another place |
|---|---|---|
| Transit | "A map with your location and a list of nearby transit lines including their next departure time": 0 taps [C, [help](https://help.transitapp.com/article/93-how-to-use-transit)]. The list is sorted by proximity [C, [FAQ](https://transitapp.com/faqs-en)] | Search for a place, long press, "Show nearby lines" [C, same page] |
| Apple Maps | Map. Nearby Transit has to be added to Places first. After that, tap it, then tap a stop [C, [guide](https://support.apple.com/guide/iphone/ipha44f57caa/ios)] | Search for a stop |
| Rejseplan (Denmark, new in October 2026) | Current location on an interactive map, with "Leave now" [E, [Mobilsiden](https://mobilsiden.dk/?p=293220)] | Reviewers complain that the origin keeps resetting to the current location [S, 3 of 100] |
| Öffi | Built around nearby stations, live departures, a trip planner and network plans [C, [F-Droid](https://f-droid.org/en/packages/de.schildbach.oeffi/)] | Not documented |
| Citymapper | Not described on its store page. It offers "Save Home, Work and your go-to stops or stations" [C, [App Store](https://apps.apple.com/gb/app/citymapper/id469463298)] | Not documented |

- Best practice found: Transit. It shows the map and the list together, and the list already contains the answer.
- Why this is the right question: 73% of 488 OneBusAway users looked for the next real arrival "without consideration of the published schedule" [P, full text, [Ferris 2010](https://doi.org/10.1145/1753326.1753597)]. In a survey of 172 users the top questions were when to leave, how long the wait is, and how long until the next one if I miss this one [P, full text, [Kay 2016](https://doi.org/10.1145/2858036.2858558)].
- Rejseplan says that 80% of its users open the app only to leave straight away [C, reported by [Mobilsiden](https://mobilsiden.dk/?p=293220)]. The method is not published.

### b. Map with stops

- Apple's guideline: "Cluster overlapping points of interest to improve map legibility", and use the muted map style when your own content must stand out [E, [Apple HIG, Maps](https://developer.apple.com/design/human-interface-guidelines/maps)].
- Nielsen Norman Group (NN/g) disagrees on one common form of clustering. After a usability study of store finders, it says that clusters like those of Redfin "should not be implemented" on phones, that pins are often too small to touch, and that the list should be the default view [E, [NN/g 2014](https://www.nngroup.com/articles/mobile-maps-locations/); number of participants not given].
- We found no controlled study of how many stops a phone map can show. The paper often cited for this, [Burigat and Chittaro 2008](https://doi.org/10.1007/978-3-540-37110-6_2), proposes an algorithm that merges icons and measures its speed; it includes no user test [full text]. A 2019 preprint says that clustering is overused to hide slow maps [E, abstract, [Fürhoff](https://doi.org/10.7287/peerj.preprints.27858v3)].
- Vehicles: Transit shows vehicles on the map of a selected line, with crowding on the vehicle icon [C, [help](https://help.transitapp.com/article/445-how-to-track-departures-on-your-transit-line)].
- An Italian review of "Muoversi in Trentino" describes two stops with the same name on the map and no way to know which direction each one serves [S]. A Transit reviewer says the same about directions [S].
- The exact zoom levels and icon sets of the apps were **not verified**.

### c. Stop page

| Question | What the best apps do |
|---|---|
| Grouping | Transit groups by line. A swipe on the row switches direction. A tap shows later departures and the vehicle [C, [help](https://help.transitapp.com/article/93-how-to-use-transit)]. OneBusAway shows one row per bus, sorted by time [P, Kay 2016] |
| Real-time indicator | Transit: "two pulsating waves next to the countdown". Without waves, the time is greyed out and comes from the timetable [C, [help](https://help.transitapp.com/article/445-how-to-track-departures-on-your-transit-line)] |
| Real time by colour | Google Maps: green on time, orange early, red delayed, black "Not updating in real time" [C, [help](https://support.google.com/maps/answer/6142130?hl=en)] |
| Canceled trips | Transit keeps them in the list as "Cancelled" or "Likely cancelled", and marks "Skips this stop" [C, same help page] |
| Platform | Together with delays, the feature that Trenìt! reviews praise most: "Indica immediatamente il binario" (it shows the platform straight away) [S, Italy]. What SBB reviewers ask for above all is "which platform do I change to" [S] |
| Alerts | Transit: a small triangle next to the line; only serious alerts on the first screen [C, [help](https://help.transitapp.com/article/96-get-notifications-about-disruptions-on-your-line)] |

- Countdown or clock time: **we found no study that compares the two**. One Citymapper review explains the problem with a countdown alone: "Means constantly having to look at your phone" [S, UK].
- Colour alone fails. One Moovit user says that the black times "only confuse", another that the green ones are not real [S, Italy]. WCAG says that colour must not be the only way to convey information [E, [WCAG 1.4.1](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color.html)].

### d. Search

- A single field is the norm as the starting point. Transit has a search bar at the top of the first screen for addresses, stops, lines and calendar events. The origin is the current location, and a tap changes it [C, [help](https://help.transitapp.com/article/94-plan-a-trip-from-a-to-b)].
- Transit puts an "instant ETA" box near the bar, based on a guess of where you are going [C, same page].
- What goes wrong when search is redesigned [S, Rejseplan, Denmark, 100 reviews]: the app forgets the usual stations, the origin resets to the current location, tasks take more taps than before, and "via" and "departures from" are gone or hidden.
- SBB: a search made in Zürich, from "Central" to "Bellevue", suggests Bellevue in Geneva [S, one review]. Search across all of Italy makes this risk greater: ranking must take proximity into account [I].
- AVM Venezia: a reviewer who does not know the name of the stop cannot continue, because the app asks for the exact stop [S].

### e. Plan options

| Option | Transit | Google Maps | Apple Maps | Others |
|---|---|---|---|---|
| Leave now / leave at / arrive by | Behind "Leave Now" [C] | Behind "More" [C] | Behind "Time and Options" [C] | A Trenitalia review takes a star off because "arrive by" is missing [S] |
| Modes | List of modes and "Options" | Options | "Turn off any type you don't want to use" | Citymapper reviews ask for "no buses" or "only bus and tram" [S, at least 2] |
| Walking speed | In the settings, not in the search [C, [help](https://help.transitapp.com/article/549-how-to-use-go)] | Not documented | Not documented | A reviewer says that SBB now reads Apple Health and gives very long transfer times to a person who does not carry the phone [S] |
| Minimum transfer time | Not documented | Not documented | Not documented | DB offers it [C, [bahn.de](https://www.bahn.de/bahnbusiness/faq/umstiegszeit-verlaengern), X]. SBB reviewers complain that this option was removed [S, 1] |

Sources: [Transit](https://help.transitapp.com/article/94-plan-a-trip-from-a-to-b), [Google](https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DiOS), [Apple](https://support.apple.com/guide/iphone/ipha44f57caa/ios).

Pattern: the time is one tap away and always visible as a label ("Leave now"). Everything else is behind a single "Options" button.

### f. Results

- The help pages do not list all the fields of a row, so a full comparison of rows was **not possible** without opening the apps.
- Ordering: Google says the most important factors are "your mode preference, trip durations, and sometimes price" [C, [help](https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DiOS)].
- DB Navigator has a filter, "Nur fahrbare Verbindungen" (only connections that can be made), that hides connections with cancellations or with transfers that cannot be made [C, [bahn.de](https://www.bahn.de/service/mobile/db-navigator)].
- Bahn-Vorhersage puts a percentage on each connection: the probability that every transfer works. Direct trips are marked "Direkt". The page warns that a high score "ist jedoch keine Garantie" (is no guarantee) [C, [bahnvorhersage.de](https://bahnvorhersage.de/)].
- Transit limits people who do not pay to three results [C, [Royale FAQ](https://help.transitapp.com/article/362-royale-faq)].
- Complaints about results [S]: odd routes with unnecessary transfers (Citymapper), over-optimistic totals that omit part of the time (Citymapper), only the tightest connection shown and not the safer one (SBB), past connections shown first (DB).
- Rejseplan 2026: critics say that large map cards leave room for only a few options [E, [Mobilsiden](https://mobilsiden.dk/nyheder/apps-sociale-medier/kritikken-hagler-ned-over-ny-rejseplan-app/)].

### g. Journey detail: the clearest lesson of this research

- In spring 2026 SBB Mobile made the map the default view of a saved trip. **30 of the 250 Swiss reviews we collected (12%, May to December 2026) complain about it**, more than about any other single interface decision [S]. One sentence sums them up: "Ich möchte doch nur die Verbindung sehen" (I just want to see the connection).
- What these reviewers want at a glance during a transfer is the arrival platform, the departure platform and the time, not the shape of the route [S].
- SBB partly reversed the decision. It replied in the store that the list is now the default until the trip starts [X, developer replies], and a September 2026 review celebrates the return of the old view [S]. Complaints continue until the end of November [S].
- Some reviewers like the map as a second view, for example to walk between platforms [S].
- Google Maps lets the traveller pick a later departure inside the trip, and "your current and future transit times automatically update" [C, [help](https://support.google.com/maps/answer/6142130?hl=en)]. Transit does the same for each leg [C, [help](https://help.transitapp.com/article/549-how-to-use-go)]. DB has "Alternativen suchen" (search for alternatives) [C].
- Sharing: Transit's link shows followers "your exact origin and destination, your live location" [C, same page]. This is useful, but the data is private.

### h. Delays, uncertainty and alerts

- Point estimates without uncertainty give false precision, yet people still want one number to read at a glance [P, full text, Kay 2016].
- The need that apps serve worst: "What is the chance OBA is showing the correct arrival status?" (OBA is OneBusAway) [P, Kay 2016, 172 users]. The worst experience people describe is the bus that is always "9 minutes away" and never comes.
- Alert fatigue is a real problem in 2026:
  - Rejseplan: the old app let users filter by type of event, the new one is "alt eller intet" (all or nothing). The company admits that it does not work as it should [E, [Mobilsiden](https://mobilsiden.dk/nyheder/apps-sociale-medier/ny-rejseplan-app-spammer-pendlere-med-notifikationer/)].
  - Trenitalia: 11 of 250 reviews mention notifications. About half of these are about duplicates of the same message, and one reports 35 in 4 hours. Another person turned notifications off and now misses the useful ones [S].
- Good practice: Transit asks at what hours to send alerts; the default is Monday to Friday, 7 to 9 and 16 to 19 [C, [help](https://help.transitapp.com/article/96-get-notifications-about-disruptions-on-your-line)].

### i. Shared vehicles

- Transit shows docks as pins with a fill level for the available bikes and a lightning bolt for electric ones. In a plan it says which stations to use, and a tap on another pin changes the route [C, [help](https://help.transitapp.com/article/100-unlock-a-bikeshare-bike)].
- To ride: "Unlock in [app]". In most places this opens the operator's app [C, same page].
- The open standard for this is GBFS. `rental_uris.ios` opens the operator's app on that vehicle or station, and `rental_apps.ios.store_uri` is the store page to use when the app is not installed [C, [GBFS](https://github.com/MobilityData/gbfs/blob/master/gbfs.md)]. The field is optional, so the button must also work without it.
- Offline, Transit removes bikes and scooters from the results [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)].
- We found no good evidence of how many people in Italy combine shared vehicles and public transport in one app.

### j. Saved places and recents: does the evidence support them in a first version?

**Yes, but in a small version, and recents before favourites.** The evidence is medium, not strong.

- For: when Rejseplan stopped remembering them, reviewers noticed. 5 of 100 ask for saved stations, routes or the last search [S]. An SBB reviewer calls favourite destinations "pretty much the core use-case" [S]. Every leading app has home, work or pinned lines [C].
- Against giving them too much weight: hardly anybody praises favourites (1 Moovit review of 150) [S]. Smart card studies show that the regularity of travel varies widely between people [P, abstract, [Manley 2016](https://doi.org/10.1007/s11116-016-9747-x), 640 million transactions, London]. A Beijing study is quoted as finding no regular pattern for 64% of cards in one month [X].
- The resulting order of priority [I]:
  1. **Recents, automatic.** They need no effort from the traveller and also help people who do not travel regularly.
  2. **Home and Work**, as two places. All the leading apps have them.
  3. **Favourite stop**, ideally with line and direction, because "when is my next bus" is the most frequent question.
  4. **Favourite lines** only once there are alerts for lines. On their own they add little.

### k. Offline and slow network

| App | Behaviour |
|---|---|
| Transit | Timetables, maps and the planner work offline from timetable data. No real time, alerts or shared vehicles [C, [help](https://help.transitapp.com/article/90-does-transit-work-offline)] |
| Citymapper | Keeps saved trips and the last departures. When the network is "too slow", it switches to scheduled departures automatically [C, [offline page](https://citymapper.com/news/1196/offline-support)] |
| Google Maps | "Transit, bicycling, or walking directions are unavailable" offline [C, [help](https://support.google.com/maps/answer/6291838?hl=en&co=GENIE.Platform%3DiOS)] |
| Apple Maps | Offline maps include directions for "riding transit" in some areas [C, [support](https://support.apple.com/en-us/105084)] |

Reviews rarely ask for offline support (4 of about 1,400), but all four describe concrete situations: tunnels, metro stations, weak signal [S]. People may write "slow" when the cause is the network [I].

### l. Accessibility

- Reviews by blind and low-vision people are few but severe, and they are similar in every country [S]:
  - Moovit, Italy, October 2026: the VoiceOver focus "salta continuamente" (keeps jumping).
  - Citymapper, UK, November 2026: "fundamentally inaccessible with Voiceover".
  - SBB, September 2026: the calendar button has no label.
  - Trenitalia, June 2026: with a screen reader, the month cannot be changed during a purchase; no dark mode or high contrast for people with low vision (December 2026).
  - Muoversi in Trentino: 4 of 47 reviews in six years; the last one says that nothing has changed since the first.
- What the App Store pages declare: TfL Go and SBB declare VoiceOver, contrast and "differentiate without colour alone" ([TfL Go](https://apps.apple.com/gb/app/tfl-go-plan-pay-travel/id1419541638), [SBB](https://apps.apple.com/ch/app/sbb-mobile/id294855237)). Moovit, Citymapper, Trenitalia and Trenìt! have declared nothing [C, store pages].
- Studies [P]:
  - 13 blind and deaf-blind people: the two core values are independence and safety; for deaf-blind people short messages work best ([Azenkot 2011](https://doi.org/10.1145/1978942.1979424), full text).
  - 6 blind people, five weeks: the most useful facts about a stop are its position relative to the crossing, its name and where the sign stands ([StopInfo 2014](https://doi.org/10.1145/2661334.2661378), full text).
  - 24 legally blind people: Google Maps brought them close enough to the stop only 52% of the time, with a mean gap of 7 m ([Pundlik 2023](https://arxiv.org/abs/2309.10940), abstract, preprint). GPS does not solve the last few metres.

---

## 2. What users praise and what they complain about

### How the reviews were read

Source: public App Store review feeds, most recent first, read on 2026-12-23. The sample is 1,394 reviews of 13 apps. About 1,200 were read one by one, most of them only in their first 200 to 330 characters. The counts come from keyword patterns run on the full texts; where the document says "manual count", they were corrected by reading the reviews. The feed is unstable: some pages came back empty, so the periods have gaps. **People who write reviews do not represent all users**: for the big apps the average rating in the store is far better than the recent reviews.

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

Unless a row says otherwise, shares are of the 1- to 3-star reviews of that app.

| Theme | Where and how often | Sample quote |
|---|---|---|
| Adverts that cover the answer | Moovit 37 of 75 (49%) | "Se l'autobus è previsto tra un minuto, si rischia addirittura di perderlo" (if the bus is due in a minute, you can even miss it; Moovit, Italy) |
| Wrong or invented times | Citymapper about 29 of 46 including bad routes, Transit about 15 of 30, Moovit about 20 of 75 (all by manual count) | "I relied on the times previously and ended up waiting for a bus that never arrived" (Citymapper, UK) |
| Redesign worse than before | Rejseplan 61 of 94 (65%), ATM 19 of 46 (41%), Trenitalia at least 22 of 217 say that the old one was better, SBB map view 30 of all 250 | "Giv os den gamle app tilbage" (give us the old app back; Rejseplan, Denmark) |
| Slow, frozen, does not open | TO Move 11 of 48, Trenitalia 31 of 217 (14%), Moovit 10 of 75, SBB 18 of 198 | "Mentre carica il bus é già partito" (while it loads, the bus has already left; Moovit, Italy) |
| Payment, tickets, refunds | TO Move 79%, ATM 76%, AVM 54%, Trenitalia 43%, Atac 41% | "Ho comprato un biglietto. Ora ho 1,5€ di meno" (I bought a ticket. Now I have €1.50 less; Atac, Italy) |
| Login and account | Trenitalia 31 of 217 (14%), Atac 5 of 41 | "Errore generico" (generic error; Atac, Italy) |
| Paywall and subscription | Transit about 6 of 30, Moovit up to 18 of 75 | "Everything convenient is now behind a paywall" (Transit, USA) |
| Location or Bluetooth always on | SBB 19 of 198 (mostly for its automatic ticket) | "Location muss immer an sein" (location must always be on; SBB, Switzerland) |
| Too many notifications | Trenitalia 9 of 217, Rejseplan (press) | "8/10 notifiche identiche" (identical notifications; Trenitalia, Italy) |
| Accessibility | 9 clear complaints in total, across 5 apps | See section 1.l |

### Praise by theme

- **Simple, fast, to the point.** Trenìt!: 46 of 50 reviews have 4 or 5 stars. The reasons given are simplicity, platforms, delays, and trains of all companies in one search. "Meglio di Trenitalia" (better than Trenitalia) [S, Italy]. The sample is small, but this is the app in the Italian store that comes closest to what we promise.
- **All operators in one place.** Also praised in Transit (Los Angeles) and Citymapper ("I was using 8 different apps") [S].
- **Confidence in unknown cities.** The main praise for Citymapper: 104 of 150 reviews have 4 or 5 stars [S, UK].

### The redesigns people disliked

| Case | What happened | What to take from it |
|---|---|---|
| Rejseplan, October 2026 | New app on a new platform, map first, tested with 20,000 pilot users [C]. A wave of 1-star reviews followed [E, [6 Oct](https://mobilsiden.dk/nyheder/apps-sociale-medier/kritikken-hagler-ned-over-ny-rejseplan-app/), [7 Oct](https://mobilsiden.dk/nyheder/apps-sociale-medier/efter-kritik-af-opdatering-nu-svarer-rejseplanen-igen/)] | A large pilot is no protection. What hurts is more taps for the daily task |
| SBB Mobile, 2022 and 2026 | The 2022 redesign kept the touch timetable [X, PCtipp] and its designers called it "gentle" [C, [Unic](https://www.unic.com/en/magazine/sbb-mobile-app-design-principles)]. The anger we measured is about the map view of spring 2026 | We found no evidence of a revolt in 2023, although it is often mentioned |
| DB Navigator, 2022 to 2024 | New app released beside the old one, still full of bugs at first; tickets could not be moved between the two apps [E, [t3n, Oct 2022](https://t3n.de/news/deutsche-bahn-next-db-navigator-1506501/)] | In December 2026 the complaints are mostly about finding tickets and about the trains, not about that redesign [S] |
| Trenitalia, 2026 | Reviewers call it nicer but slower, with more taps to open the ticket [S] | Better looks do not make up for lost speed |
| ATM Milano, November 2026 | The QR code became smaller and the ticket gates do not read it [S, 35 of 46 mention tickets or QR] | One detail can break the main use case |
| Citymapper under Via, from March 2023 | The paid features became free and adverts were introduced [E, [TechCrunch](https://techcrunch.com/2023/05/02/citymapper-lowers-the-paywall-for-premium-features-but-keeps-a-monthly-subscription-for-removing-ads)] | By manual count, 13 of 46 low-rated reviews say "it used to be better", because of times and routes, not looks. The cause cannot be proved from outside |

### Sources we could not reach

Google Play pages returned no text, Reddit threads could not be found through search, and AppleVis blocks automated readers. A search extract suggests that adverts are also the top complaint about Moovit on Google Play [X].

---

## 3. Published research

### 3.1 Real-time information and waiting

| Study | Sample | Finding |
|---|---|---|
| [Watkins 2011](https://doi.org/10.1016/j.tra.2011.06.010) [P, abstract] | Riders at Seattle bus stops | Riders with real-time information say their typical wait is 7.5 minutes, the others 9.9. In the model, real-time information takes 0.7 minutes (13%) off the perceived wait. These riders also wait almost 2 minutes less in reality. Without real-time information, people perceive the wait as longer than it is |
| [Brakewood 2014](https://doi.org/10.1016/j.tra.2014.09.003) [P, full text of the manuscript] | Before and after with control group, 107 and 110 people, Tampa | Usual wait: 1.79 minutes less with real-time information, 0.21 without. Less anxiety and frustration. **No change in the number of trips** |
| [Ferris 2010](https://doi.org/10.1145/1753326.1753597) [P, full text] | 488 users who chose to respond | 92% more satisfied, 91% say they wait less. The main reason is the end of uncertainty (38% of comments) |
| [Brakewood and Watkins 2019](https://doi.org/10.1080/01441647.2018.1472147) [P, abstract] | Review of the literature | Main benefit: shorter waits. Then shorter trips through better choices, and more use of transit |
| [Gooze 2013](https://doi.org/10.3141/2351-11) [P, abstract] | OneBusAway users | "Riders on average will ride less when they have experienced errors". Letting them report the error, and fixing it, reduces the damage |

### 3.2 Showing uncertainty

- [Kay 2016](https://doi.org/10.1145/2858036.2858558) [P, full text]: 172 people in the survey, 541 in the experiment. Dot plots with few dots give estimates with about 1.15 times less variance than density curves. A less quoted finding is that many felt "overwhelmed", and that **most of those who commented doubted they could use the charts while walking to the stop**.
- The same paper suggests a cheap substitute: showing the age of the data. Expert users already use it to judge the risk.
- [Fernandes 2018](https://doi.org/10.1145/3173574.3173718) [P, abstract]: with 50 dots, decisions were worth 97% of the best possible, 5 points more than without uncertainty. Text gave worse and less stable results, which depended on the probability chosen.
- What this means: showing uncertainty helps decisions, but the charts were tested with people sitting down. There is no field test in an app. For a first version, use words, symbols and ranges, and keep charts for an experiment [I].

### 3.3 What people weigh when they choose a route

| Item | Equivalent in-vehicle time, in minutes | Source |
|---|---|---|
| 1 minute walking | 1.68 in Europe; a 2026 review suggests 1.5 to 1.75 instead of the old 2 | [Wardman 2013](https://eprints.whiterose.ac.uk/id/eprint/225392/) [conference paper, full text]; [Wardman 2026](https://doi.org/10.1016/j.tra.2026.104925) [P, abstract, 2,872 values, 606 studies, 52 countries] |
| 1 minute waiting | 1.80 in Europe; same suggestion | Same |
| 1 minute waiting at a transfer | 1.84 | Wardman 2013 (26 values) |
| 1 minute late at the destination | **4.1** | Wardman 2013 (37 values) |
| One transfer, pure transfer penalty (walking and waiting not included), London Underground | 3.7 to 5.4, but about 30% of people feel almost nothing and 10% more than 14 | London Transport 1988 and 1995, in [Wardman and Hine 2000](https://eprints.whiterose.ac.uk/2075/1/ITS208_WP546_uploadable.pdf) [R, full text] |
| One transfer, bus | 3 to 4 minutes of waiting, on top of the real wait | Same (studies from the 1970s) |
| One transfer, suburban rail | 13 if the connection is guaranteed, 20 with a 10% chance that it is 5 minutes late, 39 if that delay is 30 minutes | Same (MVA 1987) |
| Very crowded vehicle | In-vehicle time counts 2.23 times as much; a trip on a crowded bus feels almost 6 minutes longer | [Kapatsila 2025](https://doi.org/10.1007/s11116-025-10585-x) [P, abstract, Transit users in Vancouver] |

- Transfers are not all equal: the cost varies a lot between stations and platforms ([Guo and Wilson 2011](https://doi.org/10.1016/j.tra.2010.11.002) [P, abstract], 303 movements in 17 stations).
- The most useful finding for our design: **the risk of missing the connection costs more than the transfer itself** (13 against 39).

### 3.4 Maps and colour

- Travellers trust the drawn map more than their own experience: length on the tube map counts twice as much as travel time ([Guo 2011](https://doi.org/10.1016/j.tra.2011.04.001) [P, abstract], London 1998 to 2005). The way a map is drawn changes the routes people choose.
- One colour for each route gives more accurate route tracing than one colour for each trunk, but only against some kinds of difficulty ([Lloyd 2018](https://doi.org/10.1007/978-3-319-91376-6_38) [P, abstract], 285 people, New York map). The study says nothing about colour-blind people.
- About 8% of men of European origin and 0.4% of women have a red-green deficiency ([Birch 2012](https://pubmed.ncbi.nlm.nih.gov/22472762/) [P, X]). Red and green for "late" and "on time" is the worst pair for them.

### 3.5 Response times: famous numbers and their real sources

- **0.1, 1 and 10 seconds**: Nielsen, who cites Miller 1968 and Card 1991 [E, [NN/g](https://www.nngroup.com/articles/response-times-3-important-limits/)]. This is a synthesis of old work, not an experiment. It is good as an order of magnitude.
- **"Doherty threshold, 400 ms"**: [Laws of UX](https://lawsofux.com/doherty-threshold/) credits it to a 1982 IBM paper by Doherty and Thadhani. We searched the [reproduction of that text](https://jlelliotton.blogspot.com/p/the-economic-value-of-rapid-response.html): **it does not mention 400 ms** (figures not checked). It says that work goes faster when the response time is below one second, based on small groups (15 engineers, 5 forecasters) at 1982 terminals. Do not quote it as a law.
- **Skeleton screens**: the study usually cited found better average scores but no "significant differences in any of the comparisons" ([Mejtoft 2018](https://doi.org/10.1145/3232078.3232086) [P, abstract]). They are not a substitute for speed.

### 3.6 Sheets, hands, permissions

- Bottom sheets: do not stack them, provide a visible close button, and do not replace a flow of pages with sheets ([NN/g 2023](https://www.nngroup.com/articles/bottom-sheet/) [E], from their observations, no numbers). Apple agrees: one sheet at a time, with a grabber when it can be resized ([HIG, Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets) [E]).
- Both discuss sheets that open over a page. Nothing we found studies a permanent panel over a map, as in Apple Maps.
- One-handed use: of 780 people seen touching the screen in the street, 49% used one hand, 36% cradled the phone, 15% used two ([Hoober 2013](https://www.uxmatters.com/mt/archives/2013/02/how-do-users-really-hold-mobile-devices.php) [R]). Phones were smaller then, and people change grip all the time.
- Permissions: giving a reason in the request raised acceptance by 12% (Tan, CHI 2014, reported by [NN/g](https://www.nngroup.com/articles/permission-requests/) [E]). Apple says to ask when the feature is used, not at launch, unless the app cannot work without it ([HIG, Privacy](https://developer.apple.com/design/human-interface-guidelines/privacy) [E]).

### 3.7 Italy

Moovit's reports are the only Italian data we found. The average wait in 2022 was 14 minutes, 16 in Rome [C, [report 2022](https://moovit.com/it/blog/disponibile-il-report-di-fine-anno-2022-di-moovit/)]. What would make people travel more (January 2021, during the pandemic): 48% less crowded vehicles, 27% safer, 25% shorter trips [C, [report 2020](https://moovit.com/it/press-releases/report-2020-di-moovit/)]. The number of respondents is not published, and Moovit sells real-time systems.

---

## 4. Consequences for our app

### 4.1 Design rules

**1. The first screen answers "what leaves near me" with no taps.**
Evidence: Ferris 2010, Kay 2016, Transit. Strength: **strong** for the question, medium for the layout.
Screen: a list of departures from the nearest stops, visible together with the map, not below it.

**2. The list is the content, the map supports it.**
Evidence: 30 of 250 SBB reviews, Rejseplan, NN/g. Strength: **strong** for the journey in progress, medium for the home screen.
Screen: the panel opens at about half height with at least three departures readable. Journey detail opens as a list. The app remembers the view that the traveller chooses.

**3. The daily task never costs an extra tap.**
Evidence: Rejseplan, SBB and Trenitalia reviews. Strength: **medium**.
Screen: write down the number of taps for "next bus from my stop" and "go home" and test them at every release. Target: 0 and 2.

**4. Always show whether a time is real-time or scheduled, with a symbol and a word, not only a colour.**
Evidence: Transit, Moovit reviews, WCAG, 8% of men. Strength: **strong**.
Screen: a wave symbol for real-time departures, a plain grey time and "da orario" (scheduled) for the rest. VoiceOver says "in tempo reale" (real time) or "da orario".

**5. Never show old real-time data as if it were fresh.**
Evidence: Gooze 2013, Kay 2016 (freshness); wrong times are the first or second complaint in 3 apps. Strength: **strong** that errors hurt, medium for the remedy.
Screen: "aggiornato 40 s fa" (updated 40 s ago). After a limit (start with 2 minutes, to be tested) the real-time indicator disappears and the app shows the scheduled time again.

**6. Show countdown and clock time together.**
Evidence: Kay (a number to read at a glance), one Citymapper review; no comparative study. Strength: **weak**.
Screen: "4 min" large, "10:10" small. Over 60 minutes, only the clock time.

**7. Canceled trips stay in the list, struck through, with the next valid one below.**
Evidence: Transit, DB reviews about canceled stops. Strength: **medium**.
Screen: the word "Cancellata" (canceled), the time struck through. A trip never disappears silently.

**8. Group departures by line and direction, and always show the direction.**
Evidence: Transit, reviews about stops with the same name. Strength: **medium**; a switch to sort by time helps at large stations [I].
Screen: one row per line and direction with the next three times. On the map and in search, stops with the same name are labelled "verso ..." (towards ...).

**9. The platform is essential information.**
Evidence: Trenìt! praise, SBB complaints. Strength: **medium**.
Screen: the platform in the departure row and on both sides of every transfer. A platform change is marked with a word and a symbol.

**10. One search field for stops, places and lines; origin at the current location; easy to change.**
Evidence: Transit, Rejseplan complaints about the origin that resets. Strength: **medium**.
Screen: "Dove vuoi andare?" (where do you want to go?). The origin is a second visible field. The app never overwrites an origin that the traveller chose.

**11. Search ranks by proximity and by the size of the place, and always shows the town.**
Evidence: SBB "Bellevue", national coverage [I]. Strength: **weak**.
Screen: "Garibaldi, Milano, metro, 300 m". An icon and a word for the type of result.

**12. Recents are automatic and appear before typing.**
Evidence: Rejseplan (5 of 100), section 1.j. Strength: **medium**.
Screen: a tap on the field shows Home, Work, then the most recent places and journeys. They can be deleted, and they stay on the phone.

**13. The app works fully without location.**
Evidence: Apple, NN/g, complaints about "always on". Strength: **medium**.
Screen: without permission, the app offers search, recents, favourites and the map of the last area. It asks for permission when the traveller taps "Vicino a me" (near me), with a reason in one sentence. It never asks for "always" outside live guidance.

**14. Time is visible; the other options are behind one button that shows which are active.**
Evidence: three leading apps do so; reviewers ask for "arrive by". Strength: **medium**.
Screen: a "Parti ora" (leave now) chip for departure or arrival time, and an "Opzioni" (options) chip that becomes "Opzioni: senza bus" (options: no buses) when the traveller has changed an option.

**15. Rank by perceived travel time, not by minutes alone.**
Evidence: section 3.3. Strength: **strong** that walking, waiting and transfers weigh more; medium for the exact numbers, which are mostly British.
Screen: start with walking at 1.7, waiting at 1.8, and each transfer at about 5 minutes in town and more for trains. Label the choices: "più veloce" (fastest), "meno cambi" (fewest transfers), "meno a piedi" (least walking).

**16. Show the risk of each transfer, and offer the safer journey.**
Evidence: 13 against 39 minutes (MVA 1987), a minute of late arrival counts about 4 times as much as a minute in the vehicle, SBB reviews. Strength: **medium**.
Screen: "Cambio stretto: 4 min" (tight connection) in the results row, and the next connection if this one is missed ("dopo questo: 10:42", that is, after this one).

**17. A results row holds six facts and no more.**
Evidence: Rejseplan complaints about clutter and large cards; no study on the right set. Strength: **weak**.
Screen: departure and arrival times, duration, lines in order, transfers, walking minutes, status (real-time, late, tight). Crowding and price only if known. At least four rows without scrolling at the default text size.

**18. The traveller can switch to an alternative departure without leaving the journey detail.**
Evidence: Google, Transit, DB. Strength: **medium** (three leading apps, no study).
Screen: tap the leg, choose a later departure, and the app recalculates the rest.

**19. Show uncertainty in words and ranges first, in charts later.**
Evidence: Kay (doubts about using charts while walking), Fernandes. Strength: **medium**.
Screen: "tra 6 e 9 min" (in 6 to 9 minutes) when the prediction is weak; one number when the vehicle is near and the data is fresh.

**20. Send few alerts, each one once, and only about what the traveller is doing or has chosen.**
Evidence: Rejseplan, Trenitalia, Transit hours. Strength: **medium**.
Screen: a choice of alert types (canceled, delay over N minutes, platform) and hours. An update to an event replaces its notification instead of adding another. All alerts are in one language.

**21. Live guidance starts and stops only when the traveller says so.**
Evidence: 4 Citymapper reviews in autumn 2026 about journeys or Live Activities that start on their own or do not stop; Apple's guidance (at most eight hours, end at once) [E, [HIG](https://developer.apple.com/design/human-interface-guidelines/live-activities)]. Strength: **medium**.
Screen: an "Avvia" (start) button, a clear "Termina" (end) in the app, and an automatic end on arrival.

**22. Results appear at once, then improve.**
Evidence: slowness is a complaint in every low-rated app we read; Nielsen's limits; Apple "Show something as soon as possible". Strength: **medium** (that speed matters is certain, the thresholds are conventions).
Screen: respond to a touch within 0.1 s. Show departures within 1 s, from saved data with its age if needed. Over 1 s, show what is loading and leave the rest usable. Never cover the times while loading.

**23. Offline, the app shows the last known data and says so.**
Evidence: Transit, Citymapper; four reviews about tunnels. Strength: **medium** for saved journeys, weak for a full offline planner.
Screen: the open journey and the favourite stops are saved. The banner reads "Sei offline: orari salvati alle 9:12" (you are offline: times saved at 9:12). A slow network counts as offline after a few seconds.

**24. Accessible from the first release, as a condition for publishing.**
Evidence: section 1.l, WCAG, Apple. Strength: **strong**.
Screen: every row is one VoiceOver element with a full sentence; the focus does not move when times refresh; everything on the map is also in the list; text up to 200%; touch targets of 44 points; lines have a name and a shape as well as a colour; dark mode and high contrast. Declare this support in the App Store.

**25. Shared vehicles are a map layer that is off by default, one tap away from the operator's app.**
Evidence: Transit, GBFS. Strength: **weak** (one app, no user study).
Screen: vehicles only at close zoom levels; in the plan, "Apri in ..." (open in ...) with the exact vehicle; if the link is missing, the store page.

### 4.2 Do not do this

| Do not | Evidence |
|---|---|
| Open the journey detail on a map | SBB, 30 of 250 reviews. Strong |
| Put adverts, offers, rating requests or full-screen interruptions between the traveller and the time | Moovit 49% of low-rated reviews; two DB reviews about rating requests. Strong |
| Put basic departures behind a paywall | Transit, about 6 of 30. Medium |
| Ask for an account to see departures or plan | Atac and Trenitalia logins. Medium |
| Use only colour to show delays, real-time status or the line | WCAG, 8% of men, Moovit. Strong |
| Repeat the same notification, or offer "all or nothing" | Rejseplan, Trenitalia. Medium |
| Reset the origin, the options or the chosen view | Rejseplan, SBB. Medium |
| Read walking speed from Health without telling the traveller | One SBB review. Weak, but easy to avoid |
| Stack sheets on sheets | NN/g, Apple. Medium |
| Hide stops in numbered bubbles as the only answer to density | NN/g against, Apple in favour of merging pins that overlap. Contradictory: test it. Better to show fewer stops, important ones first [I] |
| Quote "400 ms" or a "thumb zone" as proof | Sections 3.5 and 3.6 |
| Replace a familiar workflow with a redesign and no way back | Four national or city apps in 2026. Medium |

### 4.3 What to build first

| Order | Feature | Why |
|---|---|---|
| 1 | Nearby departures and stop page, with real-time indicator, age of data, canceled trips, platform | Most frequent question, strongest evidence |
| 2 | Search across all operators with recents | "All in one" is what people praise in Trenìt!, Transit and Citymapper |
| 3 | Plan with departure and arrival time, ranking by perceived travel time, tight connection warning | Section 3.3 |
| 4 | Journey detail as a list, where the traveller can choose a later departure | SBB lesson |
| 5 | Accessibility and performance budget | Conditions, not features. Hard to add later |
| 6 | Home, Work and favourite stop | Small cost, medium evidence |
| 7 | Saved journey and last departures offline | Few requests, but it also hides a slow network |
| 8 | "Report a wrong time" | Gooze 2013: reporting reduces the damage of errors |

### 4.4 What the evidence does not support, for now

- **Favourite lines, folders, custom icons**: nobody asked. Lines make sense with alerts.
- **Probability charts**: good in experiments, never tested in the street.
- **Full offline planner**: 4 requests in about 1,400 reviews.
- **Crowding**: it changes choices (Kapatsila 2025), but only if the data exists and is correct. A Swiss reviewer says that the SBB figures are always too low. Leave room for it, do not promise it.
- **Moving vehicles on the general map**: we found no evidence of a benefit. On the selected line, yes.
- **Tickets**: the largest source of anger in all the Italian apps. Not selling them is an advantage.
- **Destination prediction, social features, journey statistics**: only company statements.
- **Live guidance**: useful according to the companies that offer it, but we read no study. Build it after the basics, following rule 21.

### 4.5 Questions to test with real people

1. Which first screen: a half-height list with the map, or a full list with a map button?
2. At a large station, group by line and direction, or sort by time?
3. "4 min" alone or "4 min, 10:10"?
4. How do people read "tra 6 e 9 min"?
5. Which wording is clear in Italian for timetable data: "da orario", "previsto", "programmato"?

Five to eight people per round find the big problems [I]; for quantitative results use the beta version with a survey.

---

## 5. Limits of this research

- **The apps were not opened.** Result rows, map zoom levels, icons and tap counts come from help pages, which can be old or incomplete. Flows b and f are the least covered. An hour with Transit, Citymapper, SBB and Trenìt! on a phone would fill the gap.
- **Reviews are biased**: angry people write more, and recent weeks weigh more (strikes, updates, December). Do not compare percentages between apps: periods and samples differ. Keyword patterns miss some cases and produce false matches; the counts are estimates, with an error of a few reviews each way. One person did the reading, with no second check.
- Most reviews were read only in their first lines. Translations from German, Danish and French are ours.
- The Apple feeds returned empty pages at times. Transit has only 50 reviews from one week, too few for conclusions. MATO (Torino) returned nothing.
- **Google Play, Reddit and AppleVis are missing.** The experience of blind travellers rests on a dozen reviews and three small studies.
- **Papers**: we read parts of the full text for Kay, Ferris, Brakewood 2014, Azenkot, StopInfo, Burigat, Wardman 2013 and Wardman and Hine; only the abstract for the others, and for Birch only a search extract. Bibliographic data was checked on Crossref, Semantic Scholar or the page of the paper.
- **Place and age**: the waiting studies come from Seattle and Tampa, 2009 to 2013. The transfer costs come from Britain, some from the 1970s and 1980s. We found nothing that is both Italian and peer reviewed.
- Seattle samples are young and male (Ferris: 70% men).
- Company figures (Moovit, Rejseplan, Transit) have no published method.
- Not studied, though on the list of candidates: Roma Mobilità, MATO, WienMobil, Fahrplan CH, Bus Torino, MooneyGo.
- About 80 requests were made to Apple's public services. This document contains no reviewer names.
