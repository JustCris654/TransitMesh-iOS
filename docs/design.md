# Design

The app uses the Liquid Glass of iOS and follows Apple's Human Interface Guidelines. A new screen starts from the parts of the system. What is ours is only what the system does not have: the badge of a line, the time of a departure, the line of the stops. "HIG" links to the page behind a rule, "ours" marks a decision of this project and says why.

## Layers

| Layer | What | Material |
| --- | --- | --- |
| Map | The content, always there | None |
| Panel | Sheet on a phone held upright, floating column elsewhere | Glass of the system |
| Bars and menus | Back, title, one menu for each page | Glass of the system, on its own |
| Rows | What people read | Thick material on the glass, the fill of the system on a full sheet |

- Glass is for controls and navigation, never for content ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). No `glassEffect` on a row, a badge or a card, and no glass on glass ([WWDC25 219](https://developer.apple.com/videos/play/wwdc2025/219/)).
- The sheet has no background of ours: `presentationBackground` hides the glass ([WWDC25 323](https://developer.apple.com/videos/play/wwdc2025/323/)). It floats at low and half height, and iOS makes it opaque at full height.
- The only `glassEffect` of the app is the column, because before iOS 27 no container of the system floats beside a map. Only the regular variant. `presentationPlacement(.leading)` of iOS 27 gives a sheet on the left with the three heights: to be tried again when that is the minimum, because in December 2026 it became opaque at full height and dimmed the map.
- **Rows have the thick material while they are on glass.** The fill of the system is a thin grey there: over the lagoon a small clock had 3.7:1. The guidelines give the thicker materials to text that needs contrast ([HIG Materials](https://developer.apple.com/design/human-interface-guidelines/materials)). `PanelList` does it for every page.
- A message over the map, such as stops that are missing, is content: the regular material, not glass.
- Text of ours directly on the glass is `Color.primary`: the grey of a footer is lost over a coloured map. The titles of the sections are prominent, as in the panel of Apple's maps, because their usual grey has 3:1 there. `PanelList` does it for every page.

## Pages

- A page is a `PanelList` with a title, a subtitle and at most one menu at the right. No `ScrollView`: a list gives separators, swipes, keyboard and VoiceOver.
- Two sections at most before the content that people came for. Several alerts are one row that opens.
- A bar has a short title ([HIG Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)). A name that the bar cuts is also the first row, because its end tells two stops of the same street apart. `CutTitle` measures it: beside two buttons a column has room for about 14 capital letters, a phone held upright for 20.
- A page with data or with a subtitle has `pageTitle`, not `navigationTitle`: while the updates fail, the subtitle becomes the age of the data. The row that explains the failure is at the top of the list, and a trip opens far below it. Never `navigationSubtitle`: with large text iOS 27 breaks the bar of the second stop in a row.
- **The search field is in the bar**, in the place of the title, as in the panel of Apple's maps: a low panel shows nothing else. It is the field of the system (`UISearchTextField`), because `searchable` puts it under the title or at the bottom of a phone. What is chosen or set often comes under it as one line of chips.
- What a page of a place can start (a journey to it, or from it) is in the bar at the bottom, in words: over the content it would come before the departures, and two symbols would not tell the ends of a journey apart. A low panel has the room of one bar, so there it is hidden.
- The wheels of a time are those of UIKit, because a `DatePicker` has the value of a wheel only when it rests, and does not tell that it still turns: who flicks it and confirms at once has seen where it goes, so the sheet waits for it.
- Actions of a row are swipes and a context menu, and the same action exists on the page that the row opens.
- A row that changes the journey under way asks first, in the popover of the system at that row ([HIG Action sheets](https://developer.apple.com/design/human-interface-guidelines/action-sheets)). Ours: the question names what was touched, because the rows can move under the finger, and its button is not where the row was.
- Rows that open a page have the arrow of the system ([HIG Lists](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables)), except departures, journeys and stops of a trip. Ours: there a time is at the right edge, and an arrow on each row would take its place.
- "Back" gives the focus of VoiceOver to the row that has opened the page, as the eye finds its place again: a row that opens a page has `getsFocusBack`. By itself the system puts it on the button at the start of the bar, or on the handle of the sheet.
- A page to read opens at full height, a page of a place at half height ([HIG Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)). One sheet at a time. A small choice, such as a time, is a popover next to its button where there is room ([HIG Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers)), and elsewhere a sheet of the page.
- Nothing to show: `ContentUnavailableView` through `Notice`. Loading: rows of the final shape, redacted.

## Filters and choices

- Order and lines are one menu in the bar. Choices that exclude each other are a `Picker`, the others are `Toggle`s that keep the menu open ([HIG Pop-up buttons](https://developer.apple.com/design/human-interface-guidelines/pop-up-buttons)). Coloured chips over the list were removed: a station has tens of lines, and they took the place of a departure.
- What a filter hides is said in words over the list, with the way back: "Solo T1", "Mostra tutte". The symbol in the bar also takes the accent colour. Only the traveller ends a filter.
- What the map shows is a menu over the map, next to the button of the position. Its symbol takes the accent colour while the map is not the usual one, and VoiceOver says what is changed.
- The label of a menu must not change while it is open: another symbol makes the button again and closes it.
- A menu is a view of its own that does not know the clock of its page. One that is made again while it is open loses the tap of a finger that is on it: in the time of the journeys 5 of 30 slow taps, and none since then.

## Text

- Text styles only, never a size. Regular, medium, semibold and bold, nothing lighter ([HIG Typography](https://developer.apple.com/design/human-interface-guidelines/typography)).

| Text | Style |
| --- | --- |
| Minutes of a departure, clocks of a journey | `title3`, semibold, digits of one width |
| Direction, stop | `body`; bold for the stop of the traveller |
| Clock, delay, next times, number of a train | `footnote` |
| Badge of a line | `subheadline`, bold |
| Instruction of the guidance | `title2`, semibold, `largeTitle` when the traveller has to act now |
| Its number, or the name of the stop | `largeTitle`, bold |

- **A time that is still to come is always `.primary`.** Small and large tell times apart, not grey.
- **The only grey is `.quiet`**, for what can be skipped (town, operator, the prompt of the search) and for what is over (a stop already passed, a journey that has left, a canceled time). Never `.secondary`: it has 4:1 on white and 3.5:1 on glass, less than the 4.5:1 of the guidelines ([HIG Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)), it often does not follow "Increase contrast", and it takes the blue of a link. Some parts of the system use the same grey by themselves: the description of a `ContentUnavailableView`, the value of a `LabeledContent` or of a `Picker` on a full sheet. They get `.quiet` too, or `Color.primary` when they are what people look for.
- At accessibility sizes a row becomes vertical: line, direction, time, the rest. `PairLayout` does it for a row with two sides. The row of a place does it from `xxLarge` on, and has as many lines as its name and its town need: the campus of the university of Padua that is in Conegliano looked like Padua.
- Nothing is wider than its row: a list puts it in the middle and cuts both sides without a sign, so that "11 h 14 min" reads as "1 h 14 min". `fixedSize` only for what is always short, or inside a `ViewThatFits` that ends with a form that can break.
- An age is never a clock ("3 min fa"): the clock of the phone can be another than the one of the stop.

## The line of a journey

The rows of a journey are joined by one line, and the map draws the same three: **dots** on foot, **dashes** on the own vehicle, a **whole line** in the colour of the line on public transport, grey on a shared vehicle. So the ways that the traveller makes by themselves are broken and grey, and nobody takes their own bicycle for a line. The place where the vehicle is left has a filled ring, as a stop.

## Colour

- The accent colour is for what can be tapped, and for a filter that is on. No tint for decoration ([HIG Color](https://developer.apple.com/design/human-interface-guidelines/color)).
- Three colours have a meaning, always with a word or a symbol: `live`, `late` (early too, because an early run can be missed), `canceled`. They have a variant for "Increase contrast".
- The colours of the lines come from the feeds, only inside a badge and on the line of the stops. The text of a badge is computed when the feed gives less than 4.5:1.

Lowest contrasts measured on screenshots at half height (December 2026, iOS 27):

| Text | Map in light | Satellite, light | Map in dark | Satellite, dark |
| --- | --- | --- | --- | --- |
| `live`, `late` | 5.3 | 5.4 | 8.0 | 7.7 |
| `.quiet` on a row | 5.3 | not measured | 6.6 | not measured |

### On the map

| What | Look |
| --- | --- |
| Stop | A dot, from zoom 15 an icon, light on the colour of its means. Stations are square |
| Vehicle of the public transport | A capsule in the colour of its line, as the badge in the lists, with a tip where it goes. Without room, or from far away, an arrow |
| Shared vehicle, station of shared vehicles | A capsule, dark on light: the kind, and how many there are |
| Parking place of the own vehicle | The marker of the system in grey, with the sign of a parking place. None where no such place is known |

The edge of a mark is that of the map, light or dark, and grey where the colour of the line would vanish in it: line 1 in Venice is white. A name of a stop never goes under a shared vehicle.

## Space

- Margins, insets and corners are those of the list and of the sheet. Do not set them, except: sections are compact, and rows joined by a line have no vertical inset.
- Everything that can be tapped is at least 44 by 44 points ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- The column is 340 points wide on a phone on its side and 380 elsewhere, 8 points from the edges. In a window of an iPad it starts under the window controls (`containerCornerOffset`): over "back" a second tap would close the app. The container follows the size classes, never the device ([HIG Layout](https://developer.apple.com/design/human-interface-guidelines/layout)).

## Buttons and symbols

- In a bar and over the map: buttons of the system with their glass. In a list: a plain row with a text, or `.borderless` at its end. `.bordered` only in a `Notice`. At most one `.glassProminent` for each page, for the action people came for ([HIG Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)).
- SF Symbols, one colour, without a frame of ours ([HIG SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols)). A symbol in a bar has a label.
- `dot.radiowaves.up.forward` is only for what is live, a time or the layer of the vehicles, `exclamationmark.triangle.fill` only for alerts of an operator, `exclamationmark.circle` for our own failures.
- A prediction that nobody has confirmed for two minutes has no symbol and no colour, and its delay becomes "era +3 min". `Delay` decides it from the moment of the answer, so that no page can forget it.

## On the lock screen

The card of the guidance follows the page of Apple for [Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities): one glance at arm's length, from the top to the bottom.

- **Background, corners and margins of the system.** No colour of ours, also none for a line: on a display that is always on and in the night mode of StandBy the colours go, and "4L VENEZIA" is what stands on the front of the vehicle.
- All of it is `.primary` and at least medium: title `title3`, semibold, the number `title2`, bold, the clock `headline`, the rest `subheadline`. What is live has no symbol here but its words, "+3 min" or "da orario".
- **iOS cuts a card that is higher than 160 points.** First a text shrinks to 70 %, then the last lines give way. At accessibility sizes iOS leaves more room: only the line over the title goes, because the last lines can be the instruction ("Se arriva, sali"), and the text grows no further than `accessibility2`.
- In the island a symbol, and the number over its unit: "5" alone could be minutes or stops, and iOS leaves the text next to the camera about 20 points.
- **In the open island iOS draws 160 points and cuts the corners**, also through a letter, and with larger text it grows without showing more. So the words keep 8 points more from the sides, and have the usual size when the larger one does not fit.
- Nothing moves but what the system moves, and nothing counts by itself.

## Motion and haptics

- Rows change in place, without an animation: they do it every 30 seconds ([HIG Motion](https://developer.apple.com/design/human-interface-guidelines/motion)). A list that can lose rows at its top has `remembersScroll`, which keeps the first visible one where it is. Panel, menus and pages move as the system moves them, also with "Reduce motion".
- A list scrolls by itself only to a row of a `ForEach` with one view for each row. An open journey does it when a tap lowers the panel, so that the leg is not under its edge.
- The guidance is the only page that moves by itself: when the traveller has to act now, or to do something else than a moment ago, a low panel rises to half height and the list goes back to the beginning of the instruction. It also goes back there after each answer of theirs, after the choice of a journey and after "Annulla": what they touched stands under the instruction, often a panel lower. When they have to choose another journey it goes only as far as the first one needs, so that what has happened stays over it.
- A low panel only looks low: its page goes on under the edge of the screen (`RootView`). In a list without room for its rows, one that changed kept its old height, and was cut when the panel rose: the first row of the home 9 times of 14, and never since then. For the keyboard the system shows a low sheet at full height and keeps its detent: a page asks `isPanelLow` and `isOnGlass` how it looks, not the router.
- Haptics are for a rare event that the traveller waits for, never for a refresh: a stop that becomes a favourite, and in the guidance a warning with each alert and a light touch at a corner, when the traveller gets on and at the stop to get off ([HIG Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)).

## Icon

`App/Resources/AppIcon.icon`, in the format of Icon Composer: a mesh of three lines and three stops, without letters. The layers are flat SVG files, because light, shadow and glass are of the system ([HIG App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)). To see the variants without opening the tool:

```
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" App/Resources/AppIcon.icon \
    --export-image --output-file icon.png --platform iOS --rendition Dark --width 512 --height 512 --scale 1
```

## Never

- A background of ours under a page, a card inside a card, a shadow, a gradient.
- Glass on content, or the clear variant.
- Grey for a time, colour without a word.
- A control made by hand when the system has one.

## Before a page is finished

Look at it over a map in light and in dark, at low, half and full height, on a phone on its side, at the largest text size, and with "Reduce transparency" and "Increase contrast".
