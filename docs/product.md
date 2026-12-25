# Product: screens and flows

What the app does, screen by screen, and why. "R n" is a design rule of [similar-apps-and-ux.md](research/similar-apps-and-ux.md) (section 4.1). How it is built is in [architecture.md](architecture.md).

## The promise

**One search for all the public transport of Italy, and what leaves near you without a tap.** No adverts, no account, no tickets. The reviews of the Italian apps show that this place is free: they fail on adverts, slowness, tickets and logins.

Three qualities come before any feature:

1. **Fast.** Something useful is on the screen at once, from the phone if the network is slow.
2. **Honest.** Every time says whether it is live or from the timetable, and how old it is. A failure never looks like "no service".
3. **Usable by everybody.** VoiceOver, large text and contrast are conditions to release a screen, not a later task.

## The frame

A map that never goes away, and one panel with all the rest.

| Space | Panel |
| --- | --- |
| iPhone upright | Sheet at the bottom with three heights: low (search field only), half, full |
| iPhone on its side, iPad | Floating column on the left, over the map |

- One panel, one path: every page opens inside it, "back" goes to the previous page, always with the edge swipe. Only the options and the time of a search open on top, as a second sheet that closes with a choice. On an iPad the time is a popover next to its button.
- **Native look** (decision of the owner, December 2026): the Liquid Glass of iOS and Apple's Human Interface Guidelines. The rules, with the guideline behind each one, are in [design.md](design.md).
- Pages that are read (journey, trip) open at full height, pages that belong to a point of the map (stop, shared vehicle) at half height. The app remembers the height that the traveller chose for the journey (R 2).
- Turning the phone keeps the page, the scroll position and the map area.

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

- Answers "what leaves near me" with **0 taps** (R 1). Places by distance, inside each one a row for each line and direction with its next departure, live ones marked. A line and direction that is already listed at a nearer place is not repeated.
- The chips are Casa, Lavoro, the favourites and, at their end, "Modifica": the page to change their order and to remove them. A tap on one that is not set opens its choice.
- Eight places at first, with all their departures in one request, and "Mostra altre fermate" for more. A place shows the six directions that leave first, in the order of the lines, and "Tutte le partenze" opens its page: a large station has fifty, and the stop on the other side of the road would be lost under them. The directions behind that row are not listed: a stop a little further on still shows them. The nearest place stays also without departures, and says so.
- The list follows the traveller at its refresh, every 30 s, and before it only after 250 m, at most every 10 s: a walk costs no request more, and no row moves in between. The distances are from where the traveller is now. While the updates fail the list still follows: the stops are on the phone, and those that come new have no departures until an answer comes.
- Back in the app after a minute or more, the traveller can be somewhere else: the list stays without its distances, which would be a lie, and follows the first new position at once. When that takes more than a second, a row says that the stops are those of before.
- Nothing within 1 km: the three nearest places up to 5 km. Nothing there either: the search. When the server runs without the stops of some operators, a line says it next to these words: the nearest stop could be one of theirs. Not in other lists, because the missing operators can be of another region.
- Only the approximate position is allowed: no distances, because they would be wrong by kilometres, and a button for the exact one.
- With the location denied or not asked yet: favourites with their next departures (at a launch the last known ones, with their age, until the new ones come), recents and one button "Mostra le partenze vicino a te", with one sentence of reason. Nothing else is missing (R 13). The app never asks at launch.
- When the map is moved away, the list keeps the places near the traveller. A button "Cerca in questa zona" over the map lists those in the visible area, from its middle outwards and without distances, and a row at the top goes back.
- A list that comes back, and that of the favourites after a change, begins with the departures that the phone already has. The new ones take their place. When they do not come, the old ones stay with their age.
- Order on opening: map and saved stops from the phone, then location, then departures. Nothing waits for what comes after it.

### 2. Map

- One marker for each place, not for each platform. Far out only the important places, those with the most lines, and rail first. Closer all of them as dots, at street level as icons with the name. No bubbles with a number: they hide the answer, and the sources disagree on whether they help (section 4.2 of the research). The levels and numbers are in the architecture document.
- It opens where the traveller left it, so there is never an empty map. After more than an hour away they are somewhere else: it goes to where they are now, as the list does, and so it does when the app comes back to the home after such a time. The same hour holds for the open pages, but with an open journey they stay from an hour before its start to an hour after its end: who is on a train of three hours still needs it, and one of next week may not take the place of the home until then.
- An open page moves the map for itself. When the last one closes, a map that followed the traveller before them follows again: half of Italy is of no use next to a list of what is near. A map that the traveller had moved stays. All this holds over a new launch too, which the traveller often does not notice.
- Every visible marker reacts to a tap, with a target of 44 points.
- Layers, in a small menu under the button of the position: means of transport (all on), vehicles in real time (off: no evidence that they help on a general map), shared vehicles (off, R 25). They are remembered, and say nothing of the journeys, which have options of their own. The button takes the accent colour while the map is not the usual one. A place goes away only with the last of its means, and its icon stays the same.
- **Vehicles in real time**, from zoom 12: an arrow in the colour of the line, from zoom 14 a badge with the means and the line, where there is room. At a terminal twenty buses stand at one point: a few have a badge, the others stay arrows, and each one can be tapped. A tap opens the trip at half height, because it belongs to the map, and its list where the vehicle is. A vehicle without a run is in the depot, or goes there, and is not shown.
- A vehicle goes from one measured position to the next in the time that it took, so it is always about a minute late (two in Rome, where the positions are old when they come), and the page says how old its place is. It is never drawn ahead of what was measured: a bus at the stop of the traveller that has not come yet would be worse than a late one. After 3 minutes without a new position it fades, after 5 it goes away.
- A layer that is on and shows nothing says why over the map: the map is too far away, there is nothing here, there are only vehicles of means that the traveller has hidden, or it could not be loaded, with "Riprova". When only its update fails, what it had stays, and the words are "non si aggiornano". All but the failures go away after some seconds, and are said again only after the layer has shown something, or was switched on again. "Nothing here" is said of a fresh answer, never while the next one is on its way. With a trip or a journey open, which moves the map away by itself, the layer is silent about it until the page is closed. When stops are missing too, only that is said.
- Long press on the map, or a right click: a pin, and a small page with the name of the nearest address, "Vai qui" and "Parti da qui". An address of the search has the same page.
- With an open page the map shows what belongs to it: the stop, the path of the trip with its vehicle, the journey. The other stops fade.

### 3. Stop page

- Title, distance, star for the favourites. "Vai qui" and "Parti da qui" are in a bar at the bottom: over the departures they would take the place of two of them.
- Alerts in force, one line each, open with a tap (R 20).
- Departures of **the whole place**, all its platforms and both sides of the road. Two orders: **per linea** (row for each line and direction with the next three times) and **per orario**. Large stations open by time, the others by line. The choice is remembered.
- One menu in the bar chooses the order and the lines to keep. What is hidden is said in words over the list, with the way back, and stays hidden until the traveller wants it back, also when a chosen line has no departures for a while. Coloured chips were tried: a station has tens of lines, and they took the place of a departure.
- The lines are chosen from what is already loaded. Per linea loads only the next three runs of each line, so per orario asks again: until the answer comes, the list says from where on runs are missing.
- A row: line in its colour, "verso ...", "4 min" large and "10:23" small (R 6), over 60 minutes only the clock. Live: wave symbol and the delay in words ("+3 min", "in orario"). Timetable: plain time, no symbol. Cancelled: stays in the list, struck through, with the word "Cancellata" (R 7).
- Refreshes every 30 s while visible, and at once on return. Rows change in place, focus and scroll stay (R 24). Below: "Aggiornato 20 s fa". When the update fails, the old rows stay with their age, and after 2 minutes the live marks go away (R 5): the time stays the last predicted one, with the words "era +3 min". Going back to the timetable would hide a late run that has still to come.
- A stop that a new timetable has taken away says so and offers the search: "no departures" would send the traveller back tomorrow. The map keeps only the point where it was.
- A feed that does not answer is named over the list, and its last rows stay with their age, as when the whole update fails. One whose timetable has ended already today is named under the list, next to the age of the data, on every page that has rows: it says so each day until somebody renews it, and at Milano Centrale it is only a train to France.
- The page has the name and the point of its stop at once, so the map, "Vai qui" and "Parti da qui" work before the server answers. A favourite begins with its last departures, with their age, also after a launch without a network.
- Two service days around midnight are merged.

### 4. Trip page

All the stops of one departure with predicted times, passed ones in grey, opened at the traveller's stop. The wave symbol tells each live time from one of the timetable, and the top says when the whole run has no live data. A run can pass twice at a stop: the one that was tapped is marked. Alerts of the line. A tap on a stop opens its page.

The vehicle is on the map, on the path of the run, and in the list between the two stops where it is, with the age of its position. A tap on that row shows it on the map. It can stand before a stop that is grey already: its position is older than the predicted times. Until the first departure it comes to the first stop, also when it lies a little beyond it. On a detour, or when the feed has no path, it is where it was measured, and its row is over the stops.

### 5. Search

- One field for everything: stops and stations, addresses and places, own position (R 10). Command-F puts the cursor into the field of the page, and where there is none it opens the search over the page: "back" finds an open journey as it was. Before typing: Casa, Lavoro, favourites, recents (R 12).
- Rows: icon and word for the kind, name, town, distance (R 11). Name and town are never cut. Near things first, large stations before small stops.
- Results from the second letter, 200 ms after the last key. The old list stays until the new one comes, late answers are thrown away.
- Two sections with a title, "Fermate e stazioni" and "Indirizzi e luoghi", because they come from two servers: each one fills its own place, and a slow or silent one never moves the rows of the other. The stops come first, unless the text looks like an address: a number after a word, or a kind of street at the start (via, piazza, corso, calle, ...). At most 5 rows each, then "Mostra altri". A section without results is left out when the other one has some, one that failed says so and "Riprova".
- What is near comes first: near the traveller, else near the middle of the map, but only while it shows less than 100 km. Addresses come only from where the backend has timetables.
- A tap is the choice, with no map to confirm. "Scegli sulla mappa" is a row, not a step: the map moves under a pin, and the page says the address next to it. While the map moves nothing can be chosen: the last address is that of another point.
- From the home, a result opens the journeys from the own position. A small button on the row opens the page of the stop, or of the address, instead.
- The search for Casa, for Lavoro and for one end of an open journey is a page of its own, with the same field and the same list. The end that is already chosen is not offered again.

### 6. Journeys

```
│ ● La mia posizione            ⇅  │
│ ○ Roma Termini                   │
│ [Parti ora ▾]  [Opzioni]         │
│ 10:21 → 14:35     4 h 14    più veloce
│ 🚶3  15  🚶2  RV  FR              │
│ 2 cambi · 9 min a piedi · ◉ +2   │
```

- Starts by itself when both ends are known, and only when an input changes. Coming back never repeats the search and never moves the list. Results older than 2 minutes offer "Aggiorna": new times for the whole list, also for what "Prima" and "Dopo" have added.
- **Who chooses a stop or a station chooses all of it**: each of its platforms and piers is the start, or the end, without a walk. The journey then begins with the vehicle, or ends with it, and "too late" counts from its departure. An address, a point of the map, a shared vehicle and the own position are only a point, and the walk is a part of the journey. So is the stop where a search on the way starts: the traveller stands at that pier, and the one across the bridge can be five minutes away.
- Visible: the time ("Parti ora", "Parti alle", "Arriva entro"). Behind **Opzioni**: the own vehicle, means to avoid, most changes, longest walk, walking speed, shared vehicles. The button says what is on: "Opzioni: senza bus" (R 14). Options are remembered, the time is not.
- A row has six facts: times, duration, sequence of lines, changes, minutes on foot, state (live, late, tight change) (R 17). At least four rows on a full panel. A long sequence goes on in a second line, nothing is cut.
- In order of time, as people read a timetable, with labels for the choice: "più veloce", "meno cambi", "meno a piedi" (R 15). Travel that feels shorter (walking counts 1.7 times, waiting 1.8, a change 5 minutes) decides which journey the map shows first. A swipe on another row shows that one, and a small map marks the row that is shown.
- A journey that cannot be started any more stays in its place, grey, with "Troppo tardi": it tells what was missed. When no vehicle of the list can be caught the list says it, with "Parti ora".
- In a search with a latest arrival "Dopo" goes on with journeys that get there after it. Each of them says so ("Arrivi dopo le 10:00"), is never the "più veloce", and is not the one that the map shows first. The page of the journey says it too, because another departure taken there can bring the arrival after that time.
- **The own vehicle** ("Il tuo mezzo", at the top of the options): bicycle, kick scooter or car, one at a time. A bicycle and a kick scooter for the whole way, or left at a parking place near a stop, a car only the second one: nobody opens an app for public transport to drive all the way. A bicycle can also come along, on the rides whose timetable says that they take it. A row says so ("con la tua bici a bordo"): it is another journey than one that leaves it at the station, also when both have the same trains. All that the server can do is on at first, and what it cannot do is not there. The longest way to the stop has its own limit, as the walk has, but not the way home from where the vehicle was left: there is only one. The words are always "la tua bici" and "bici condivisa", in the button of the options and in the row of a journey too, because both have the same symbol.
- **The vehicle stays where it was left**, and the way home needs it. Who switches on "Ricorda che la bici è qui" in the journey of the morning finds it over every search from then on: "La tua bici è a Bici Park Mestre, dalle 08:12". It is there, and in the options, also when the search is not to use the vehicle, and when the server cannot be reached: who asks for it can stand in a garage without a signal. Back to where they came from, or to Casa, the journeys go there and on with it, with "È con me" to undo it. To any other place they leave it where it is, with "Passa a prenderla" for who wants it: who goes to lunch with the car at a park and ride does not want half a list that leads back to it. When no journey of the list goes by way of it, a row over them says so, until "Dopo" brings one that does. Two days later the row says the day. It can be switched on before leaving: until the vehicle is there it counts as with the traveller, for the searches and in the options, which say "La tua bici sarà a Bici Park Mestre". "È con me" speaks of one vehicle, and the place of another one stays.
- A search on the way goes on with what the journey has: the bicycle that is on board, or the one that they are on their way to. When it is at the station behind the traveller, or has stayed at home, the search is one without it, and the page says so: "La tua bici non è con te", or where it is, when the app knows. Nobody goes back for a car that they have just parked.
- Who only walks, or takes a shared or their own vehicle, leaves when they want: when the departure of the answer has passed, the row says the times of who leaves now.
- "Prima" at the top and "Dopo" at the bottom add journeys without losing the others. A list shows only the part of the day that it knows whole: with the own vehicle the trains that take a bicycle can reach hours farther than the next five metros, and those come with the tap that gets there. After "Prima" the journey that was the first one stays in sight, with the earlier ones over it.
- Nothing found: the reason and what to try, one tap each: next departures, longer walk, all means. It says until when it has looked, and after two minutes it looks again by itself: when that fails, the failure takes its place. For an arrival it does not go on into the past: when nothing that leaves from now on gets there in time, it says so and offers "Parti ora". A failed network has another text and "Riprova".
- A day for which nobody near one of the ends has a timetable is not a day without journeys: the page says until when there are timetables, and one tap brings the search to that day at the same clock. When somebody at one of the ends who has a timetable today has none for that day, a row over the list names them, says until when they have one, and one tap goes there: a list in which trains take the place of the metro looks complete. "Prima" and "Dopo" end there without a failure.
- Only a walk of more than a kilometre: the list says that no public transport was found and that some can be missing. It can be night, but in the last days of a timetable there is often hardly a run left, without a word of the server.
- Without the own position the page says why, and offers another start: not allowed, not asked yet, or not found in ten seconds. In this last case it goes on looking by itself.
- Indoors the last position of ten minutes serves, and the page says how old it is. An approximate one serves for half an hour, because iOS measures it only a few times in an hour. A list that is updated goes on with the position that found it, whatever its age: who is underground never loses the journeys that they are reading.

### 7. Journey detail

- **Opens as a list** at full height (R 2, the SBB lesson), or at the height where the traveller pulled the panel over the last journey. One tap on a leg lowers the panel and shows that leg on the map, one tap brings the list back to the row where it was.
- What threatens the journey is under the summary, in words and with what can be done: a cancelled ride, a lost change, a new platform. The bar says why a journey cannot be made, wherever the list is. When a vehicle that has left skips the stop of the traveller, only they know whether they are on it: next to what leaves from the stop behind there is a search from where they are.
- Vertical line with the legs in their colours. Each ride: line, "verso ...", departure and arrival with their live state, number of stops with the one where the traveller gets off, as people count them (tap to open those before it), operator. A journey from or to a chosen stop begins or ends with the row of the ride, which names the platform: the name of the place is not repeated, and a walk of 0 metres is never shown. Each change: minutes available, how much of it is walking, and a warning in words when it is tight: "Cambio stretto: 4 min", "Dopo questo, con lo stesso operatore: 10:42" (R 16).
- When a vehicle has left about when the traveller got to its stop, or nobody can tell when it left, only the traveller knows whether they are on it. That holds for the first one too. The app says so and gives both answers: the arrival for who got on, the next departure and the search from that stop for who did not. After a quarter of an hour they know, and the question goes away.
- Walks: minutes and distance, on the map with a tap, and their steps in words. Under 100 metres, or when nothing has to be done, there are no steps to open.
- "Altre partenze" of each ride (R 18): the ones that keep the connections first, and the first one after that, with the arrival that it costs. **They are only those of the same operator**, because the backend looks no further, and the words say so: next to the Italo of 18:34 there is a Frecciarossa of 19:14, and "nothing until tomorrow" would keep somebody from their journey. So under them there is always the search over all the operators, and a lost change that costs more than half an hour tells no arrival. Under a cancelled ride the search comes even before the next departure of the operator, when that arrives more than half an hour later. That there is none is said only when the server has answered so. After a ride that cannot be taken no other ride offers them: what leaves there depends on what the traveller takes instead. One that keeps the connections takes the place of the ride, here and in the list. One that breaks them opens the search for the rest, from that stop, or from the start for who has not left yet.
- Another departure is offered as long as the traveller can be at its stop in time. One from a nearer pier can leave before they would be at the present one, and one from a farther pier can be too early for them. It says whether it is live as every other one does, and stays live when it is taken. It can leave from another pier, or from the other side of the road: the row says from which stop ("da P.le Roma "C"", or "da un'altra fermata" when both have one name), and who takes it finds the way to that stop, on the map too. That way begins at the start of the journey for who has still to leave. Who should be at the old stop by now, or is walking there, goes on from it at once, and the walk says from where ("da F.te Nove "A""). For a train it is only another platform, which the row does not tell. With the bicycle on board one from another station has "Cerca" and not "Prendi": the search knows the way there with the bicycle.
- **A clock of another day has its day next to it** ("domani 09:05"): the last departures of an evening are followed by those of the next morning. The same holds for a ride after midnight, for the first stop of a new day among those of a ride and on the page of a run, for what comes after a tight change, and for the shared text.
- Shared vehicle: operator, type, range, price, "Apri in ..." with the link of the vehicle, or the site. In the street there is no stop to name: where it stands is the vehicle ("Monopattino condiviso"), where it is left "Lascia il mezzo".
- Own vehicle: the way with its minutes and metres, how many of the minutes are for parking, and where it has to be pushed, also in the steps, which are those of a walk. A car has no steps and no traffic in its time, which is said wherever the time is read, and "Apri in Mappe" drives to the parking place.
- "Bici ammessa" stands under a ride when its timetable says so, for who has chosen the bicycle, and on the page of each trip. Where the timetable says no, or nothing, the page is silent too: the data do not tell the two apart (decision of the owner, December 2026: what is not said counts as a no). Who takes the bicycle along and walks has it in hand, and the walk says so.
- The parking place is a row of its own: its name or kind, covered, guarded, to be paid, all its places, its hours. What nobody knows is not there, because "not known" is not a no. Where none is known it is the stop itself, with "Nessun parcheggio bici noto: cerca dove legarla". Under it is what the app remembers: the switch where the vehicle is left, "Ho ripreso la bici" where it is taken again.
- Alerts of the legs on top, once each. Sharing as text, without the position of the traveller: only the hour of the times, because it is read later.
- The vehicles of the rides that are still to end are on the map, also the one that comes to the stop of the traveller. Each ride says its next stop and the age of its position. Until the vehicle has left the stop of the traveller it says only that it has not passed there yet: a circular line ends where it starts, and a stop after the one of the traveller would mean that the bus is gone. When its time has passed and no new answer comes, nobody knows whether it has, and the ride says only that the vehicle is on the map.
- Refreshes while open. "Avvia", in the bar at the bottom, starts the guidance.

### 8. Shared vehicles

Layer from street zoom, dark on light where the stops are light on dark: the kind, and how many there are when it is a station or more than one. What is nearer than a finger is one marker, which opens the list of its vehicles, so that a tap always reaches each of them.

The card says operator, kind, range, price in the words of the operator, for a station the vehicles by kind and the free docks, the address next to it, and the age of the data: that of the operator, not of our question. Two buttons: go there, open the operator (the vehicle, else the site). A vehicle that somebody has taken says so.

### 9. Settings and information

The options of the journeys, clear recents, a developer section with the address of the server and with the recordings of the guidances (off, see 10), and **sources of the data**: every feed and every operator of shared vehicles with their licence, OpenStreetMap, the map. The attributions that must be on the map are on the map.

### 10. Guidance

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

Accompanies the traveller through one journey, with the phone in the hand or in the pocket. In the hand it is read while walking: one instruction at a time, large, with its number, and under it only what helps to follow it. In the pocket it is heard, and only when there is something to do.

- **"Avvia"** is on the page of the journey from an hour before its departure to its arrival. Earlier the bar says from when on. A journey with a shared vehicle, or one that cannot be made any more, has none.
- The first time it says what it does before the system asks: "Ti avviso anche con il telefono in tasca". Then come the two questions of iOS, the position and the notifications. It needs the exact position. Refused, or only the approximate one: it does not start and says what is missing, because an alert to get off that is kilometres wrong is worse than none. Without the notifications it starts, and a row says "Ti avviso solo con l'app aperta": iOS then shows nothing of an alert, so the page of the guidance comes to the front by itself, over any other page, also when the alert came with another app in front and is still true.
- **The position is measured from "Avvia" to the end, also with the screen off.** iOS shows its arrow for as long as that lasts. Without a guidance the app measures it only while it is in front.
- **The page** opens at half height, over the map. It leads through the moments of a journey: when to leave, each corner on foot, the wait at the stop with the vehicle and where to get off, the stops that are left, getting off, the walk or the change after it, the arrival. When the traveller has to act at once, because it is time to leave or to get off, the text is larger, has a bell, and is brought into sight: a low panel rises. The title of the bar is the short instruction, so that a low panel still says it.
- **The map shows what matters now**, in the part that the panel leaves free, with north at the top. Before leaving: the way to the first stop. On foot: a way of up to 250 metres as a whole, with the stop where it ends, and on a longer one the map goes with the traveller, close enough to read the name of an alley. It does so on a short one too, once the traveller or a new path leaves what is shown. At the stop: the stop, and the vehicle that comes once it is within five kilometres. On board: what is left of the ride, up to where they get off, also when the train goes on as another ride before. With the alert to get off: also the way after it. When something is lost: where the traveller is. The vehicle of the ride, or of the next one, is there as on the page of the journey.
- Who moves the map has it until the next phase, and nothing takes it from them before: no new path to the same place, no vehicle that comes nearer. Until they do, it comes closer with the vehicle and with each stop.
- **The traveller is always right.** Under the instruction are the corrections that make sense at that moment, in their words: "Sono alla fermata", "Sono a bordo", "Sono sceso". For a minute after each one "Annulla" takes it back: the answer, not what the server has told of the rides in the meantime. When the system has ended the app in that minute, there is no "Annulla" any more, and the other corrections remain.
- After a pause of more than 20 seconds, as when the app did not run, it finds the traveller again. When two places are as likely it asks "Dove sei adesso?", with the places to choose from.
- What is only the timetable never sounds as if somebody had seen the vehicle: once its time is past it "doveva passare alle 16:35" and is not "in arrivo". What the guide cannot do now is a row: no signal, an uncertain position, old times with their age.
- **On board the stops that are left** stand under it, on the line of the page of a trip: the one that the vehicle has left, "Sei qui", and those to come, with their times as everywhere in the app. The last one is where they get off: a full dot, bold, "La tua fermata". "Secondo l'orario sei qui" when no signal says it. Of a long ride there are the next three and "altre 9 fermate", which opens them.
- A ride that is canceled or lost is named, with the one that takes its place.
- **Another journey** is one choice on the page, without a search:
  - When the journey does not go on as planned (nothing takes the place of a ride, a later one is canceled or lost, the stop was passed) the guide looks for others by itself, from where the traveller is or from the next stop of the vehicle they are in. Up to three stand right under the corrections, above everything that they may only read: "Scegli come proseguire:". They come into sight by themselves.
  - **Nobody is sent off for a journey that is lost.** Before they leave, the page says "Serve un altro percorso" and why, also when their first bus runs and only the train after it does not. "Parti ora" is neither heard nor read, unless they can take the train after all: it runs again, or the bus is not late any more. When only one of two lost rides can be taken again, no alert says that the problem is solved: the choice stays, with the reason that is left.
  - After a ride that was missed or canceled, or when they got off somewhere else, it may still go on as planned while another way is at least five minutes faster. It stands lower, under "Arrivi prima così:", with "17 min prima", and nobody hears of it. The instruction says so in one line, because the rows are below the edge of a half panel: "Puoi arrivare 17 min prima con un altro viaggio."
  - They are the rows of the list of journeys, with the same times, the same delays and the same words for a risky change. The guide looks for them again every minute and a half: one that is canceled goes, and the others have the times of now. Until the answer is there the old ones stay, with their age. One that goes on in the vehicle they are in begins with "Resta a bordo e scendi a VENEZIA": nobody may get off for it. None has a shared or an own vehicle, because the guidance does not know them.
  - **A tap asks before it changes the journey**, with the line, the time and the stop of what was touched. The screen stays on while they walk, so one touch must not be enough, and a row can move at the moment of the tap. After "Segui questo viaggio" the page, the map and the alerts are those of the new journey. "Annulla" brings the old one back for a minute, and after that its page has "Avvia" again.
  - One that cannot be caught any more goes away, also while its question is open. One that the guide has only looked for again stays, and is chosen with its times of now. When the last one goes, the guide looks again.
  - "Cerca altri viaggi", the search from the own position, is there only when the guide has nothing to offer: it found no journey, or cannot reach the server. The page says which, and without the server it goes on trying. Who wants one while the guide has not looked, as off the route, has "Cerca da qui".
- The journey under way stays until another one is started, from its page or from here, and both ask first: there is one guidance.
- **What is heard**, with the screen locked, another app in front or this one:

  | When | For example |
  | --- | --- |
  | It is time to leave | Parti ora per il bus 4L |
  | The vehicle has left the stop before | Il bus 4L sta arrivando |
  | The same, when only the timetable knows it | Alle 16:58 è previsto il bus 4L |
  | Before the stop to get off at. When the last hop is short also one stop earlier | Scendi alla prossima. Fermata VENEZIA. Poi cammina 414 m. |
  | The same without a signal, by the clock | Preparati a scendere. Dovrebbe essere la prossima: VENEZIA. Controlla il nome. |
  | The stop was passed, or is skipped | Hai passato la tua fermata. Il mezzo salta la tua fermata |
  | A ride is canceled or lost, or nothing takes the place of one that was missed | Il bus 4L delle 16:58 è soppresso. Il bus 4L salta la fermata |
  | A ride that was given up can be taken after all | Puoi prendere il bus 4L |
  | The vehicle leaves the way | Non sei più sul percorso previsto |

  The title alone is a whole instruction, because Siri can read it into the headphones, and what matters is at its beginning, because the lock screen cuts it after some 35 letters. Under it there is room for several lines, with the name of the stop and what else helps: the time of the ride, the walk after it, the time for the change. There is one alert at a time, and it leaves the lock screen as soon as it is not true any more: when the bus comes two minutes later, "Parti ora" goes, and is heard again when it is time. While it is there its words follow the journey, in silence. Who has cleared it, or has opened the page of the guidance since, has read it: it does not come back for another word. A corner and "Scendi qui" are only felt, by who has the page in front. A tap on an alert opens the page.
- **A card on the lock screen and in the Dynamic Island** (a Live Activity) says from "Avvia" to the end what the page says:

  ```
  │ 🚌  A bordo del bus 4L           │
  │     Scendi a VENEZIA             │
  │     tra 5 fermate          17:11 │
  │     Al cambio hai 6 min          │
  ```

  It is there to be looked at, and **never makes a sound**: what must be heard is told by the alerts, with the card or without it. While another app is open, the island has the symbol and the minutes to the departure or the stops that are left. A long press on it shows the whole instruction. Next to the minutes stands the clock, with "da orario" when only the timetable knows it. On foot it leads to the stop and has the time of the ride, but no corners and no metres: they change every few seconds, and a corner without its distance sends people into the wrong street. Everybody near the phone can read it, so it never names the destination: "Vai a destinazione". A tap opens the page.
- Two and a half minutes after the last sign of the app the card says "La guida si è fermata" in the place of every number. It goes away with the end of the guidance, a minute after the arrival. Who removes it, or does not allow it, has none for this journey, and the alerts go on. After eight hours it is gone.
- **When the guidance stops by itself**, because the traveller has swiped the app away or the phone has ended it, they hear it within three minutes: "La guida si è fermata. Apri TransitMesh per continuare."
- **The sound is that of every notification.** The page says that in silent mode only the vibration is left, and that a Focus keeps the alerts silent. When iOS does not let them sound, or keeps them for later, a row says so.
- What changed without the traveller, as another departure time, stays on the page as the last news, with its age, until the next step of the journey. A time in it is always the one of the instruction, and when it moves again the news is new. Another arrival is such news too, from three minutes on: that of the journey, or only the one where they get off when the next ride waits long enough. Nobody hears it, and the timetable alone never says it.
- It goes on until "Termina", which asks, or until a minute after the arrival: a wrong "Sono sceso" can be taken back until then. Half an hour after the time of the arrival it ends by itself. A tap on the map only closes its page: a button over the map and the first row of the home bring it back.
- It survives a new launch, and its page is then the first one. When it cannot go on, as after an update of the app, the page says so.
- **A recording of a guidance**, for who tries the app in the street: with "Registra i viaggi guidati" in the settings each guidance writes a file, with which it can be played again when an alert came too late or not at all. The page of the recordings has the date, the destination and the size of each one, shares them and deletes them. The file says where the traveller was, so it is off until somebody wants it, and stays on the phone until they share it.
- With the page in front the screen stays on while the traveller walks, and all the time when the notifications are refused: a locked phone could not tell them anything.
- VoiceOver has the instruction as one element, and says the corners, and what the traveller must do now, while the page is in sight.

## States of every list

| State | What the traveller sees |
| --- | --- |
| Loading, nothing saved | Rows with the final shape, without text. After 1 s what is being loaded |
| Loading, something saved | The saved rows with their age |
| Empty | Why, in words, and what to do. Only when the backend said so less than two minutes ago: when the rows of an old answer have all left, nothing is known any more, and the list loads or has failed |
| Failed | "Impossibile aggiornare", "Riprova", and the saved rows if there are any. The bar says how old they are, because the list can be scrolled |
| Offline | The same with "Sei offline". Reloads by itself when the network returns |

## Taps

Checked at each release (R 3).

| Task | Taps |
| --- | --- |
| What leaves near me | 0 |
| Departures of a favourite stop | 1 |
| Go home | 1 |
| Go to a place used recently | 2 |
| Go to a new place | 2 and typing |
| Second journey, after reading the first | 2 (back, tap), with the list where it was |

## Order of building

| Step | Content |
| --- | --- |
| Foundation | Map with places, stop page with today's calls, settings, sources of the data |
| First product | Home, stop page and trip page complete, search, journeys, detail, favourites and recents, shared vehicles, vehicles on the map |
| Later | Line page, alerts chosen by the traveller, widget |

## Left out, with the reason

- **Tickets, accounts, adverts, ratings prompts**: the first causes of anger in the reviews.
- **Favourite lines**: make sense with alerts for lines.
- **Charts of uncertainty**: good in experiments, never tested by people who walk.
- **Planning offline**: 4 requests in 1,394 reviews. Saved departures and the open journey are enough.
- **Platforms**: praised more than anything in one Italian app, but nearly none of our feeds has them. If they come, they get a place in every row (R 9).
- **Crowding**: no data.

## To test with people

1. Home at half height with the map, or a full list with a map button?
2. By line or by time, at a large station?
3. Which words are clear for a time without real time: nothing, "da orario", "programmato"?
