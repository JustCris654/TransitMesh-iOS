# Design

The app uses the system's Liquid Glass design and follows Apple's Human Interface Guidelines. Every new screen starts from system components. We build our own only where the system has none: the line badge, the departure time and the line that connects the stops of a trip or journey. "HIG" links to the guideline behind a rule. "Ours" marks a decision of this project and gives the reason.

## Layers

| Layer | What | Material |
| --- | --- | --- |
| Map | The content, always visible | None |
| Panel | Sheet on a phone in portrait, floating column elsewhere | System glass |
| Bars and menus | Back button, title, one menu per page | System glass, applied automatically |
| Rows | What people read | Thick material on glass, the system fill on a sheet at full height |

- Glass is for controls and navigation, never for content ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). Do not use `glassEffect` on a row, a badge or a card, and do not stack glass on glass ([WWDC25 219](https://developer.apple.com/videos/play/wwdc2025/219/)).
- The sheet has no custom background, because `presentationBackground` hides the glass ([WWDC25 323](https://developer.apple.com/videos/play/wwdc2025/323/)). The sheet floats at low and half height, and iOS makes it opaque at full height.
- The column is the only `glassEffect` in the app, because before iOS 27 the system has no container that floats beside a map. Use only the regular variant. In iOS 27, `presentationPlacement(.leading)` places a sheet with the three heights on the left. Test it again when iOS 27 is the minimum version: in December 2026 the sheet became opaque at full height and dimmed the map.
- **Rows use the thick material while they are on glass.** The system fill is a thin grey there: over the Venetian lagoon, a small clock time had a contrast of only 3.7:1. The guidelines recommend thicker materials for text that needs contrast ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). `PanelList` applies the material on every page.
- A message over the map, for example that stops are missing, is content. It uses the regular material, not glass.
- Our own text directly on the glass is `Color.primary`, because the grey of a footer is illegible over a coloured map. Section headers are prominent, as in the panel of Apple Maps, because their default grey has a contrast of 3:1 there. `PanelList` sets the header style on every page.

## Pages

- A page is a `PanelList` with a title, a subtitle and at most one menu on the right. Do not use a `ScrollView`: a list provides separators, swipe actions, keyboard support and VoiceOver.
- Put at most two sections before the content that people came for. Several alerts share one expandable row.
- Keep bar titles short ([HIG Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)). When the bar truncates a name, repeat it in full as the first row, because the end of the name distinguishes two stops on the same street. `CutTitle` measures whether it fits: next to two buttons there is room for about 14 capital letters in a column and 20 on a phone in portrait.
- A page with data or a subtitle uses `pageTitle`, not `navigationTitle`. While updates fail, `pageTitle` replaces the subtitle with the age of the data. The row that explains the failure is at the top of the list, and a trip page opens scrolled far below it. Never use `navigationSubtitle`: when one stop page replaces another, iOS 27 lets the subtitle grow with large text until it pushes the title out of the bar.
- **The search field is in the bar**, in place of the title, as in the panel of Apple Maps, because a low panel shows only its bar. It is the system field (`UISearchTextField`): on a phone, `searchable` puts the field below the title or at the bottom. On the home page the saved places (Casa, Lavoro and the favourite stops) appear below the field as a single line of chips.
- A place is the group of stops that a traveller sees as one. On its page, the actions that plan a journey to or from it are text buttons in the bottom bar. Above the content they would push the departures down, and two symbols alone would not distinguish destination from origin. A low panel has room for only one bar, so the bottom bar is hidden there.
- The time wheels use the UIKit date picker, because a SwiftUI `DatePicker` updates its value only when the wheel stops, and does not report that the wheel is still spinning. A traveller who flicks the wheel and confirms at once has already seen where it is heading, so the sheet waits for it to stop.
- Row actions are swipe actions and a context menu. The same action is also available on the page that the row opens.
- A row that changes the journey in progress asks for confirmation first, in the system popover anchored to that row ([HIG Action sheets](https://developer.apple.com/design/human-interface-guidelines/action-sheets)). Ours: the question names the journey that was tapped, because rows can move under the finger, and the confirmation button does not appear where the row was.
- Rows that open a page have the system disclosure indicator ([HIG Lists](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables)), except departures, journeys and the stops of a trip. Ours: those rows show a time at the right edge, and an indicator on each row would take its place.
- "Back" returns the VoiceOver focus to the row that opened the page, just as a sighted traveller finds that row again. Every row that opens a page therefore has `getsFocusBack`. By default the system moves the focus to the button at the start of the bar, or to the grabber of the sheet.
- A page for reading opens at full height, a page about a location on the map at half height ([HIG Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)). Show one sheet at a time. A small choice, such as a time, opens in a popover next to its button where there is room ([HIG Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers)), and otherwise in a sheet presented by the page.
- When there is nothing to show, use `ContentUnavailableView` through `Notice`. While loading, show redacted rows with their final shape.

## Filters and choices

- One menu in the bar holds the sort order and the line filter. Mutually exclusive choices are a `Picker`. The others are `Toggle`s that keep the menu open ([HIG Pop-up buttons](https://developer.apple.com/design/human-interface-guidelines/pop-up-buttons)). We removed the coloured chips above the list: a station has dozens of lines, and the chips took the space of a departure.
- When a filter hides rows, a label above the list says so, next to a button that clears the filter: "Solo T1" (only T1), "Mostra tutte" (show all). The symbol in the bar also takes the accent colour. Only the traveller can clear a filter.
- The map layers are in a menu over the map, next to the location button. The menu symbol takes the accent colour while the layers differ from the default, and VoiceOver reads what has changed.
- Do not change the label of a menu while the menu is open: a different symbol recreates the button and closes the menu.
- Make each menu a separate view that does not depend on the clock of its page. If a menu is recreated while it is open, it loses a tap that is in progress. The time menu of the journey list lost 5 of 30 slow taps this way, and none since the fix.

## Text

- Use text styles only, never a fixed size. Use regular, medium, semibold and bold, nothing lighter ([HIG Typography](https://developer.apple.com/design/human-interface-guidelines/typography)).

| Text | Style |
| --- | --- |
| Minutes to a departure, clock times of a journey | `title3`, semibold, monospaced digits |
| Direction, stop | `body`; bold for the traveller's stop |
| Clock time, delay, next departures, train number | `footnote` |
| Line badge | `subheadline`, bold |
| Live guidance instruction | `title2`, semibold; `largeTitle` when the traveller must act now |
| Number in the instruction, or the stop name | `largeTitle`, bold |

- **A time in the future is always `.primary`.** Distinguish times by size, not by grey.
- **The only grey is `.quiet`.** Use it for what can be skipped (town, operator, the search prompt) and for what is over (a stop already passed, a journey that has left, a canceled time). Never use `.secondary`. Its contrast is 4:1 on white and 3.5:1 on glass, below the 4.5:1 of the guidelines ([HIG Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)). It often does not follow "Increase contrast", and inside a link it turns blue. Some system components use the same grey by default: the description of a `ContentUnavailableView`, and the value of a `LabeledContent` or a `Picker` on a sheet at full height. Set those to `.quiet` too, or to `Color.primary` when they are what people look for.
- At accessibility sizes a row becomes vertical: line, direction, time, then the rest. `PairLayout` does this for a row with two sides. A row for a stop or an address uses the vertical layout from `xxLarge` upwards, and its name and town take as many lines as they need. When they were truncated, the campus of the University of Padua in Conegliano looked as if it were in Padua.
- Nothing may be wider than its row. A list centres content that is too wide and clips both sides without any indication, so that "11 h 14 min" reads as "1 h 14 min". Use `fixedSize` only for content that is always short, or inside a `ViewThatFits` whose last option can wrap.
- Show an age as elapsed time ("3 min fa", 3 minutes ago), never as a clock time: the clock of the phone can differ from the local time at the stop.

## Journey line

One line connects the rows of a journey, and the map uses the same three patterns: **dots** for walking, **dashes** for the traveller's own vehicle, and a **solid line** for public transport and shared vehicles. The solid line has the colour of the public transport line, or is grey for a shared vehicle. The legs that travellers make on foot or with their own vehicle are therefore broken and grey, so that nobody mistakes their own bicycle for a public transport line. The place where the vehicle is parked has a filled ring, like a stop.

## Colour

- The accent colour is for what can be tapped and for an active filter. Do not use a tint as decoration ([HIG Color](https://developer.apple.com/design/human-interface-guidelines/color)).
- Three colours have a meaning, and always appear with a word or a symbol: `live`, `late` (also for early departures, because the traveller can miss them) and `canceled`. They have a variant for "Increase contrast".
- The line colours come from the feeds. In the panel, use them only inside a badge and on the line that connects the stops. When the text colour of the feed has a contrast below 4.5:1 on the badge, the app computes another one.

Lowest contrast ratios measured on screenshots with the panel at half height (December 2026, iOS 27):

| Text | Map, light mode | Satellite, light mode | Map, dark mode | Satellite, dark mode |
| --- | --- | --- | --- | --- |
| `live`, `late` | 5.3 | 5.4 | 8.0 | 7.7 |
| `.quiet` on a row | 5.3 | not measured | 6.6 | not measured |

### Map markers

| What | Appearance |
| --- | --- |
| Stop | A dot. From zoom 15, a symbol on a background in the colour of the mode of transport. The symbol is light in light mode and dark in dark mode. Stations are square |
| Public transport vehicle | A capsule in the colour of its line, like the badge in the lists, with a pointer in its direction of travel. An arrow when zoomed out or when there is no room |
| Shared vehicle, shared vehicle station | A capsule in neutral colours, without the colour of a mode: dark on light in light mode, light on dark in dark mode. It shows the type of vehicle and how many are available. A single vehicle outside a station has no number |
| Parking place of the traveller's own vehicle | The system marker in grey, with a parking symbol. No marker when the parking place is not known |

The border of a marker matches the map, light or dark. It is grey where the line colour would blend into it: line 1 in Venice is white. A stop name is never placed underneath a shared vehicle marker.

## Space

- Keep the default margins, insets and corners of the list and the sheet. Do not override them, except to make sections compact and to remove the vertical inset of rows joined by a line.
- Every tap target is at least 44 by 44 points ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- The column is 340 points wide on a phone in landscape and 380 elsewhere, 8 points from the edges. In an iPad window it starts below the window controls (`containerCornerOffset`): if the controls covered the back button, a second tap on it would close the app. Choose the container by size class, never by device ([HIG Layout](https://developer.apple.com/design/human-interface-guidelines/layout)).

## Buttons and symbols

- In a bar and over the map, use system buttons with their glass. In a list, use a plain text row, or a `.borderless` button at the end of the row. Use `.bordered` only in a `Notice` and for the chips of saved places. Each page has at most one `.glassProminent` button, for the action people came for ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- Use SF Symbols in one colour, without a frame of our own ([HIG SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols)). A symbol in a bar has a label.
- `dot.radiowaves.up.forward` is only for real-time data: a time or the vehicle layer. `exclamationmark.triangle.fill` is only for operator alerts, and `exclamationmark.circle` is for our own failures.
- A prediction that has not been confirmed for two minutes has no symbol and no colour, and its delay becomes "era +3 min" (was +3 min). `Delay` derives this from the time of the response, so that no page can forget it.

## Live Activity

The Live Activity of live guidance follows Apple's [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities) guidelines. It must be readable at a glance from arm's length, from top to bottom.

- **Use the system background, corners and margins.** Do not add colours, not even for a line. The Always-On display and the night mode of StandBy remove the colours, and "4L VENEZIA" is what the front of the vehicle displays.
- All text is `.primary` and at least medium: the title is `title3`, semibold, the number `title2`, bold, the clock time `headline` and the rest `subheadline`. Words, not a symbol, show whether a time is real-time: "+3 min" or "da orario" (scheduled).
- **On the lock screen iOS clips a Live Activity taller than 160 points.** Text first shrinks to 70%, then the last lines give up their space. At accessibility sizes iOS allows more height, so only the line above the title is omitted: the last lines can contain the instruction ("Se arriva, sali": if it comes, get on). The text grows no further than `accessibility2`.
- The Dynamic Island shows a symbol, and a number above its unit. "5" alone could be minutes or stops, and iOS leaves about 20 points for the text next to the camera.
- **In the expanded Dynamic Island iOS draws at most 160 points and clips the corners**, even through a letter. With larger text the island grows without showing more. The text therefore has an extra side margin of 8 points, and falls back to the default size when the larger size does not fit.
- Only the system animates content, and no number counts up or down by itself.

## Motion and haptics

- Rows change in place, without an animation, because they do so every 30 seconds ([HIG Motion](https://developer.apple.com/design/human-interface-guidelines/motion)). A list that can lose rows at its top has `remembersScroll`, which keeps the first visible row in position. The panel, menus and pages use the system animations, also with "Reduce motion".
- A list can scroll programmatically only to a row of a `ForEach` that creates one view per row. The journey page does this when a tap on a leg lowers the panel, so that the edge of the panel does not hide the leg.
- The live guidance page is the only page that moves the panel or the list without a tap from the traveller. When the traveller must act now, or the required action changes, a low panel rises to half height and the list scrolls back to the beginning of the instruction. The list also scrolls back there after each correction by the traveller, after the choice of a journey and after "Annulla" (undo), because the control that was tapped is below the instruction, often by the height of the panel. When the traveller has to choose another journey, the list scrolls only as far as needed to show the first one, so that the explanation above it stays visible.
- A low panel only looks low: its page extends below the edge of the screen (`RootView`). When the list had no room for its rows, a row that changed kept its old height and was clipped when the panel rose. This happened to the first row of the home page in 9 of 14 attempts, and never since the fix. While the keyboard is visible, the system shows a low sheet at full height but does not change its detent. A page must therefore read its appearance from `isPanelLow` and `isOnGlass`, not from the router.
- Haptics are for a rare event that the traveller waits for, never for a refresh ([HIG Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)). Adding a stop to the favourites triggers one. In live guidance, each alert triggers a warning haptic, and a light haptic marks a turn, a new walking route, boarding and arrival at the alighting stop.

## Icon

The Riviera icon shows five curved lines in different colours and three white stops on a diagonal bar. `App/Resources/AppIcon.icon` is the Icon Composer document for both light and dark appearances. Its two SVG layers are flat because the system adds light, shadow and glass ([HIG App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)). Xcode generates the sizes for iPhone and iPad from this document.

To export the dark icon without opening Icon Composer, run the following command. For the light icon, replace `Dark` with `Default`.

```
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" App/Resources/AppIcon.icon \
    --export-image --output-file icon.png --platform iOS --rendition Dark --width 512 --height 512 --scale 1
```

## Never

- A custom background under a page, a card inside a card, a shadow, a gradient.
- Glass on content, or the clear variant of glass.
- Grey for a time in the future, or colour without a word or a symbol.
- A custom control where the system has one.

## Checks before a page is finished

Look at the page over a map in light and dark mode, at low, half and full height, on a phone in landscape, at the largest text size, and with "Reduce transparency" and "Increase contrast".
