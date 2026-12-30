# Design

Colour tells the traveller which line they are looking at. Everything about one line is in the **tint** of that line, and everything else is neutral. The look is our own. The behaviour is that of iOS: sheets, bars, lists, menus and controls come from the system, and Apple's Human Interface Guidelines apply to them. We build our own components only where the system has none: the line badge, the departure time, the bar of a journey and the line that connects the stops of a trip or journey. "HIG" links to the guideline behind a rule. "Ours" marks a decision of this project and gives the reason.

## Layers

| Layer | What | Material |
| --- | --- | --- |
| Map | The content, always visible | None |
| Panel | Sheet on a phone in portrait, floating column elsewhere | Opaque: the panel colour, or the page tint of a line |
| Bars and menus | Back button, title, one menu per page, buttons over the map | System glass, applied automatically |
| Rows | What people read | Opaque: row tint, neutral row or white card |

- **The panel is opaque.** Ours: a tint through which the map shines is a different colour at each place, and the grey of a small clock time had a contrast of only 3.7:1 on glass over the Venetian lagoon. The sheet uses `presentationBackground`, which replaces the glass ([WWDC25 323](https://developer.apple.com/videos/play/wwdc2025/323/)). On iOS 27 it still floats at low and half height, and its colour can change with the page.
- The ground of a page comes from the page and covers the whole panel, including the bar. The bar has no ground of its own. When a page with another ground opens, the colour changes together with the page.
- The column has the same ground and a hairline border in the separator colour, because white has no edge over a light map. In iOS 27, `presentationPlacement(.leading)` places a sheet with the three heights on the left. Test it again when iOS 27 is the minimum version: in December 2026 the sheet dimmed the map at full height.
- Glass is only for the controls of the system, never for content ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). Do not use `glassEffect`.
- A message over the map, for example that stops are missing, is content. It uses the regular material, not glass.
- Text directly on the panel is `Color.primary`, also in section headers, whose default is grey. `PanelList` sets the ground and the header style on every page.

## Colour

### Tints

A tint belongs to a line and is calculated from the colour in the feed. All tints have the same lightness, so no line stands out more than another, and one rule for the text fits them all. The calculation is in [OKLCH](https://www.w3.org/TR/css-color-4/#ok-lab), where equal lightness also looks equal. `c` is the chroma of the feed colour divided by 0.12, at most 1. The hue is that of the feed colour.

| Colour | Light mode: lightness, chroma | Dark mode: lightness, chroma | Where |
| --- | --- | --- | --- |
| Row | 0.934, 0.040 `c` | 0.315, 0.055 `c` | A row or a block about the line |
| Page | 0.965, 0.022 `c` | 0.215, 0.026 `c` | The panel, on a page about the line |
| Text | 0.33, 0.085 `c` | 0.94, 0.032 `c` | All text and symbols on the row colour |
| Rail | That of the feed, lightness at most 0.56 | That of the feed, lightness 0.68 to 0.82, chroma at most 0.15 | The line that connects the stops |

- **A line without a colour, or with a white, grey or black one** (chroma below 0.035) has a warm grey tint: `c` is 0.17 and the hue 69°, with a chroma of 0.02 for the rail. This applies to line 1 in Venice, which is white, and to the trains of Trenitalia, which have no colour in the feed.
- **The badge keeps the exact colour of the feed**, because it is the colour that the operator has chosen for the line. When the text colour of the feed has a contrast below 4.5:1 on it, the app uses black or white. Line 2 in Venice therefore has black text on its red.
- **Do not invent colours to tell lines apart.** The urban buses in Mestre all have the same red in the responses that we recorded, so a stop there is one red block. The name in the badge tells the lines apart.
- On a tint, all text has the text colour of the tint. Distinguish by size and weight. `.quiet`, the accent colour and `late` are not used directly on a row tint. A link inside a tinted block is underlined instead (`asLink()`).

### Where a tint is used

| What | Ground |
| --- | --- |
| Departure, ride of a journey, segment of the journey bar | Row tint |
| Trip page | Page tint, with the stops on a white card |
| Live guidance on board | Page tint of the line that the traveller is on. The instruction has the row tint, the rest is on white cards |
| Live guidance before leaving, on foot and at the stop | Neutral. At the stop, the instruction has the badge of the line to take |
| Home, stop, search, journeys, journey detail, shared vehicles, options, settings | Neutral |

- **Full colour in a block means: act now.** Only two instructions have it. "Get off" has the exact colour of the line that the traveller leaves, with the text colour of its badge, also when they have passed their stop and must get off at the next one. "Leave now" has the accent colour. "Get off" has it too when the line has a grey tint, because a white block would not stand out, and with "Increase contrast", because the text on a badge can have only 4.5:1. A very pale line that is not grey keeps its colour, and its block stands out less. The alert always has a bell, larger text and a haptic as well.
- **A ride that nobody needs to read has no tint either**: one that is over, or that comes after the ride where the journey breaks. Its block in the journey detail is neutral and its text `.quiet`, which is not used on a tint. The canceled ride itself keeps its tint. The journey bar keeps all its tints, because it shows the journey as it was planned.
- **Old data loses its tint.** When updates fail and the data is more than two minutes old, the rows become neutral and the text `.primary`. This is the limit at which a prediction loses its symbol. The badges and the line of a ride keep their colour, and a page about one line keeps its ground. The page says in words how old the data is. When only one operator does not answer, only its departures and its rides lose their tint.
- Placeholder rows while loading are neutral.

### Colours of the app

| Name | Light | Dark | Increase contrast: light, dark | Use |
| --- | --- | --- | --- | --- |
| Accent | `#0D5A60` | `#86D2CF` | `#08444A`, `#A9E4E1` | What can be tapped, an active filter, the stops on the map, the traveller's position. The text on it is white, or `#06282A` in dark mode |
| Accent ground | `#DCEBE9` | `#1D3D3F` | | Chips, the square behind a symbol in a list, the figures of a shared vehicle station, the reason to choose a journey ("più veloce", fastest). The reason has the colour of the text, because with the accent colour it would look like a chip |
| Attention ground, text | `#FCECD0`, `#5B3700` | `#46340F`, `#FBDFAE` | | A row about something the traveller should know: an operator alert, no connection, a limit of live guidance |
| `late` | `#A84300` | `#FFA966` | `#7D3200`, `#FFC08F` | A delay, an early departure (the traveller can miss it), a tight connection |
| `canceled` | `#BE1E16` | `#FF9A91` | `#8E140E`, `#FFB8B2` | A canceled ride, a journey that is no longer possible, a row that deletes something |
| `.quiet` | `#666669` | `#AEAEB2` | `#48484A`, `#C7C7CC` | What can be skipped, and what is over |
| Panel | `#FFFFFF` | `#151A1B` | | The ground of a neutral page |
| Neutral row | `#F2F0EB` | `#262C2D` | | A row on a neutral page. On a tinted page, cards are white, or `#262C2D` in dark mode |
| Label | `#FFFFFF` | `#121616` | | Behind `late` and `canceled` on a row |
| `railBehind` | `#7F7F84` | `#828287` | | The line between the stops that the vehicle has left |

- `late` and `canceled` always appear with a word or a symbol. On a tint or a neutral row they are in a **label**, a small ground of their own: "+2 min", "Cancellata", "Cambio stretto: 4 min" (tight connection). It is the only thing that stands out from a tint. On a white card, and directly on the panel, they need no label. A row that deletes something is in `canceled` as a whole and needs none either: only the square behind its symbol has the ground of a label.
- **Real time has no colour of its own.** The symbol and the words "in orario" (on time) say it, in the colour of the text around them. Green would mean both "real-time" and "a green line".
- The accent colour is for what can be tapped and for an active filter. Do not use it as decoration ([HIG Color](https://developer.apple.com/design/human-interface-guidelines/color)).

### Contrast

Text needs 4.5:1, and 7:1 with "Increase contrast". Lines and symbols need 3:1. The panel is opaque, so the ratios can be calculated and do not depend on the map behind it. The first six rows are the lowest values over 140,608 possible feed colours, one every 5 steps of red, green and blue:

| Pair | Light | Dark |
| --- | --- | --- |
| Text on a row tint | 9.3 | 10.6 |
| Accent on a page tint | 7.0 | 10.0 |
| `.quiet` on a page tint | 5.0 | 7.8 |
| Rail on a row tint, on a card | 3.1, 3.8 | 4.2, 4.5 |
| The grey rail behind the vehicle on a row tint, on a card | 3.1, 3.9 | 3.2, 3.7 |
| Text on a badge | 4.5 | 4.5 |
| `late`, `canceled` on a label | 6.1, 6.2 | 9.7, 8.9 |
| `late`, `canceled` on a card | 6.1, 6.2 | 7.5, 6.9 |
| `canceled` on a neutral row, for a row that deletes something | 5.4 | 6.9 |
| `.quiet`, accent on a neutral row | 5.0, 7.0 | 6.4, 8.2 |
| Attention text, accent on the attention ground | 9.1, 6.8 | 9.3, 6.9 |
| Accent on the accent ground | 6.5 | 6.8 |

With "Increase contrast" every pair of text reaches 7.9:1, except the text on a badge.

## Rows

- A row is a block with rounded corners. The shape and the colour belong to the background of the list row (`listRowBackground`), so that the list keeps its swipe actions, keyboard support and VoiceOver. This background replaces the system highlight, so ours darkens while a finger is on the row, or lightens in dark mode.
- **Neighbouring rows with the same tint join into one block**, with a thin line between them that starts after the badge. Two lines with the same colour in the feed therefore look like one group, and a station without colours is one calm list. Between two stops of a trip there is no thin line, because the journey line connects them. Neutral rows of one section join too, except journeys, which are one block each.
- What a `DisclosureGroup` opens is in the same row as its label. A group with dozens of parts, such as the sources of one licence, has a row for each of them (`RowsDisclosureStyle`), joined into the same block.
- A departure has the badge on the left, then the direction with the next departures below it, then the minutes with the clock time below them. The minutes are the largest text in the row.
- **A journey in the list** is a neutral block with three lines: the clock times and the duration, the journey bar, and the facts, with the reason to choose it on the right. What can go wrong comes after the facts: a tight connection, a delay, alerts.
- **The journey bar** shows the legs from left to right, each as wide as it is long in time. A ride is a segment in its row tint with the badge at its start. A walk, or a leg with the traveller's own vehicle, has no ground: only the symbol and its minutes. A change is as wide as the whole wait and shows the minutes of walking in it. A segment never gets narrower than its content. When the segments do not fit side by side, and at accessibility sizes, the badges wrap onto more lines without a width of their own. A journey without a ride has no segment with a ground, so its symbols start at the left like the text. Each segment has a hairline border: the grey tint of a train is almost the colour of the row, and the border still shows the length when old data lose their tint.
- **In the journey detail** each ride is a block in its row tint, with its rail inside. The stops and the other departures of the ride open inside the block. Its rows have no line and no gap between them. Walks, changes and ways with the traveller's own vehicle are between the blocks, directly on the panel. A shared vehicle has a neutral block with a grey rail. A warning is a block on the attention ground, with what can be done about it in the same block.

## Pages

- A page is a `PanelList` with a title, a subtitle and at most one menu on the right. Do not use a `ScrollView`: a list provides swipe actions, keyboard support and VoiceOver.
- Put at most two sections before the content that people came for. Several alerts share one expandable row.
- Keep bar titles short ([HIG Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)). When the bar truncates a name, repeat it in full as the first row, because the end of the name distinguishes two stops on the same street. `CutTitle` measures whether it fits: next to two buttons there is room for about 14 capital letters in a column and 20 on a phone in portrait.
- A page with data or a subtitle uses `pageTitle`, not `navigationTitle`. While updates fail, `pageTitle` replaces the subtitle with the age of the data. The row that explains the failure is at the top of the list, and a trip page opens scrolled far below it. Never use `navigationSubtitle`: when one stop page replaces another, iOS 27 lets the subtitle grow with large text until it pushes the title out of the bar.
- **The search field is in the bar**, in place of the title, as in the panel of Apple Maps, because a low panel shows only its bar. It is the system field (`UISearchTextField`): on a phone, `searchable` puts the field below the title or at the bottom. On the home page the saved places (Casa, Lavoro and the favourite stops) appear below the field as a single line of chips.
- A place is the group of stops that a traveller sees as one. On its page, the actions that plan a journey to or from it are text buttons in the bottom bar. Above the content they would push the departures down, and two symbols alone would not distinguish destination from origin. A low panel has room for only one bar, so the bottom bar is hidden there. The rows end at the bar with a hard scroll edge: with the soft one, their large text showed between the buttons.
- The time wheels use the UIKit date picker, because a SwiftUI `DatePicker` updates its value only when the wheel stops, and does not report that the wheel is still spinning. A traveller who flicks the wheel and confirms at once has already seen where it is heading, so the sheet waits for it to stop.
- When the traveller moves a row, the list does not read its background and its separator again, so the corners would stay on the rows that were the ends of the block. The rows of the saved places therefore get a new identity after each move. During the move they keep the corners of their old place.
- Row actions are swipe actions and a context menu. The same action is also available on the page that the row opens.
- A row that changes the journey in progress asks for confirmation first, in the system popover anchored to that row ([HIG Action sheets](https://developer.apple.com/design/human-interface-guidelines/action-sheets)). Ours: the question names the journey that was tapped, because rows can move under the finger, and the confirmation button does not appear where the row was.
- Rows that open a page have the system disclosure indicator ([HIG Lists](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables)), except departures, journeys and the stops of a trip. Ours: those rows show a time at the right edge, and an indicator on each row would take its place.
- "Back" returns the VoiceOver focus to the row that opened the page, just as a sighted traveller finds that row again. Every row that opens a page therefore has `getsFocusBack`. By default the system moves the focus to the button at the start of the bar, or to the grabber of the sheet.
- A page for reading opens at full height, a page about a location on the map at half height, and a trip at a third, below its whole route ([HIG Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)). Show one sheet at a time. A small choice, such as a time, opens in a popover next to its button where there is room ([HIG Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers)), and otherwise in a sheet presented by the page.
- When there is nothing to show, use `ContentUnavailableView` through `Notice`. While loading, show redacted rows with their final shape.

## Filters and choices

- One menu in the bar holds the sort order and the line filter. Mutually exclusive choices are a `Picker`. The others are `Toggle`s that keep the menu open ([HIG Pop-up buttons](https://developer.apple.com/design/human-interface-guidelines/pop-up-buttons)). We removed the coloured chips above the list: a station has dozens of lines, and the chips took the space of a departure.
- When a filter hides rows, a label above the list says so, next to a button that clears the filter: "Solo T1" (only T1), "Mostra tutte" (show all). The symbol in the bar also takes the accent colour. Only the traveller can clear a filter.
- The map layers are in a menu over the map, next to the location button. The menu symbol takes the accent colour while the layers differ from the default, and VoiceOver reads what has changed.
- Do not change the label of a menu while the menu is open: a different symbol recreates the button and closes the menu.
- Make each menu a separate view that does not depend on the clock of its page. If a menu is recreated while it is open, it loses a tap that is in progress. The time menu of the journey list lost 5 of 30 slow taps this way, and none since the fix.

## Text

- **The typeface is [Figtree](https://fonts.google.com/specimen/Figtree)** (SIL Open Font License), in the app and in the badges on the map. Ours: together with the tints it gives the app its own face, and it stays legible in small sizes. It has digits of equal width and the accented letters of Italian, German, Slovenian, Polish and Romanian. The names on the map, system menus, alerts, pickers, the keyboard and the Live Activity keep the system font.
- Every size is tied to a text style, so that it grows with the text size of the system. Use only the sizes in the table, and never a fixed size. A custom font does not follow "Bold Text" by itself: with that setting, use the next heavier weight ([HIG Typography](https://developer.apple.com/design/human-interface-guidelines/typography)). `font(.direction)` and the other names in `Typeface.swift` do all of this.

| Text | Size and weight | Grows with |
| --- | --- | --- |
| Minutes to a departure | 26 bold, "min" 17 semibold | `title2` |
| Clock times of a journey in the list | 23 bold | `title2` |
| Direction, stop of a journey, its clock time, duration | 19 semibold | `headline` |
| Line badge | 17 bold | `body` |
| Section title, title in the bar | 17 bold | `headline` |
| Text of a button in a bar | 17 semibold | `body`, as far as the bar allows |
| Other text of a row, stop of a trip | 17 regular; bold for the traveller's stop | `body` |
| Clock time, delay, next departures, train number, facts, links in a journey | 15 regular; semibold for the delay and the links | `subheadline` |
| Live guidance instruction | 26 bold; 32 bold when the traveller must act now | `title2`, `largeTitle` |
| Number in the instruction, figure of a shared vehicle station | 40 extra bold | `largeTitle` |
| Stop name when the traveller must get off | 48 extra bold, or 40 or 32 when its widest word does not fit: "MONTEBELLUNA" would break inside the word. It does not grow further for the same reason | `largeTitle` |

- Digits always have equal width (`monospacedDigit`), and no text is lighter than regular.
- In a column of 340 points, the text of size 15 has size 13. With 15, "Bassano del Grappa" takes three lines there.
- **A time in the future is never grey.** It is `.primary`, or has the text colour of its tint. Distinguish times by size.
- **The only grey is `.quiet`.** Use it for what can be skipped (town, operator, the search prompt) and for what is over (a stop already passed, a journey that has left, a canceled time). Never use `.secondary`. Its contrast is 4:1 on white, below the 4.5:1 of the guidelines ([HIG Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)). It often does not follow "Increase contrast", and inside a link it takes the accent colour. Some system components use the same grey by default: the description of a `ContentUnavailableView`, and the value of a `LabeledContent` or a `Picker`. Set those to `.quiet` too, or to `Color.primary` when they are what people look for.
- At accessibility sizes a row becomes vertical: line, direction, time, then the rest. A departure does so also when a word of its direction would break, as with large text on a phone in landscape. `PairLayout` does this for a row with two sides. A row for a stop or an address uses the vertical layout from `xxLarge` upwards, and its name and town take as many lines as they need. When they were truncated, the campus of the University of Padua in Conegliano looked as if it were in Padua.
- Nothing may be wider than its row. A list centres content that is too wide and clips both sides without any indication, so that "11 h 14 min" reads as "1 h 14 min". Use `fixedSize` only for content that is always short, or inside a `ViewThatFits` whose last option can wrap.
- Show an age as elapsed time ("3 min fa", 3 minutes ago), never as a clock time: the clock of the phone can differ from the local time at the stop.

## Journey line

One line connects the rows of a journey, and the map uses the same three patterns: **dots** for walking, **dashes** for the traveller's own vehicle, and a **solid line** for public transport and shared vehicles. The solid line has the rail colour of the public transport line, or is grey for a shared vehicle. On the map, a ride has the exact colour of the feed. The legs that travellers make on foot or with their own vehicle are therefore broken and grey, so that nobody mistakes their own bicycle for a public transport line. The place where the vehicle is parked has a filled ring, like a stop.

On a trip page and on board, the line is grey and half as wide up to the vehicle, and has the rail colour after it. The width says it too, because the rail of a train is grey as well. The vehicle is a disc in the exact colour of the line, with the symbol of its mode. The traveller's stop is a full dot, in bold, with "La tua fermata" (your stop). In the journey detail the two ends of each ride are full dots, and the line is grey up to where the vehicle is by the clock. While the stops are closed nothing shows how far that is, so only the departure is grey. The line of a ride begins and ends inside its block.

## Map

The map is Apple's standard map with muted colours, in light and dark mode. Nothing of our own covers it except a warm tone in light mode, the paths, the markers and the messages.

| What | Appearance |
| --- | --- |
| Stop | A dot in a warm grey, a ring from zoom 13 where there is room for it. From zoom 15, a symbol on the accent colour, for every mode of transport: on the map too, other colours belong to lines. The symbol tells the mode. It is light in light mode and dark in dark mode. Stations are square |
| Public transport vehicle | A capsule in the colour of its line, like the badge in the lists, with a pointer in its direction of travel. An arrow when zoomed out or when there is no room |
| Shared vehicle, shared vehicle station | A capsule in neutral colours, without the colour of a mode: dark on light in light mode, light on dark in dark mode. It shows the type of vehicle and how many are available. A single vehicle outside a station has no number |
| Position of the traveller | The system marker in the accent colour. Set the colour on that marker and not on the map. In dark mode it is the light variant, which is easy to see on Apple's dark blue |
| Parking place of the traveller's own vehicle | The system marker in grey, with a parking symbol. No marker when the parking place is not known |

The text on a vehicle is Figtree and grows with `body`, like the badge in the lists, up to the first accessibility size. A marker is an image, so it is drawn again when the appearance, the contrast, "Bold Text" or the text size changes. The border of a marker matches the map, light or dark. It is grey where the line colour would blend into it: line 1 in Venice is white. A stop name is never placed underneath a shared vehicle marker.

- **The light map is warmer than Apple's.** `#F1E4CF` lies over all of it, with the blend mode `color` and half opacity, under everything of ours. The bright blue water (`#BDE8F9`) becomes `#D3E2E0` and the ground (`#F7F7EF`) `#FBF6EA`, close to the colours of the panel. Lightness stays as it is, and so does the contrast of the names on the map: for six names in Venice it changed by at most 0.05 to 1. The 3D buildings of the tilted map keep Apple's grey. In dark mode the map stays as it is: the same tone made the names on the water harder to read.

  Decided in December 2026 with a release build on a simulator of the iPhone 18 Pro Max: 24 seconds of scripted pan and zoom between zoom 11 and 16.5, five runs with the tone and five without, in alternation. Median, with the lowest and highest run:

  | | Hitches without, ms/s | Hitches with, ms/s | CPU | Memory at the end |
  | --- | --- | --- | --- | --- |
  | Rome, 6,500 stops | 0.73 (0.00 to 1.39) | 0.69 (0.00 to 3.59) | 37.1%, then 37.7% | 376 MB, then 387 MB |
  | Venice, 700 stops | 3.65 (2.78 to 4.88) | 3.62 (2.21 to 3.95) | 29.7%, then 30.0% | 231 MB, then 258 MB |

  The limit was 1 ms/s more. The medians do not differ, but on a busy Mac the runs spread more than that limit. These are hitches of the main thread: a simulator shows neither the work of the GPU nor the frame rate or the battery use of a phone. That still has to be measured on one.
- **On foot, live guidance tilts the map** by 45 degrees. It turns with the route, never with the compass: the way to go points up, and the traveller is at three quarters of the height that the panel leaves free. With each position the camera moves for one second at a constant speed, and a finger on the map stops it at once. In every other stage and on every other page the map is flat with north at the top. With "Reduce motion" it is flat on foot too. The compass is hidden, because it would lie under the buttons over the map.
- The path of a walk stays dark grey and dotted. On the tilted map it runs behind the 3D buildings, which cannot be switched off and are grey or pink, and a lighter grey would disappear there.

## Space

- Blocks have a margin of 12 points to the edge of the panel, 6 points between them, and corners of 18 points. A badge has corners of 8 points, a label of 7. The corners of the sheet are those of the system.
- Inside a block, content has a margin of 12 points on the left, 14 on the right, and at least 7 above and below. Rows joined by a rail have no vertical inset.
- Every tap target is at least 44 by 44 points ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- The column is 340 points wide on a phone in landscape and 380 elsewhere, 8 points from the edges. In an iPad window it starts below the window controls (`containerCornerOffset`): if the controls covered the back button, a second tap on it would close the app. Choose the container by size class, never by device ([HIG Layout](https://developer.apple.com/design/human-interface-guidelines/layout)).

## Buttons and symbols

- In a bar and over the map, use system buttons with their glass. In a list, use a plain text row, or a `.borderless` button at the end of the row. Use `.bordered` only in a `Notice`. The saved places, and the time and the options of a search, are capsules on the accent ground. Each page has at most one `.glassProminent` button, in the accent colour, for the action people came for ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- Use SF Symbols in one colour. In the row of a place, a setting or an action, the symbol has a square on the accent ground behind it, so that the names line up. The square stops growing at `xxxLarge`: at the largest size it took a third of the row from the name. Elsewhere it has no frame of our own ([HIG SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols)). A symbol in a bar has a label.
- `dot.radiowaves.up.forward` is only for real-time data: a time or the vehicle layer. `exclamationmark.triangle.fill` is only for operator alerts, and `exclamationmark.circle` is for our own failures. Both can be on the attention ground, and the symbol tells them apart.
- A prediction that has not been confirmed for two minutes has no symbol and no label, and its delay becomes "era +3 min" (was +3 min). `Delay` derives this from the time of the response, so that no page can forget it.

## Live Activity

The Live Activity of live guidance follows Apple's [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities) guidelines. It must be readable at a glance from arm's length, from top to bottom.

- **Use the system background, font, corners and margins.** Do not add colours or tints, not even for a line. The Always-On display and the night mode of StandBy remove the colours, and "4L VENEZIA" is what the front of the vehicle displays.
- All text is `.primary` and at least medium: the title is `title3`, semibold, the number `title2`, bold, the clock time `headline` and the rest `subheadline`. Words, not a symbol, show whether a time is real-time: "+3 min" or "da orario" (scheduled).
- **On the lock screen iOS clips a Live Activity taller than 160 points.** Text first shrinks to 70%, then the last lines give up their space. At accessibility sizes iOS allows more height, so only the line above the title is omitted: the last lines can contain the instruction ("Se arriva, sali": if it comes, get on). The text grows no further than `accessibility2`.
- The Dynamic Island shows a symbol, and a number above its unit. "5" alone could be minutes or stops, and iOS leaves about 20 points for the text next to the camera.
- **In the expanded Dynamic Island iOS draws at most 160 points and clips the corners**, even through a letter. With larger text the island grows without showing more. The text therefore has an extra side margin of 8 points, and falls back to the default size when the larger size does not fit.
- Only the system animates content, and no number counts up or down by itself.

## Motion and haptics

- Rows change in place, without an animation, because they do so every 30 seconds ([HIG Motion](https://developer.apple.com/design/human-interface-guidelines/motion)). A list that can lose rows at its top has `remembersScroll`, which keeps the first visible row in position. The panel, menus and pages use the system animations, also with "Reduce motion".
- A list can scroll programmatically only to a row of a `ForEach` that creates one view per row. The journey page does this when a tap on a leg lowers the panel, so that the edge of the panel does not hide the leg.
- The live guidance page is the only page that moves the panel or the list without a tap from the traveller. When the traveller must act now, or the required action changes, a low panel rises to half height and the list scrolls back to the beginning of the instruction. The list also scrolls back there after each correction by the traveller, after the choice of a journey and after "Annulla" (undo), because the control that was tapped is below the instruction, often by the height of the panel. When the traveller has to choose another journey, the list scrolls only as far as needed to show the first one, so that the explanation above it stays visible.
- A low panel only looks low: its page extends below the edge of the screen (`RootView`). When the list had no room for its rows, a row that changed kept its old height and was clipped when the panel rose. This happened to the first row of the home page in 9 of 14 attempts, and never since the fix. While the keyboard is visible, the system shows a low sheet at full height but does not change its detent. A page must therefore read its appearance from `isPanelLow` and `isMapInSight`, not from the router.
- Haptics are for a rare event that the traveller waits for, never for a refresh ([HIG Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)). Adding a stop to the favourites triggers one. In live guidance, each alert triggers a warning haptic, and a light haptic marks a turn, a new walking route, boarding and arrival at the alighting stop.

## Icon

The Riviera icon shows five curved lines in different colours and three white stops on a diagonal bar. `App/Resources/AppIcon.icon` is the Icon Composer document for both light and dark appearances. Its two SVG layers are flat because the system adds light, shadow and glass ([HIG App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)). Xcode generates the sizes for iPhone and iPad from this document.

To export the dark icon without opening Icon Composer, run the following command. For the light icon, replace `Dark` with `Default`.

```
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" App/Resources/AppIcon.icon \
    --export-image --output-file icon.png --platform iOS --rendition Dark --width 512 --height 512 --scale 1
```

## Never

- A tint for something that is not a line, or a colour of our own for a line.
- A block in full colour for something that does not require action at once.
- A large graphic or a pattern that takes space from information, a yellow ground, or a strong blue one. Ours: the project owner rejected them in the first mockups.
- A card inside a card, a shadow, a gradient.
- Glass on content, or the clear variant of glass.
- Grey for a time in the future, or colour without a word or a symbol.
- A custom control where the system has one.

## Not settled yet

- **The warm tone of the map on a phone**: the frame rate, the work of the GPU and the battery use (see [Map](#map)).
- **VoiceOver by ear**: the UI tests check that each row has a label and the contrast of its text, but nobody has listened to the new rows yet.

## Checks before a page is finished

Look at the page in light and dark mode, at low, half (or a third) and full height, on a phone in landscape, at the largest text size, and with "Increase contrast", "Bold Text" and "Reduce transparency". Look at it with these lines, because they are the difficult ones: a white line (1 in Venice), a line without a colour (a train), a very bright one (12 in Venice), a red one with a delay, and a stop where all lines have the same colour (Mestre Centro).
