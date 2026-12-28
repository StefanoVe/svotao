---
name: svotao-design
description: The design language of the Svotao iOS app, with the diary as its base. Use BEFORE creating or changing any SwiftUI screen, sheet, row, card, form, empty state, button, icon, colour or user-facing text in apps/svotao-ios (app or widgets), even when the request is about a feature and never mentions design. Also use to review or redo a Svotao screen, or when delegating UI work to a subagent. Not for the Angular client in apps/svotao-p2p-share-client.
---

# Svotao design language

Every Svotao screen looks like a page of the diary. Build it that way the first time, so nobody has to ask for a second pass "based on the diary".

The code is the reference, this file is the map. Paths are relative to `apps/svotao-ios/Svotao/`. If the two disagree, follow the diary's code and fix this file in the same change.

## Before writing a view

1. Say in one sentence what the screen is for. That decides what goes in its first card.
2. Open the diary file closest to it:

| You are building | Start from |
| --- | --- |
| A screen with a main number | `Features/Diary/GoalCardView.swift` |
| Three comparable amounts | `Features/Diary/MacroTilesView.swift`, `TargetAmountTilesView` |
| A row with a value and a quick action | `Features/Diary/WaterCardView.swift` |
| A row for a meal | `Features/Diary/MealCardView.swift` |
| An editor or a form | `Features/Diary/EntryEditView.swift`, `Features/Settings/TargetsView.swift` |
| A menu of destinations and switches | `Features/Settings/SettingsView.swift` |
| A destructive screen | `Features/Settings/EraseAllView.swift` |
| A detail page | `Features/Diary/DailyBreakdownView.swift` |

3. Look in `DesignSystem/` before drawing anything. Extend a shared component instead of making a near copy.

## Anatomy of a screen

- `List` with `.diaryScreenStyle()`: inset grouped, compact spacing, blue header gradient. The modifier is the only place that sets these. A `List` or `Form` without it is a defect. Add `DiaryHeaderBackground()` by hand only when there is no list, for example a loading state.
- Large title for a page, inline title for a sheet. A status line goes in `.navigationSubtitle`, as in the diary.
- The first card carries the main fact: headline, large number, one line of status, gauge ring on the right. A page with no main fact starts with its rows; do not invent a hero.
- Then sections, most used first. Give a section a header only when it groups several rows or needs a name.
- Do not nest cards. The one inner surface is the tile: `tertiarySystemGroupedBackground`, 18 pt continuous corners.

## Components

| Need | Use |
| --- | --- |
| Row that navigates, or label of a `Toggle` or `DatePicker` | `SettingsRow(title, detail:, systemImage:, tint:)` |
| Row that performs an action | `Button` with `SettingsActionLabel` |
| Round icon | `SettingsIcon`, or `GaugeIcon` inside a ring |
| Main confirm action of an editor | `SettingsPrimaryButton` in `.safeAreaInset(edge: .bottom)` |
| Whole number entry | `WholeNumberField` |
| Progress towards a goal | `GaugeRing`, `SegmentedGaugeRing`, `GlassProgressBar` |
| Problem that stays until it is solved | `SettingsNotice` in the card it is about |
| Error on a field | `FieldError` right under the field |
| Result of an action | `.inlineFeedback($feedback)`, never an alert |
| Undo of a deletion | `.undoBanner` |
| Explanation most people skip | `InfoButton` |
| Icon-only standard action | `SvotaoButton(.action)` |
| Food icon | `FoodCategoryIconView` |

The `Settings` prefix is historical: these components are for every screen.

## Colour: one meaning each

| Colour | Means |
| --- | --- |
| Accent | Ordinary icons, actions, selection |
| `RingProtein`, `RingCarbs`, `RingFat` | That macronutrient, nothing else |
| `MealSlot.tint` | That meal, nothing else |
| `Color("Warning")` | Something needs attention, always with an icon |
| `.red` | Destructive. The snack tint is also red: it comes from `MealSlot.tint` and stays on meal icons |
| `.primary` badge with inverted icon | Calories, the main figure of a card |
| `.secondary` | Details, units, disabled |

No new colours to tell rows apart: icon and title do that. No hex values in views; a new colour is a colour set with light, dark and high contrast variants. `glassEffect` belongs to rings, bars and system chrome, never to cards.

## Type and numbers

- Text styles only, never a fixed point size for text.
- Card title `.headline`. Main number `.largeTitle.bold()`, its unit or target `.title2.weight(.semibold)` in secondary, right next to the number. Tile number `.title3.bold()`.
- Row title `.subheadline.weight(.semibold)`, detail `.caption` secondary. Meal rows use `.headline` and `.subheadline`.
- `.monospacedDigit()` on every number that changes. Format numbers with `format:` or `.formatted()`.
- Set fonts on the text, not on a `Section`: there it also shrinks the header.

## Behaviour

- A row that leads somewhere shows its current state in the detail ("Disattivati", "2 attivi", "Da configurare"), so people do not have to open it to know.
- Values are edited where they are shown, and rings follow the draft live.
- Save is a capsule at the bottom, not a toolbar item. "Annulla" stays in the toolbar of a sheet. On a pushed page show Save only when something changed and the keyboard is closed.
- A number pad needs a "Fine" button: `String(localized: "common.done", defaultValue: "Fine")`.
- A destructive screen lists exactly what will be lost, offers the way to save it, then asks for confirmation. Check the list against the code that deletes.
- An empty state says what the thing is for and has the button that creates the first one.
- Notices never flash while state is loading: use an optional until it is known.
- Motion is `.snappy`, and `nil` with Reduce Motion.

## Words

- Italian first, sentence case, short, concrete. Say what happens: "Salva obiettivi", not "Conferma".
- No em dashes, no exclamation marks, no filler. A detail that repeats the title gets deleted.
- Never shorten a privacy, health or licence text for looks.
- Every string goes in `Resources/Localizable.xcstrings` with `it` and `en`. A `LocalizedStringKey` parameter localizes a literal; a plain `String` parameter (`detail:`, `SettingsNotice`, `FieldError`, `InlineFeedback`) needs `String(localized:)`.
- One Italian word can need two English ones ("Fine" is "End" and "Done"): then use a named key with `defaultValue`.

## Accessibility

- At `dynamicTypeSize.isAccessibilitySize`, side by side content becomes a vertical stack. A row with a field stacks too, otherwise words break into syllables.
- Touch targets of 44 pt or more, with `contentShape`.
- Decorative icons and rings are hidden; a card reads as one sentence with its value and state.
- State is never colour alone.
- Interactive rows get a stable identifier, `area.element`, such as `settings.targets`. UI tests use identifiers, because labels contain live state.

## Before calling it done

1. Build, then look at real screenshots next to the diary: light, dark, and an accessibility text size. Set dark with `xcrun simctl ui <id> appearance dark` and check that the picture really is dark.
2. Look at the states too: empty, filled, error, keyboard open, scrolled to the end.
3. Check that no floating button covers text, units touch their numbers and section headers match in size.
4. Remove one thing that does not earn its place.
5. Show the screenshots to the user.

For a question this file does not answer, use the `apple-design` skill for the platform rule, then express the answer with the components above. The result must still look like the diary.

## When delegating

Subagents do not load this skill by themselves. Put this in their prompt: "Read `.claude/skills/svotao-design/SKILL.md` first and follow it". Name the diary file to start from, the files they own, and the no-comments rule.
