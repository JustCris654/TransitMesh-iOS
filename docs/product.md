# Product: screens and flows

This document describes what the app does, screen by screen, and why. "R n" refers to a design rule in [similar-apps-and-ux.md](research/similar-apps-and-ux.md) (section 4.1). [architecture.md](architecture.md) describes how the app is built.

## Product promise

**One search for all public transport in Italy, and the departures near you without a tap.** No adverts, no account, no tickets. The reviews of the Italian apps show that this market position is open: those apps fail on adverts, slowness, tickets and logins.

Three qualities come before any feature:

1. **Fast.** Something useful is on the screen at once, from the phone if the network is slow.
2. **Honest.** Every time shows whether it is real-time or scheduled, and how old it is. A failure never looks like "no service".
3. **Usable by everyone.** Support for VoiceOver, large text and contrast is a condition for releasing a screen, not a later task.

## App structure

The map is always present, and a single panel holds everything else.

| Layout | Panel |
| --- | --- |
| iPhone in portrait | Sheet at the bottom with three heights: low (search field only), half (a third on a trip page), full |
| iPhone in landscape, iPad | Floating column on the left, over the map |

- There is one panel and one navigation path. Every page opens inside the panel, and "back" always returns to the previous page. The edge swipe always works too. Only the options and the time of a search open on top, as a second sheet that closes once the traveller has chosen. On an iPad the time opens in a popover next to its button.
- **A look of our own on system components** (decision of the project owner, 29 December 2026, in place of the native look chosen earlier that month): the rows and pages about a line have a tint of its colour, and everything else is neutral. Sheets, bars, menus and controls are those of iOS and follow Apple's Human Interface Guidelines. [design.md](design.md) contains the rules.
- Pages for reading (journey) open at full height. Pages about a location on the map (stop, shared vehicle) open at half height. A trip opens at a third of the screen, wherever it was opened from, and the map above shows its whole route from the first stop to the last. The app remembers the height that the traveller chose for the journey (R 2).
- Rotating the phone preserves the page, the scroll position and the map area.

## Screens

### 1. Home: "Vicino a te"

```
        map, with the stops around
┌──────────────────────────────────┐
│  ( Dove vuoi andare?       ) (⚙) │
│  [Casa] [+ Lavoro] [★ Mestre FS] │
│                                  │
│  Mestre Centro          120 m    │
│  T1  → Venezia     ◉ 4 min 10:23 │
│  4L  → Venezia       9 min 10:28 │
│  Corso del Popolo       240 m    │
│  15  → Aeroporto   ◉ 6 min 10:25 │
└──────────────────────────────────┘
```

- The home page answers "what leaves near me" with **0 taps** (R 1). It lists places by distance. A place is the group of stops that a traveller sees as one. Under each place there is one row per line and direction with its next departure, and real-time departures are marked. A line and direction already listed at a nearer place is not repeated.
- The chips are Casa (home), Lavoro (work), the favourites and, at the end, "Modifica" (edit), which opens the page for reordering and removing them. Tapping Casa or Lavoro when it is not set opens the search for it.
- The list starts with eight places, loads all their departures in one request, and offers "Mostra altre fermate" (show more stops). Each place shows the six directions that leave first, in line order, and "Tutte le partenze" (all departures) opens its page. A large station has fifty directions, and the stop on the other side of the road would be lost below them. Directions that are not shown do not count as listed, so a stop a little further away still shows them. The nearest place stays in the list even without departures, with a note that it has none.
- The list follows the traveller each time it refreshes, every 30 s. It refreshes earlier only after the traveller has moved 250 m, and at most every 10 s. Walking therefore causes no extra requests, and no row moves between refreshes. Distances are measured from the traveller's current position. While updates fail, the list still follows the traveller, because the stops are stored on the phone. Newly listed stops have no departures until a response arrives.
- When the app returns to the foreground after a minute or more, the traveller may be somewhere else. The list then hides its distances, which would be wrong, and updates as soon as it has a new position. If that takes more than a second, a row explains that the stops are those of the previous position.
- If there are no stops within 1 km, the list shows the three nearest places within 5 km. If there are none there either, it offers the search. When the server is running without the stops of some operators, a note next to these messages explains that stops are missing, because the nearest one could belong to such an operator. Other lists do not show this note, because the missing operators may serve another region.
- If the traveller allows only their approximate location, the list shows no distances, because they could be wrong by kilometres, and offers a button to allow the precise location.
- If location access is denied or has not been requested yet, the page shows the favourites with their next departures, the recents and one button, "Mostra le partenze vicino a te" (show departures near you), with a reason in one sentence. At launch, the favourites show their last known departures, with their age, until the new ones arrive. Everything else works without the location (R 13). The app never asks for it at launch.
- When the traveller moves the map away, the list keeps the places near them. A button over the map, "Cerca in questa zona" (search this area), lists the places in the visible area, from its centre outwards and without distances. A row at the top of the list returns to the places nearby.
- When a list is shown again, or the favourites have changed, it starts with the departures that are already on the phone. The new departures replace them. If none arrive, the old ones stay with their age.
- On opening, the map and the saved stops come first, from the phone, then the location, then the departures. No step waits for a later one.

### 2. Map

- The map has one marker per place, not one per platform. Zoomed out, it shows only the most important places: rail first, then those with the most lines. Closer in, it shows all places as dots, and at street level as icons with a name. It does not use numbered clusters: they hide the answer, and the sources disagree on whether they help (section 4.2 of the research). The zoom levels and the number of markers are in the architecture document.
- The map opens where the traveller left it, so it is never empty. After more than an hour away the traveller is somewhere else, so the map moves to their current position, as the list does. It does the same when the app returns to the foreground after more than an hour in the background, as soon as no page is open. At launch, the same limit applies to the open pages: after more than an hour the app does not restore them. If one of them is a journey, it still restores them from an hour before the departure of the journey until an hour after its arrival. A traveller on a train ride of three hours still needs that page, but a journey for next week must not take the place of the home page until then.
- An open page moves the map by itself. When the last page closes, the map follows the traveller again if it did so before, because a map of half of Italy is of no use next to a list of nearby departures. If the traveller had moved the map, it does not follow them. This also holds across a relaunch, which the traveller often does not notice.
- Every marker reacts to a tap, with a target of 44 points. Below zoom 13 the only stops that react are rail stations, because the other dots are too close together.
- The layers are in a small menu below the location button: modes of transport (all on), real-time vehicles (off, because there is no evidence that they help on a general map) and shared vehicles (off, R 25). The app remembers them. They do not affect journeys, which have their own options. The button takes the accent colour while the layers differ from the default. A place disappears only when all its modes are hidden, and its icon does not change.
- **Real-time vehicles** appear from zoom 12 as an arrow in the colour of the line, and from zoom 14 as a badge with the mode and the line, where there is room. At a terminus twenty buses can stand at one point: a few have a badge, the others stay arrows, and each one can be tapped. A tap opens the trip, with the list scrolled to the vehicle. A vehicle without a trip instance (a trip on one service date) is at the depot or on its way there, and is not shown.
- A vehicle moves from one measured position to the next in the time that it actually took. It is therefore always about a minute late (two in Rome, where the positions are already old when they arrive), and the page shows the age of the position. A vehicle is never drawn ahead of the measurements: a bus that appears to be at the traveller's stop before it has arrived would be worse than one drawn late. After 3 minutes without a new position the vehicle fades, and after 5 it disappears.
- If a layer fails to load, a message over the map says so, with "Riprova" (retry). If only an update fails, the existing vehicles stay, and the message reads "non si aggiornano" (are not updating). A message also appears while a layer takes more than a second to load. An empty layer shows no message, whether the area has no vehicles, the traveller has hidden their modes, or the map is zoomed out too far: the map already shows that nothing is there. VoiceOver reads the number of vehicles with the map, and reports zero only on the basis of a fresh response. If stops are missing too, only that message appears.
- A long press or a right click on the map drops a pin and opens a small page with the nearest address, "Vai qui" (go here) and "Parti da qui" (leave from here). An address from the search has the same page.
- While a page is open, the map shows what belongs to it: the stop, the path of the trip with its vehicle, or the journey. The other stops fade.

### 3. Stop page

- The page has a title, the distance and a star for the favourites. "Vai qui" and "Parti da qui" are in a bar at the bottom, because above the departures they would take the space of two of them.
- The alerts in force take one row, which expands with a tap (R 20).
- The list shows the departures of **the whole place**: all its platforms and both sides of the road. It has two sort orders: **per linea** (by line: one row per line and direction with the next three times) and **per orario** (by time). Large stations open by time, the others by line. The app remembers the choice.
- One menu in the bar holds the sort order and the line filter. While a filter hides departures, a label above the list names the lines that are shown, next to a button that clears the filter. The filter stays until the traveller clears it, even when a selected line has no departures for a while. We tried coloured chips: a station has dozens of lines, and the chips took the space of a departure.
- The filter offers the lines that are already loaded. Per linea loads only the next three trip instances of each line, so switching to per orario sends another request. Until the response arrives, the list marks the point from which departures are missing.
- Each row has the line in its colour, "verso ..." (towards ...), "4 min" in large type and "10:23" in small type (R 6). Beyond 60 minutes it shows only the clock time. Real-time departures have a wave symbol and the delay in words ("+3 min", "in orario" for on time). Scheduled departures have a plain time without a symbol. Canceled departures stay in the list, struck through, with the word "Cancellata" (canceled) (R 7).
- The list refreshes every 30 s while it is visible, and at once when the traveller returns to it. Rows change in place, and the focus and the scroll position are preserved (R 24). Below the list is "Aggiornato 20 s fa" (updated 20 s ago). When an update fails, the old rows stay with their age. After 2 minutes the real-time marks disappear (R 5), but the time stays the last predicted one, with the label "era +3 min" (was +3 min). Going back to the scheduled time would hide a late departure that is still to come.
- If a new timetable no longer contains the stop, the page explains this and offers the search, because "no departures" would bring the traveller back tomorrow. The map keeps only the point where the stop was.
- A feed that does not respond is named above the list, and its last rows stay with their age, as when the whole update fails. A feed whose timetable no longer covers today is named below the list, next to the age of the data, on every page with rows. It is less prominent because the message returns every day until somebody renews the timetable, and it can concern very few travellers: at Milano Centrale it is only about a train to France.
- The page has the name and the location of its stop from the start, so the map, "Vai qui" and "Parti da qui" work before the server responds. A favourite opens with its last known departures and their age, even after a launch without a network.
- Around midnight the list contains the departures of two service days, because a night trip after midnight belongs to the previous service day. The backend merges them.

### 4. Trip page

The page lists all the stops of one trip instance with their predicted times, shows the stops already passed in grey, and opens at the traveller's stop. The wave symbol distinguishes real-time predictions from scheduled times, and a note at the top of the page appears when the whole trip instance has no real-time data. A trip can call at the same stop twice, so the call that the traveller tapped is marked. The page also shows the alerts of the line. A tap on a stop opens its page.

The vehicle is on the map, on the path of the trip, and in the list between the two stops where it is, with the age of its position. A tap on that row shows it on the map. The stops behind the vehicle are grey, and those ahead of it are not, even when the time of the next one has just passed: the position is always a little old. The clock decides only when the position is not known. Until the trip departs from its first stop, the vehicle is shown as approaching that stop, even if it stands a little beyond it. On a detour, or when the feed has no path, the vehicle is drawn where it was measured, and its row is above the stops.

### 5. Search

- One field searches everything: stops and stations, addresses and places of interest, and the traveller's position (R 10). Command-F puts the cursor in the search field of the current page. If the page has none, Command-F opens the search on top of it, and "back" returns to an open journey as it was. Before typing, the page shows Casa, Lavoro, the favourites and the recents (R 12).
- Each row has an icon and a word for the type, the name, the town and the distance (R 11). The name and the town are never truncated. Nearby results come first, and large stations come before small stops.
- Results appear from the second letter, 200 ms after the last keystroke. The old list stays until the new one arrives, and late responses are discarded.
- There are two sections with a title, "Fermate e stazioni" (stops and stations) and "Indirizzi e luoghi" (addresses and places), because the results come from two servers. Each response fills its own section, and a server that is slow or does not respond never moves the rows of the other section. The stops come first, unless the text looks like an address: a number after a word, or a street type at the start (via, piazza, corso, calle, ...). Each section shows at most 5 rows, then "Mostra altri" (show more). A section without results is omitted when the other one has some. A section that failed shows the failure and offers "Riprova".
- "Nearby" means near the traveller. Without a position, it means near the centre of the map, but only while the map shows less than 100 km. Addresses are limited to the area where the backend has timetables.
- Tapping a result selects it, with no confirmation on a map. "Scegli sulla mappa" (choose on the map) is an optional row: the map moves under a pin, and the page shows the nearest address. While the map is moving nothing can be chosen, because the last address belongs to another point.
- From the home page, a result opens the journeys from the traveller's position. A small button on the row opens the page of the stop or address instead.
- The search for Casa, for Lavoro, and for the origin or destination of an open journey is a page of its own, with the same field and the same list. It does not offer the point that is already chosen at the other end of the journey.

### 6. Journeys

```
│ ● La mia posizione            ⇅  │
│ ○ Roma Termini                   │
│ [Parti ora ▾]  [Opzioni]         │
│ 10:21 → 14:35     4 h 14    più veloce
│ 🚶3  15  🚶2  RV  FR              │
│ 2 cambi · 9 min a piedi · ◉ +2   │
```

- The search starts by itself when both the origin and the destination are known, and again only when an input changes. Returning to the page never repeats the search and never moves the list. Results older than 2 minutes offer "Aggiorna" (update), which refreshes the whole list, including the journeys added with "Prima" (earlier) and "Dopo" (later).
- **Choosing a stop or a station means choosing all of it**: the journey can start or end at any of its platforms and piers, without a walk. The journey then begins or ends with the ride, and "too late" is measured from the departure of that ride. An address, a point on the map, a shared vehicle and the traveller's position are single points, and the walk is part of the journey. The stop where a search during a journey starts is also a single point: the traveller stands at that pier, and the one across the bridge can be five minutes away.
- The time is visible: "Parti ora" (leave now), "Parti alle" (leave at), "Arriva entro" (arrive by). The other settings are behind **Opzioni** (options): the traveller's own vehicle, modes to avoid, maximum number of transfers, maximum walk, walking speed, shared vehicles. The button shows what is active: "Opzioni: senza bus" (options: no buses) (R 14). The app remembers the options, but not the time.
- Each row has six facts: times, duration, sequence of lines, transfers, minutes on foot, and status (real-time, late, tight connection) (R 17). A full panel shows at least four rows. A long sequence continues on a second line, and nothing is truncated.
- Journeys are sorted by time, as in a timetable, with labels that help to choose: "più veloce" (fastest), "meno cambi" (fewest transfers), "meno a piedi" (least walking) (R 15). The map first shows the journey that feels shortest. For this, a minute of walking counts 1.7 times, a minute of waiting 1.8 times, and a transfer adds 5 minutes, or 13 between two trains. A tight connection adds another 26 minutes. A swipe action on another row shows that journey, and a small map symbol marks the row of the journey on the map.
- A journey that can no longer be started stays in its position, in grey, with "Troppo tardi" (too late), so that the traveller sees what they missed. When none of the vehicles in the list can be caught any more, a message in the list explains this and offers "Parti ora", or "Aggiorna" if the search already starts from now.
- In a search with a latest arrival time, "Dopo" continues with journeys that arrive after it. Each of them has a label ("Arrivi dopo le 10:00", you arrive after 10:00), is never the "più veloce", and is never the journey that the map shows first. The journey page shows it too, because an alternative departure taken there can push the arrival past that time.
- **The traveller's own vehicle** ("Il tuo mezzo", at the top of the options) is a bicycle, a kick scooter or a car, one at a time. A bicycle or a kick scooter can be used for the whole journey, or parked near a stop. A car can only be parked near a stop, because nobody opens a public transport app to drive all the way. A bicycle can also be taken on board, on rides that accept bicycles according to the timetable. The row shows this ("con la tua bici a bordo", with your bicycle on board), because it is a different journey from one that leaves the bicycle at the station, even when both use the same trains. All the uses that the server supports are on by default, and those that it does not support are not shown. The longest ride to the stop has its own limit, like the walk. The ride home from the parking place has no limit, because its length is not a choice. The wording is always "la tua bici" (your bicycle) and "bici condivisa" (shared bicycle), in the options button and in the journey rows too, because both have the same symbol.
- **The vehicle stays where it was parked**, and the journey home needs it. If the traveller switches on "Ricorda che la bici è qui" (remember that the bicycle is here) in the morning journey, every search from then on shows a row above the results: "La tua bici è a Bici Park Mestre, dalle 08:12" (your bicycle is at Bici Park Mestre, since 08:12). This row, and the same information in the options, appears even when the search is not set to use the vehicle and when the server cannot be reached, because a traveller who looks for it may be in a garage without a signal.
  - Journeys back to where the traveller came from, or to Casa, go to the vehicle and continue with it. "È con me" (I have it with me) undoes this.
  - Journeys to any other destination leave the vehicle where it is and offer "Passa a prenderla" (pick it up on the way): a traveller who goes to lunch with the car at a park and ride does not want half a list that leads back to it.
  - When the journeys should pick up the vehicle and none in the list does, a row above them points this out, until "Dopo" loads one that does.
  - From the second day after parking, the row includes the date.
  - The switch can be turned on before leaving. Until the vehicle is there, it counts as being with the traveller, both for the searches and in the options, which say "La tua bici sarà a Bici Park Mestre" (your bicycle will be at Bici Park Mestre).
  - "È con me" applies to one vehicle: if another one is parked, its location is kept.
- A search during a journey continues with the vehicle that the journey still has: the bicycle on board, or the parked vehicle that the traveller is heading for. When the vehicle is at the station behind the traveller, or stayed at home, the search excludes it. The page then shows "La tua bici non è con te" (your bicycle is not with you), or where it is, if the app knows. Nobody goes back for a car that they have just parked.
- A traveller who only walks, or uses only a shared vehicle or their own, can leave at any time. When the departure time in the response has passed, the row shows the times for leaving now.
- "Prima" at the top and "Dopo" at the bottom add journeys without removing the others. The list shows only the part of the day for which it is complete. With the traveller's own vehicle, the results can include trains that accept a bicycle and leave hours after the fifth metro departure. They stay hidden until "Dopo" extends the list to that time. After "Prima", the journey that was first stays in view, with the earlier ones above it.
- If nothing is found, the page gives the reason and what to try, with one tap each: next departures, longer walk, all modes. It shows how far the search went, and after two minutes it searches again by itself. If that search fails, the failure replaces the message. A search by arrival time does not continue into the past: when no departure from now on arrives in time, the page explains this and offers "Parti ora". A network failure has a different message and "Riprova".
- If no operator near the origin, or none near the destination, has a timetable for the chosen day, the page does not claim that there are no journeys. It shows the last day with a timetable, and one tap moves the search to that day at the same time. If an operator near the origin or destination has a timetable today but none for the chosen day, a row above the list names it, with the last day of its timetable, and one tap moves the search to that day. Without this row, a list in which trains replace the metro would look complete. At the first and last day with timetables, "Prima" and "Dopo" end without a failure.
- If the only journey is a walk of more than a kilometre, the list reports that no public transport was found and that some trips may be missing. At night this can be correct, but in the last days of a timetable there are often hardly any trips left, and the server does not report it.
- Without the traveller's position, the page gives the reason and offers another origin. Location access may be denied or not requested yet, or no position was found in ten seconds. In the last case the app keeps looking by itself.
- Indoors the app accepts a last position of up to ten minutes ago, and the page shows its age. An approximate position is valid for half an hour, because iOS measures it only a few times per hour. When a list is updated, the position that found it stays valid whatever its age, so that a traveller underground never loses the journeys that they are reading.

#### Round trips

With both ends chosen, "Aggiungi ritorno" opens a duration picker. The minimum stay starts at 2 h 30 min, in five-minute steps. It belongs to this search, like the departure time. "Arriva entro" applies to arrival at the destination. "Solo andata" removes the return and keeps both ends, time and options.

Each result shows the two journey bars and the time at the destination between them. The last walk out and the first walk back are outside that time. A traveller who arrives at 17:30 and needs 2 h 30 min can leave the gym at 20:00. A 20:03 bus five minutes away is too early. The list keeps the planner's order for the complete trip. A return after midnight shows its day. The page distinguishes an unavailable timetable, no outbound journey and no compatible return.

The detail shows both journeys. "Altri ritorni" changes only the way back. A vehicle taken along comes home, including from the parking place chosen on the way out. A vehicle already parked away from the origin stays there during a round trip.

During live guidance, a late arrival can rule out a return. The page explains the change and looks for a new way home. An earlier return becomes available again if the vehicle makes up the delay. The stay begins when the guide sees the traveller arrive. The usual end of guidance stops location updates during the visit. The traveller can open the return from the home page even after a relaunch, and start its own guidance when the minimum stay has elapsed.

### 7. Journey detail

- **The page opens as a list**, at full height (R 2, the lesson from the SBB app) or at the height that the traveller chose for the last journey. One tap on a leg lowers the panel and shows that leg on the map. One tap returns the list to the row where it was.
- Anything that threatens the journey is below the summary, in words and with what the traveller can do about it: a canceled ride, a missed connection, a new platform. The bar shows why a journey is no longer possible, wherever the list is scrolled. When a vehicle that has already left will skip the stop where the traveller gets off, only they know whether they are on board. In addition to the departures from the boarding stop, which is now behind them, the page therefore offers a search from where they are.
- A vertical line connects the legs, in their colours. Each ride shows the line, "verso ...", departure and arrival with their real-time status, the operator, and the number of stops. The number includes the stop where the traveller gets off, as people count them, and a tap lists the stops before it. If the traveller chose a stop as origin or destination, the journey begins or ends with the row of the ride, which names the platform: the name of the place is not repeated, and a walk of 0 metres is never shown. Each transfer shows the minutes available, how many of them are walking, and a warning in words when the connection is tight: "Cambio stretto: 4 min" (tight connection), "Dopo questo, con lo stesso operatore: 10:42" (after this one, with the same operator) (R 16).
- When a vehicle left at about the time when the traveller reached its stop, or when its departure time is unknown, only the traveller knows whether they are on board. This also applies to the first ride. The page asks, and covers both cases: the arrival for a traveller on board, and the next departure and a search from that stop for one who is not. After a quarter of an hour they know, and the question disappears.
- Walks show minutes and distance, appear on the map with a tap, and have directions in words. A walk of less than 100 metres, or one on which there is nothing to do, has no directions to open.
- "Altre partenze" (alternative departures) of each ride (R 18) lists the ones that keep the connections first, then the first one that does not, with the arrival that results from it.
  - **They are only those of the same operator**, because the backend searches no further, and a label states this. After the 18:34 Italo there is a Frecciarossa at 19:14, and "nothing until tomorrow" would keep somebody from their journey. For this reason a search across all operators is always below them, and a missed connection that costs more than half an hour shows no arrival.
  - Below a canceled ride, the search comes even before the next departure of the operator if that one arrives more than half an hour later.
  - The page reports that there are no alternative departures only when the server has confirmed it.
  - After a ride that cannot be taken, no later ride offers alternative departures, because they depend on what the traveller takes instead.
  - An alternative departure that keeps the connections replaces the ride, here and in the list of journeys. One that breaks them opens the search for the rest of the journey, from that stop, or from the origin if the traveller has not left yet.
- An alternative departure is offered as long as the traveller can reach its stop in time. One from a nearer pier can leave before they would reach the current pier, and one from a farther pier can be too early for them. The row shows whether it is real-time, as for any departure, and it stays real-time when it is taken.
  - It can leave from another pier or from the other side of the road. The row then names that stop ("da P.le Roma "C"", or "da un'altra fermata", from another stop, when both have the same name).
  - A traveller who takes it gets the walk to that stop, on the map too. The walk begins at the origin if they have not left yet. A traveller who should already be at the old stop, or is walking there, continues from it, and the walk names the stop where it starts ("da F.te Nove "A"").
  - For a train the other stop is only another platform, and the row does not mention it.
  - With the bicycle on board, a departure from another station has "Cerca" (search) instead of "Prendi" (take), because the search knows the way there by bicycle.
- **A clock time on another day has its day next to it** ("domani 09:05", tomorrow 09:05), because the last departures of an evening are followed by those of the next morning. The same applies to a ride after midnight, to the first stop on a new day among the stops of a ride and on the trip page, to the departure after a tight connection, and to the shared text.
- A shared vehicle shows its operator, type, range, price, and "Apri in ..." (open in ...) with the link of the vehicle, or the website of the operator. On the street there is no stop to name: the start of the ride has the name of the vehicle ("Monopattino condiviso", shared kick scooter) and the end is "Lascia il mezzo" (leave the vehicle).
- The traveller's own vehicle shows the ride with its minutes and metres, how many of the minutes are for parking, and where the vehicle has to be pushed. The directions, which are like those of a walk, also show where to push it. A car has no directions, and its time does not include traffic, which the app states wherever it shows that time. "Apri in Mappe" (open in Maps) navigates to the parking place.
- "Bici ammessa" (bicycles allowed) appears below a ride that accepts bicycles according to the timetable, if the traveller has chosen the bicycle, and on every trip page. When the timetable excludes bicycles, or has no information about them, the page shows nothing, because the data do not distinguish the two (decision of the project owner, December 2026: missing information counts as a no). When the traveller takes the bicycle along, the walks show that they are pushing it.
- The parking place has a row of its own: its name or type, whether it is covered, guarded or paid, its total number of spaces, and its opening hours. What is not known is omitted, because "not known" is not a no. Where no parking place is known, the row is the stop itself, with "Nessun parcheggio bici noto: cerca dove legarla" (no known bicycle parking: find somewhere to lock it). Below it is what the app remembers: the switch at the place where the vehicle is parked, and "Ho ripreso la bici" (I have picked up the bicycle) at the place where it is picked up.
- The alerts of the legs are at the top, once each. A journey can be shared as text, without the traveller's position. The text gives the clock time of the data and not its age, because it is read later.
- The map shows the vehicles of all rides that have not ended, including one that is still on its way to the traveller's stop. Each ride shows the next stop of its vehicle and the age of the position. Until the vehicle has left the traveller's stop, the ride shows only that the vehicle has not passed there yet: a circular line ends where it starts, and a next stop after the traveller's would suggest that the bus is gone. When the departure time has passed and no new response arrives, nobody knows whether the vehicle has left, and the ride shows only that it is on the map.
- The page refreshes while it is open. "Avvia" (start), in the bar at the bottom, starts live guidance.

### 8. Shared vehicles

The layer appears from street zoom. Its markers are dark on light, whereas those of the stops are light on dark. A marker shows the type of vehicle, and how many there are if it is a station or more than one vehicle. Vehicles closer together than the size of a finger share one marker, which opens the list of its vehicles, so that a tap can always reach each of them.

Both pages show the operator, the nearest address and the age of the data, which is that of the operator's data, not of our request. The page of a vehicle also shows its type, its range, and its price in the operator's own wording. The page of a station also shows the number of vehicles by type and the free docks. There are two buttons: one plans a journey there, the other opens the operator (the link of the vehicle, or else the website). If somebody has taken the vehicle, the page reports that it is gone.

### 9. Settings and information

The page contains the options of the journeys, a button that clears the recents, a developer section with the address of the server and the recordings of live guidance (off, see section 10), and the **data sources**: every feed and every operator of shared vehicles with its licence, OpenStreetMap, and the map. The attributions that must be on the map are on the map.

### 10. Live guidance

```
│ ‹  Scendi a VENEZIA      Termina │
│    tra 5 fermate                 │
│ A bordo del bus 4L               │
│ Scendi a VENEZIA               ▣ │
│ tra 5 fermate                    │
│ Arrivo alla fermata alle 17:11   │
│                                  │
│ 🚶 Sono sceso                    │
│                                  │
│ ○ Corso del Popolo         16:58 │
│ ▣ Sei qui                        │
│ ○ San Giuliano             17:03 │
```

Live guidance accompanies the traveller through one journey, with the phone in the hand or in the pocket. In the hand, it is read while walking: one instruction at a time, in large type with its number, and below it only what helps to follow it. In the pocket, it is audible, and only when there is something to do.

- **"Avvia"** is on the journey page from an hour before departure until arrival. Earlier than that, the bar shows when it becomes available. A journey with a shared vehicle or with the traveller's own vehicle, or one that is no longer possible, has no "Avvia".
- The first time, the app explains what it does before the system asks: "Ti avviso anche con il telefono in tasca" (I will alert you even with the phone in your pocket). The two iOS permission requests follow, for location and for notifications. Live guidance needs the precise location. If the traveller refuses, or allows only the approximate location, it does not start and shows what is missing, because an alert to get off that is wrong by kilometres is worse than none. Without notifications it starts, and a row shows "Ti avviso solo con l'app aperta" (I will alert you only with the app open). iOS then shows no alerts at all, so the live guidance page comes to the front by itself, over any other page. It also does so when the traveller returns from another app, if an alert came in the meantime and is still valid.
- **The app measures the position from "Avvia" to the end, even with the screen off.** iOS shows its location arrow for the whole time. Without live guidance, the app measures the position only while it is in the foreground.
- **The page** opens at half height, over the map. It leads the traveller through the stages of a journey: when to leave, each turn on foot, the wait at the stop with the vehicle and where to get off, the remaining stops, getting off, the walk or transfer after it, and the arrival. When the traveller must act at once, to leave or to get off, the text is larger, has a bell, and is brought into view: a low panel rises. The title of the bar is a short form of the instruction, so that a low panel still shows it.
- **The map shows what matters now**, in the part that the panel leaves free.
  - Before leaving: the walk to the first stop.
  - On foot: the way ahead, seen from behind and above the traveller. The map is tilted and turns so that the route goes up, and the traveller is in its lower part, which leaves the room for what comes next. It turns with the route and not with the compass, so it stays still while the traveller turns the phone or stands still. Only close to a corner it can already turn to the next street, and off the route a poor signal can turn it now and then. The gestures that zoom change the distance, which then stays until the end of the walk. A zoom after the traveller has moved the map away does not count.
  - On foot with "Reduce motion": a flat map with north at the top, as in all the other stages. It shows the whole walk if it is up to 250 metres, with the stop where it ends. On a longer walk, the map follows the traveller, close enough to read the name of an alley. On a short walk it does so too once the traveller, or a new route, leaves the visible area.
  - At the stop: the stop, and the approaching vehicle once it is within five kilometres.
  - On board: the rest of the ride, up to where the traveller gets off, even if the train continues as another ride before that. With the alert to get off, also the walk after it.
  - When the journey cannot continue as it is, because nothing replaces a missed ride, the traveller passed their stop or got off too early, or the vehicle left its route: the traveller's position. The same applies before leaving, when a later part of the journey is no longer possible.
  - The vehicle of the current or next ride is shown as on the journey page.
- If the traveller moves the map, it stays under their control until the next stage. Nothing takes it back earlier, neither a new route to the same place nor an approaching vehicle. As long as they do not move it, the map zooms in as the vehicle approaches and at each stop.
- **The traveller is always right.** Below the instruction are the corrections that make sense at that moment, in the traveller's words: "Sono alla fermata" (I am at the stop), "Sono a bordo" (I am on board), "Sono sceso" (I have got off). "Sono alla fermata" appears only when the app might not see the arrival by itself: without a usable position for 20 seconds, with a position error of more than 30 metres, or when the traveller has been standing near the stop for most of a minute and the arrival was not recognised. For a minute after each correction, "Annulla" (undo) takes it back. It undoes only the correction, not what the server has reported about the rides in the meantime. If the system terminated the app during that minute, "Annulla" is no longer available, but the other corrections remain.
- After a pause of more than 20 seconds, for example because the app was not running, live guidance locates the traveller on the journey again. If two positions are equally likely, it asks "Dove sei adesso?" (where are you now?) and lists the options.
- A time that comes only from the timetable is never worded as if somebody had seen the vehicle: once it has passed, the vehicle "doveva passare alle 16:35" (was due at 16:35) and is not "in arrivo" (arriving). When live guidance is limited, a row on the page gives the reason: no signal, an uncertain position, old times with their age.
- **On board, the remaining stops** are listed below the instruction, on the same line as on a trip page: the stop that the vehicle has left, "Sei qui" (you are here), and the stops to come, with their times shown as everywhere in the app. The last one is where the traveller gets off: a full dot, in bold, with "La tua fermata" (your stop). "Secondo l'orario sei qui" (according to the timetable you are here) appears when no signal confirms the position. A long ride shows the next three stops and "altre 9 fermate" (9 more stops), which opens the others.
- A ride that is canceled or missed is named, together with the one that replaces it.
- **Switching to another journey** is one choice on the page, without a search:
  - When the journey does not continue as planned (nothing replaces a ride, a later ride is canceled or can no longer be caught, the traveller missed their stop), the app looks for other journeys by itself, from the traveller's position or from the next stop of the vehicle that they are in. Up to three appear directly below the corrections, above everything that is only for information, under "Scegli come proseguire:" (choose how to continue). The page scrolls to them by itself.
  - **The app never sends anybody off on a journey that can no longer be completed.** Before the traveller leaves, the page shows "Serve un altro percorso" (another route is needed) and the reason, even when their first bus runs and only the train after it does not. "Parti ora" is neither sounded nor shown, unless they can catch the train after all, because it runs again or the bus is no longer late. If only one of two rides that could no longer be caught becomes possible again, no alert announces that the problem is solved: the choice stays, with the remaining reason.
  - After a ride that was missed or canceled, or when the traveller got off somewhere else, the journey may still continue as planned while another one is at least five minutes faster. That journey is lower on the page, under "Arrivi prima così:" (this way you arrive earlier), with "17 min prima" (17 min earlier), and it is never announced by an alert. One line of the instruction mentions it, because the rows are below the edge of a panel at half height: "Puoi arrivare 17 min prima con un altro viaggio." (you can arrive 17 min earlier with another journey).
  - The rows are those of the list of journeys, with the same times, the same delays and the same wording for a tight connection. The app repeats the search every minute and a half: a canceled journey disappears, and the others get current times. Until the response arrives, the old ones stay with their age. A journey that continues in the traveller's current vehicle begins with "Resta a bordo e scendi a VENEZIA" (stay on board and get off at VENEZIA), so that nobody gets off for it. None has a shared vehicle or the traveller's own vehicle, because live guidance does not support them.
  - **A tap asks for confirmation before it changes the journey**, and the question names the line, the time and the stop of the row that was tapped. The screen stays on while the traveller walks, so a single touch must not be enough, and a row can move at the moment of the tap. After "Segui questo viaggio" (follow this journey), the page, the map and the alerts are those of the new journey. "Annulla" restores the old one for a minute, and after that the page of the old journey offers "Avvia" again.
  - A journey that can no longer be caught disappears, even while its confirmation is open. When a repeated search returns the same journey, its row stays, and choosing it uses the current times. When the last journey disappears, the app searches again.
  - "Cerca altri viaggi" (search for other journeys), the search from the traveller's position, appears only when the app has nothing to offer: it found no journey, or cannot reach the server. The page shows which of the two applies, and without the server the app keeps trying. When the app has not searched by itself, for example because the vehicle is off its route, the traveller can use "Cerca da qui" (search from here).
- The current journey stays until the traveller starts another one, from the page of that journey or from here. Both ask first, because only one journey can be guided at a time.
- **Audible alerts**, with the screen locked, with another app in front or with this one:

  | When | Example |
  | --- | --- |
  | It is time to leave | Parti ora per il bus 4L |
  | The vehicle has left the previous stop | Il bus 4L sta arrivando |
  | The same, when only the timetable gives the time | Alle 16:58 è previsto il bus 4L |
  | Before the stop where the traveller gets off. If the last hop is short, also one stop earlier | Scendi alla prossima. Fermata VENEZIA. Poi cammina 414 m. |
  | The same without a signal, by the clock | Preparati a scendere. Dovrebbe essere la prossima: VENEZIA. Controlla il nome. |
  | The stop was passed, or is skipped | Hai passato la tua fermata. Il mezzo salta la tua fermata |
  | A ride is canceled, the ride before it will arrive too late for the connection, or a ride was missed and nothing replaces it | Il bus 4L delle 16:58 è soppresso. Il bus 4L salta la fermata |
  | A ride that was given up can be taken after all | Puoi prendere il bus 4L |
  | The vehicle leaves its route | Non sei più sul percorso previsto |

  The title alone is a complete instruction, because Siri can read it through the headphones. The important part is at its beginning, because the lock screen truncates it after about 35 letters. The body has room for several lines, with the name of the stop and whatever else helps: the time of the ride, the walk after it, the time for the transfer.

  There is one alert at a time, and it leaves the lock screen as soon as it is no longer true. If the bus is now due two minutes later, "Parti ora" disappears, and sounds again when it is time. While an alert is visible, its text follows the journey silently. If the traveller has cleared it, or has opened the live guidance page since, they have read it, and a change of wording does not bring it back. Turns and "Scendi qui" (get off here) are only haptic, for a traveller who has the page in front of them. A tap on an alert opens the page.
- **A Live Activity on the lock screen and in the Dynamic Island** shows a summary of the page, from "Avvia" to the end:

  ```
  │ 🚌  A bordo del bus 4L           │
  │     Scendi a VENEZIA             │
  │     tra 5 fermate          17:11 │
  │     Al cambio hai 6 min          │
  ```

  It is there to be looked at, and **never makes a sound**: the alerts announce everything that must be heard, with or without the Live Activity. While another app is open, the Dynamic Island shows the symbol and the minutes to the departure or the number of remaining stops. A long press on it shows the whole instruction. The clock time is next to the minutes, with "da orario" (scheduled) when only the timetable gives it. On foot, the Live Activity directs the traveller to the stop and shows the time of the ride, but no turns and no distances: they change every few seconds, and a turn without its distance sends people into the wrong street. Anybody near the phone can read it, so it never names the destination: "Vai a destinazione" (go to your destination). A tap opens the page.
- Two and a half minutes after the last update from the app, the Live Activity shows "La guida si è fermata" (live guidance has stopped) in place of every number. It disappears when live guidance ends, a minute after the arrival. If the traveller removes it or does not allow it, this journey has none, and the alerts continue. After eight hours it is gone.
- **When live guidance stops by itself**, because the traveller has swiped the app away or the phone has terminated it, they hear an alert within three minutes: "La guida si è fermata. Apri TransitMesh per continuare." (live guidance has stopped, open TransitMesh to continue).
- **The alerts use the standard notification sound.** The page explains that in silent mode only the vibration remains, and that a Focus silences the alerts. When iOS does not let them sound, or holds them for later, a row reports it.
- A change that the traveller did not make, such as a new departure time, stays on the page as the latest news, with its age, until the next step of the journey. A time in the news always matches the one in the instruction, and when it changes again the news counts as new. A change of the arrival time also counts as news, from three minutes on: that of the journey, or only that at the stop where the traveller gets off when the next ride waits long enough. Such a change never sounds an alert, and it is never based on the timetable alone.
- Live guidance continues until "Termina" (end), which asks for confirmation, or until a minute after the arrival, so that a mistaken "Sono sceso" can be taken back until then. It ends by itself half an hour after the arrival time. A tap on the map only closes the page: a button over the map and the first row of the home page bring it back.
- Live guidance survives a relaunch, and its page is then the first one. When it cannot continue, for example after an update of the app, the page reports it.
- **Recordings of live guidance** are for testing the app in the street. With "Registra i viaggi guidati" (record guided journeys) switched on in the settings, each live guidance session writes a file, from which it can be replayed when an alert came too late or not at all. The page of the recordings shows the date, the destination and the size of each one, and can share and delete them. The file contains the traveller's positions, so recording is off by default, and the file stays on the phone until the traveller shares it.
- While the live guidance page is in front, the screen stays on when the traveller walks, and all the time if notifications are refused, because a locked phone could not alert them.
- VoiceOver reads the instruction as one element. While the page is visible, it announces the turns and what the traveller must do now.

## States of every list

| State | What the traveller sees |
| --- | --- |
| Loading, nothing saved | Rows with their final shape, without text. After 1 s, what is being loaded |
| Loading, something saved | The saved rows with their age |
| Empty | The reason, in words, and what to do. Only when the backend reported it less than two minutes ago: when all the departures of an old response have left, nothing is known any more, and the list is loading or has failed |
| Failed | "Impossibile aggiornare" (cannot update), "Riprova", and the saved rows if there are any. The bar shows how old they are, because the list can be scrolled |
| Offline | The same with "Sei offline" (you are offline). Reloads by itself when the network returns |

## Number of taps

Checked at each release (R 3).

| Task | Taps |
| --- | --- |
| See what leaves near me | 0 |
| See the departures of a favourite stop | 1 |
| Go home | 1 |
| Go to a recently used place | 2 |
| Go to a new place | 2 and typing |
| Open a second journey, after reading the first | 2 (back, tap), with the list where it was |

## Build order

| Step | Content |
| --- | --- |
| Foundation | Map with places, stop page with today's calls, settings, data sources |
| First product | Home, complete stop page and trip page, search, journeys, journey detail, favourites and recents, shared vehicles, vehicles on the map |
| Later | Line page, alerts chosen by the traveller, widget |

## Out of scope, and why

- **Tickets, accounts, adverts, rating prompts**: the main causes of anger in the reviews.
- **Favourite lines**: they make sense together with alerts for lines.
- **Charts of uncertainty**: good in experiments, never tested by people who are walking.
- **Offline planning**: 4 requests in 1,394 reviews. Saved departures and the open journey are enough.
- **Platforms**: praised more than anything else in one Italian app, but almost none of our feeds have them. If they become available, they get a place in every row (R 9).
- **Crowding**: no data.

## Questions to test with people

1. Home at half height with the map, or a full list with a map button?
2. By line or by time, at a large station?
3. Which wording is clear for a time without real-time data: nothing, "da orario", "programmato"?
