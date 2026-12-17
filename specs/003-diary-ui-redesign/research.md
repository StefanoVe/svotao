# Research: Diary UI Redesign (003)

**Date**: 2026-12-16 | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md)

This file resolves every open point of the Technical Context. Each item gives the Decision, the Rationale and the Alternatives considered. It is based on the code as of 2026-12-16 and on the `apple-design` skill's HIG pages (`.claude/skills/apple-design/references/hig/`). Citations use the skill's `file.md › Heading` form.

## What the code looks like today (baseline)

- `Features/Diary/DiaryDayView.swift`: a `List` with the old `DayHeaderView` (inside `ActiveEnergyLoader`) and the `WaterCard` in the first section, then `SuggestionsSection`, `RecurringCardsSection` and one `Section` per `MealSlot`. Each section has entry rows (tap opens the editor, swipe deletes), an "Aggiungi" row (`diary.addMeal.<slot>`) and a `CopyMealButton` row.
  - The toolbar has the **002 toolbar "+"**: `SvotaoButton(.add)`, id `diary.addFood`, added by 002 T031, which is **done**. It also has a `ToolbarItemGroup` with previous-day and next-day chevrons and a compact `DatePicker`.
  - `@Query private var allEntries: [DiaryEntry]` loads **every** entry and filters in memory.
- `Features/Diary/DiaryComponents.swift`: `DayHeaderView`, `MacroBar`, `WaterCard` (with an unfiltered `@Query` on `WaterLog`), `EntryEditView`, `QuantityField` and `NutrientSummary`.
- `DiaryDayView.swift` also defines `EntryRow`, `DiaryEntry.quantityDescription` and `MealSlot.localizedName`/`Identifiable`. **These helpers are used outside the Diary**: `LogFoodScreen`, `AddFoodSheet`, `AssistantView`, `RecipeEditorView`, `SuggestionsSection`, `RecurringCardsSection`, `RecurringMealList`, `RecurringMealEditor` and `CopyMealView`.
- `DesignSystem/DayRings.swift`: 002's ring header (002 T025, done). It is not used anywhere yet, because 002 T046 was skipped. It contains a `private struct Ring`, a track plus an arc with a darker second lap above 100%.
- `DesignSystem/Colors.xcassets`: `RingEnergy`, `RingProtein`, `RingCarbs` and `RingFat` (light, dark and increased-contrast values in 002 `contracts/ui-flows.md › Day header`), and `Warning`.
- `DesignSystem/SvotaoAction.swift`: the 002 symbol contract. It includes `.today` ("Oggi", text only), `.calendar` (no symbol, "the day title itself"), `.addToMeal`, `.more`, `.copyFromDay`, `.edit`, `.water` and `.waterAdd`.
- `Resources/Localizable.xcstrings`: source language `it` with **one** key. English for existing screens is 002 US6, which was **skipped**. Strings in code are Italian literals.
- Tests: Swift Testing (`@Test`) in `SvotaoKit/Tests/*` and `SvotaoTests`, and XCTest UI tests in `SvotaoUITests` launched with `-uiTesting`. The seed is in `SvotaoApp.swift` (`seedUITestProfile`). `AddFlowUITests.testPerMealAddForLunchOpensSheetTitledPranzo` taps `diary.addMeal.lunch`.
- `.specify/memory/constitution.md` is the unfilled template (see plan.md › Constitution Check).

---

## R1. Where the pure logic lives

**Decision**: New files in the existing **NutritionCore** target of SvotaoKit:

- `DaySummary.swift`: the day summary, the macro progress and the "left/over" state, the budget including active energy, the per-nutrient "stated" flags, and the status kind.
- `WeekStrip.swift`: week start under the calendar's `firstWeekday`, the 7 days, week offsets, the day title kind (today, yesterday, other), and the marker set from entry days.
- `MealCardSummary.swift`: the meal kcal, the distinct thumbnail items capped at 3, and "+N".
- `Monogram.swift`: the initial letter, or the symbol fallback, and a stable palette index.

Every API takes an injected `Calendar` and plain values (`Date`, `Double`, `Nutrients`, `UUID`/`String`). Nothing returns user-facing strings: the app formats and localises. The tests are new files in `SvotaoKit/Tests/NutritionCoreTests/` and run with `npx nx run svotao-ios:test-kit` on macOS.

**Rationale**:
- CLAUDE.md puts pure logic in SvotaoKit.
- NutritionCore already owns `Nutrients`/`MealSlot` and has no dependencies.
- Adding files there needs **no change** to `SvotaoKit/Package.swift` or `project.yml`. `project.yml` is shared with 002, and NutritionCore is already linked by `Svotao` and `SvotaoWidgets`.
- Injecting `Calendar` makes first-weekday, time-zone and DST cases testable.

**Alternatives considered**:
- A new `DiaryCore` module. Rejected: it needs edits to `Package.swift` and `project.yml` (collision surface with 002) for four small files.
- Logic in the views or in `DayRingsModel`. Rejected: it can't be tested by `test-kit`, and the views would not stay thin.
- Extending `Repositories.swift`. Rejected: it is shared with 002, and the math needs no store.

## R2. Day summary math (FR-002–FR-006, FR-025, FR-026, edge cases)

**Decision**:

- **Budget**: `TargetSet.kcal + activeEnergyKcal`. The target set is the latest one with `effectiveFrom <= day`, the same rule as today.
  - `activeEnergyKcal` comes from the existing `ActiveEnergyProvider`, loaded once per day by `DiaryDayView` (R4, view ownership). The provider already returns 0 unless `Profile.useActiveEnergy`, Health and authorisation are all on (001 FR-033). It is reused unchanged.
  - No `TargetSet` → no budget.
- **Left/over** for kcal and each macro. Compare the values **as displayed** (rounded to whole kcal or grams) so the UI never shows "0 g over":
  - `over(eatenR - targetR)` when `round(eaten) > round(target)`;
  - otherwise `left(targetR - eatenR)`.
- **No target** (nil, 0 or negative): the state is `.noTarget(eaten)` and the ring progress is 0. Nothing is divided by zero (FR-006).
- **Ring progress**: `eaten / target`, clamped to `0…2`. Full plus one extra lap is the cap from the spec's edge cases. `ProgressRing` draws the second lap.
- **Nutrient totals**: `Nutrients.total(_:)` keeps its meaning (unknown counts as 0). It turns nil into 0, so it can't tell "nobody stated fibre" from "fibre = 0". `DaySummary` therefore computes a per-key flag `stated[key] = entries.contains { $0[key] != nil }` for `saturatedFat`, `sugars`, `fiber` and `salt`.
  - The breakdown shows "—" when the flag is false (FR-026). Otherwise it shows the total, with unknowns counted as 0 (US6-3).
  - kcal and the macros are non-optional, so they are always stated.
- **Status kind** for the header line:
  - `.left(kcal)`, which also covers an empty day with a target (the whole budget is left);
  - `.over(kcal)`;
  - `.noTarget(eatenKcal)`, which shows the existing "Completa il profilo per vedere gli obiettivi." line on the goal card.
- **Water**: the total ml against `TargetSet.waterMl`, or 2000 ml when there is no target set (same default as today). Fill = `min(total / target, 1)`.

**Rationale**: these rules cover every acceptance scenario of US1 and US6 and every edge case (no target, zero macro target, overrun, very large numbers) with pure functions.

**Alternatives considered**:
- Change `Nutrients.total` to keep nil. Rejected: it is used by Health, the widgets, backup and 001 totals, and changing it would change behaviour elsewhere (FR-024, FR-036).
- Compare unrounded values. Rejected: this gives "0 g over" artefacts.

## R3. Week strip dates (FR-007, FR-013, edge cases)

**Decision**: `WeekStrip` in NutritionCore:

- `weekStart(containing:calendar:)` uses `calendar.dateInterval(of: .weekOfYear, for:)`, which honours `calendar.firstWeekday` and the locale.
- `days(weekStart:calendar:)` returns 7 start-of-day dates, built with `calendar.date(byAdding: .day, …)` and **never** by adding 86 400 s, so DST weeks stay correct.
- `weekStart(offset:from:calendar:)` gives paging offsets.
- `titleKind(for:today:calendar:)` returns `.today`, `.yesterday` or `.other`.
- `markedDays(entryDays: [Date], calendar:) -> Set<Date>` normalises to start of day.
- Weekday names and numbers are formatted in the app with `Date.FormatStyle` (`.weekday(.abbreviated)`, `.day()`), so they follow the device language and calendar.
- `@Environment(\.calendar)` is passed in, so first-weekday and region changes are picked up.

**Tests**:
- `firstWeekday` 1 (US) and 2 (IT);
- the Europe/Rome DST weeks of 2026-03-29 and 2026-10-25;
- a year boundary;
- a far past and a far future week (FR-013: no range limit).

**Rationale**: the calendar APIs already encode the locale rules. Pure date math is easy to test.

**Alternatives considered**: hard-coding Monday. Rejected by the spec's Assumptions ("Week start").

## R4. "Days with entries" for a visible week, and SC-006 performance

**Decision**:

- **Markers**: each week page of the strip owns its own `@Query`, built in the page's `init` from its `weekStart`. It uses a `FetchDescriptor<DiaryEntry>` with predicate `day >= weekStart && day < weekEnd` and `propertiesToFetch = [\.day]`. The page derives `Set<Date>` with `WeekStrip.markedDays`.
  - SwiftData keeps the query live, so a delete removes a marker at once (edge case "Deleting the last entry").
  - Only the visible page and its lazy neighbours exist, so at most about 3 small bounded queries run. Nothing scans the whole table.
- **Day content**: the content of `DiaryDayView` moves into a child `DiaryDayContent(day:)` whose `init` builds:
  - `@Query(filter: day range, sort: \.loggedAt)` for `DiaryEntry`;
  - a day-range `@Query` for `WaterLog` in the new water card.
  
  The child gets `.id(day)`, which rebuilds it on a day change.
- **View ownership**, so the remount boundary is unambiguous:
  - `DiaryDayView` (the parent) owns everything that must **survive** a day change:
    - the toolbar, including the untouched 002 "+";
    - the week strip's state (`anchorWeekStart`, `visibleWeekOffset`, `today`), passed down as bindings;
    - the active energy for the day: `@State activeKcal`, loaded by `.task(id: day) { activeKcal = 0; activeKcal = await ActiveEnergyProvider(context:).activeKcal(on: day) }`. The provider is reused unchanged; `ActiveEnergyLoader` is not used.
  - `DiaryDayContent(day:activeEnergyKcal:strip bindings)`, keyed with `.id(day)`, **is the `List`**. It owns:
    - the day-range queries;
    - the one `DaySummary` built from those queries and `activeEnergyKcal`;
    - `.navigationTitle` and `.navigationSubtitle`, set on the `List` itself, not on a row;
    - `expanded`;
    - the sheet state.
  - The week strip renders as the first row of that `List`, but reads and writes only the parent's bindings, so paging position and `today` survive a chip tap.
  - The same `activeEnergyKcal` value is passed to the goal card, the subtitle and `DailyBreakdownView(day:activeEnergyKcal:)`, so all three show the same budget (US1-6). This **replaces the two unfiltered `@Query`s** (`allEntries`, and `WaterCard.logs`), which load the whole history. With 002's scale of 20 000 entries, those queries would break SC-006.
- The predicates are built in one place, `Features/Diary/DiaryQueries.swift`, so the app tests can run them against an in-memory container.

**Measurement**: quickstart Q6 checks SC-006 with the 30-entry seed, at the 90th percentile of 20 opens under 1 s and a chip switch under 0.3 s. If the remount on `.id(day)` misses 0.3 s, the fallback is to keep one `DiaryDayContent` and swap its `Query` through a `day`-keyed wrapper without discarding the list. That fallback is not expected to be needed.

**Rationale**: it is bounded by the visible range, live, and needs no change to `Repositories.swift` or the model. `.id(day)` also gives FR-018's "reset all cards to collapsed on day change" for free (R8).

**Alternatives considered**:
- `DiaryRepository.entries(on:)` per chip (7 fetches, not live). Rejected: it needs manual refresh after edits.
- One `@Query` over all entries. Rejected: it is the current SC-006 risk.
- A stored "day has entries" index. Rejected: it changes the stored data (FR-024).

**Known limit, unchanged**: `DiaryEntry.day` is the start of the local day at logging time, and every screen compares it with date ranges in the current time zone. 003 keeps this behaviour (the `DayKey` named in a comment in `Repositories.swift` does not exist in code). After a time-zone change, an entry near midnight can appear on the neighbouring day, as it does today.

## R5. Week strip interaction, today control and calendar (FR-008–FR-012, SC-002)

**Decision**:

- **Paging**: a horizontal `ScrollView` with a `LazyHStack` of week pages. Each page uses `.containerRelativeFrame(.horizontal)`. The scroll view has `.scrollTargetBehavior(.paging)` and `.scrollPosition(id: $visibleWeekOffset)`. Offsets are relative to an anchor week, in the range −520…+520 weeks.
  - Picking a date in the calendar re-anchors on that week, so the reachable range has no limit (FR-013).
  - Dragging the strip changes only the visible week, never the selected day (FR-011, US2-4).
  - The strip is a row inside the `List`. Horizontal drags elsewhere hit no gesture, and swipe actions stay on entry rows only (US2-7).
- **Chips**: a `Button` per day. The chip label combines the weekday (abbreviated) and the day number.
  - **Selected**: a filled accent capsule with white, bold text. Bold, because white on `systemBlue` is about 4.0:1, under 4.5:1 for regular text but above the 3:1 that `accessibility.md › Vision` allows for bold text. Increased contrast uses the system's darker blue.
  - **Today (not selected)**: a 1.5 pt accent **outline**. The selected and today states differ in shape (filled or outlined), not only in colour (FR-008).
  - **Marker**: a small dot under the number, in `.secondary`, or white on the selected chip.
  - VoiceOver: "giovedì 12, ha voci, selezionato" ("Thursday 12, has entries, selected"), with the `.isSelected` trait (FR-031).
- **Accessibility text sizes** (≥ `.accessibility1`): 7 chips can't fit. The strip switches to one continuous horizontally scrolling row of day chips with `.scrollTargetBehavior(.viewAligned)`, still positioned on the selected day. Chips grow with the text and nothing is clipped (edge case "Largest Dynamic Type").
- **Today control**: a text button "Oggi" at `.topBarLeading`, styled like `SvotaoButton(.today)` (text only, as `symbols.md` says), but using 003's own string key `diary.today` (R15). It is shown **only when another day is selected**. It sets the day to today and pages the strip to the current week (FR-012, US2-5). The id is `diary.today`.
- **Calendar**: the previous-day and next-day **chevrons are removed** from the Diary's toolbar, because the strip replaces them. The compact system `DatePicker` stays the calendar entry point (FR-012: "keep a way to open a full calendar, as it has today").
  - It is the same native control and stays in the trailing toolbar area, next to (never inside) the 002 "+".
  - Its visible label is the selected date ("16 dic 2026"). That complements the title ("Oggi" or "Ieri").
  - Picking a date selects it and moves the strip to that week (US2-6). The id is `diary.calendar`.
- **Midnight, time-zone and locale changes**: `DiaryDayView` keeps `@State today` (R4, view ownership), refreshed on `onAppear`, on `scenePhase == .active` and on `.NSCalendarDayChanged`. Only `today` changes. The selected day (`RootView.selectedDay`) is never changed by a rollover (edge case "Midnight rollover").
- **Right-to-left**: SwiftUI mirrors the `HStack` and the horizontal `ScrollView` under `layoutDirection == .rightToLeft`. Day numbers are not flipped (`right-to-left.md › Numbers and characters`). No custom code is needed. The UI test runs with `-AppleTextDirection YES` as a smoke check.

**SC-002 tap count**:
- the last 7 days take 1 tap;
- today takes 1 tap;
- two months back takes: open the calendar (1), the month chevron twice (2–3), the day (4). That is **4 taps**, or 2 taps plus two month swipes on the system calendar, which supports horizontal month paging.

The spec's "at most 3 taps" holds only if a month swipe is counted as a gesture, not a tap. This is recorded as a **risk for the spec owner** in plan.md. No custom calendar is built to save one tap: FR-034 asks for native controls.

**Alternatives considered**:
- **A title-button calendar** (the 002 `symbols.md` "calendar = the day title itself"). Rejected for now. The system large title can't be tapped, and a custom in-content title would lose the large-title/inline transition that `toolbars.md` recommends for orientation ("Use a large title to help people stay oriented…"). The existing compact `DatePicker` keeps today's behaviour without adding a new symbol to 002's contract (FR-036).
- **A `calendar` SF Symbol button**. Rejected: it would need a new row in 002's `symbols.md`, which is a 002 contract.
- **A `TabView(.page)` strip**. Rejected: it gives weaker control of the visible page, and the page indicator dots are not wanted.
- **Keeping the chevrons**. Rejected: the spec replaces them with the strip ("Independence from 002's skipped diary story": the layout is replaced).

## R6. Header: title, status line, light-blue tint, bars and Liquid Glass (FR-001, FR-029, FR-034)

**Decision**:

- **Title**: the system navigation title, large display mode (the default). The text is "Oggi", "Ieri" or a short date (`.weekday(.abbreviated).day().month(.abbreviated)`, for example "lun 14 dic"), through `WeekStrip.titleKind` (`toolbars.md`: large title for orientation).
- **Status line**: `.navigationSubtitle(statusText)`, which is on iOS 26 and later, so on iOS 27. Examples: "1140 kcal rimaste", "120 kcal oltre l'obiettivo", or "460 kcal mangiate" without a target.
  - **Verify-first item**: the first implementation task checks on the iPhone Air simulator that the subtitle shows under the large title and is not truncated at default and AX sizes.
  - If it is not, the fallback is the same line as the first content row of the header area, `.font(.subheadline)`, `.secondary`.
- **Tint**: a content-layer background, **not glass** and **not `toolbarBackground`**.
  - The `List` uses `.scrollContentBackground(.hidden)` over `Color(.systemGroupedBackground)`, plus a top-aligned `LinearGradient` from `Color.accentColor.opacity(0.10)` (light) or `0.16` (dark) to `.clear`. The gradient is about 280 pt tall and uses `.ignoresSafeArea(edges: .top)`, so it sits behind the navigation bar, the title and the strip and fades into the background.
  - The bars keep the system Liquid Glass and its scroll edge effect (`layout.md`: "Instead of applying a solid or semi-opaque background color beneath controls, use a scroll edge effect"; `liquid-glass.md › Color on glass`: "consider moving [brand color] into the content layer").
  - With `accessibilityReduceTransparency` **or** `colorSchemeContrast == .increased`, the gradient is not drawn and the background is plain `systemGroupedBackground` (FR-001).
  - All text over the tint uses semantic labels (`.primary`, `.secondary`). Contrast is checked in the design review with the skill's `scripts/contrast.mjs` on the composited colours. The worst case is `.secondary` on the strongest tint, in both appearances (FR-029).
- **No custom glass anywhere in the content layer**. Cards are standard inset-grouped `List` sections, so they are opaque `secondarySystemGroupedBackground` "soft cards" (`liquid-glass.md › Where the material belongs`). The tab bar is the system `TabView` from `RootView`, untouched (FR-023, FR-034).
- **No names, avatars or bell** (FR-001).

**Rationale**:
- It meets the clarification ("very light blue tint at the top that fades into the background") and the HIG's two-layer rule. Colour stays in the content layer and the bars stay monochrome glass.
- It needs no custom material, so Reduce Transparency and Increase Contrast have a simple, complete fallback.

**Alternatives considered**:
- A tinted `toolbarBackground`. Rejected: `code-audit.md › Liquid Glass in code` flags it because it replaces the material.
- A glass header card. Rejected: glass in the content layer.
- A custom in-content large title. Rejected: see R5.

## R7. Rings: reuse and extension (FR-003–FR-005, FR-032)

**Decision**:

- **Extract** the private `Ring` from `DesignSystem/DayRings.swift` into a new internal `DesignSystem/ProgressRing.swift` (`progress: Double`, `color: Color`, `lineWidth: CGFloat`), with the same drawing: the track is the colour at 20%, then the arc, then the second lap above 1 with `brightness(-0.15)` and a small shadow.
  - `DayRings.swift` changes only by deleting its private copy and using `ProgressRing`. Its behaviour is identical, and `DayRings`/`DayRingsModel` are otherwise untouched.
  - No open 002 task edits `DayRings.swift`: T025 is done, and T046 was skipped.
- **Uses**: the goal card (about 56 pt, `RingEnergy`), the macro tiles (about 36 pt, `RingProtein`, `RingCarbs` and `RingFat`) and the breakdown gauge (about 160 pt). The sizes use `@ScaledMetric`.
- **Overrun**: the second lap (progress clamped at 2) **plus** `exclamationmark.circle.fill` in the `Warning` colour **plus** the word "oltre"/"over". It is never colour alone (FR-005, `accessibility.md › Vision`: "Convey information with more than color alone").
- **Colours**: only the existing `Ring*` assets, for nutrients only (002 `symbols.md › Colour roles`). Accent blue is for the selected chip, the header tint and the system controls.
- **Reduce Motion**: `.animation(reduceMotion ? nil : .snappy, value:)` on rings, fills and strip paging. With Reduce Motion the change is immediate (FR-032).
- **Accessibility**: each ring is `.accessibilityHidden(true)`. Its card or tile is one combined element with a sentence label (R12).

**Rationale**: it reuses 002's tested drawing and contrast-checked colours. One component means one look.

**Alternatives considered**:
- `Gauge(.accessoryCircularCapacity)`. Rejected: it has no second lap and a fixed size and style. `gauges.md` describes the anatomy, but the overrun needs a custom path.
- Duplicating `Ring` in the Diary. Rejected: it would create two drawings to keep in sync.
- Embedding `DayRings` as is. Rejected: its layout is a different design, and its VoiceOver strings are hard-coded Italian.

## R8. Meal cards: structure, expansion, menu and quick add (FR-014–FR-019, FR-020)

**Decision**:

- **Each meal card is one `List` `Section`** in the inset-grouped style, which gives an opaque rounded card. Its **first row is the card header**, and when the card is expanded the following rows are the existing `EntryRow`s.
  - Entries must stay `List` rows, because `.swipeActions` (delete without an alert, FR-020) only works on list rows.
  - The entry rows keep exactly today's code: `Button { editing = entry } label: { EntryRow(entry:) }` with the destructive swipe "Elimina", which calls `DiaryRepository.delete`.
- **The header row** holds three hit targets, using `.buttonStyle(.borderless)` so each gets its own tap:
  1. **Toggle area**, a `Button`: the meal name (`.headline`), the meal kcal (`.subheadline`, `.secondary`, monospaced digits), the thumbnail stack and a small `chevron.down` that rotates when expanded (decorative; `disclosure-controls.md`). It toggles only when the meal has entries. An empty meal has no chevron and no toggle (FR-016).
  2. **Menu**: `Menu` with `SvotaoAction.more` (`ellipsis.circle`, "Altro") containing `SvotaoAction.copyFromDay`. The same item is also in `.contextMenu` on the header, for long-press (FR-019).
  3. **"+"**: `SvotaoButton(.addToMeal)` with the accessibility label "Aggiungi a {pasto}" and **id `diary.addMeal.<slot>`, kept** because 002's `AddFlowUITests` taps `diary.addMeal.lunch`. It sets `addingSlot = slot`, which presents the existing `AddFoodSheet(day:slot:)` unchanged (FR-015). This is the only call into Add.
  
  Every target is at least 44 × 44 pt through `.frame(minWidth: 44, minHeight: 44)` and `.contentShape` (FR-030).
- **Expansion state**: `@State var expanded: Set<MealSlot>` lives in `DiaryDayContent`, which has `.id(day)`.
  - Every card starts collapsed when the Diary first appears (FR-018, US4-6).
  - The state survives tab switches and pushes, because the view stays alive in its `NavigationStack` or `TabView`.
  - Changing day rebuilds the content, so every card resets to collapsed.
  - Expand and collapse animate with `.snappy`, or without animation under Reduce Motion.
- **Copy meal**: `CopyMealButton` keeps its sheet in its own `@State`, so it can't present from inside a `Menu`. The Diary lifts the state to `@State copying: MealSlot?` and presents `NavigationStack { CopyMealView(day:slot:) }`. `CopyMealView` is unchanged. `CopyMealButton` stays in `CopyMealView.swift`, unused by the Diary, and is **not** edited.
- **Order**: the header area (strip), then the goal card and macro tiles, then the water card, then `SuggestionsSection` and `RecurringCardsSection`, unchanged and in today's relative order, then the four meal cards in `MealSlot.allCases` order (FR-014, FR-021).

**Rationale**: it keeps every existing behaviour (FR-020–FR-022) with the native list mechanics and adds no entry action. The inset-grouped section is the platform's own "card".

**Alternatives considered**:
- A `VStack` card in a `ScrollView`. Rejected: no `.swipeActions`, so FR-020 would break.
- `DisclosureGroup`. Rejected: its whole label toggles, so "+" and the menu would need workarounds, and its chevron is trailing and fixed.
- Expansion state in `@SceneStorage`. Rejected: the spec wants a reset on day change and collapsed on first display.

## R9. Thumbnail stack and fallback (FR-017, US3-3/4)

**Decision**:

- **There are no pictures.** The app stores none, and fetching them would add network requests (001 FR-027; spec Assumptions, "Food pictures"). Every thumbnail is the fallback.
- **Items**: the meal's entries in `loggedAt` order, **de-duplicated by food identity** (`food.id`, else `recipe.id`, else `entry.id`). The stack shows the first 3 distinct items and "+N" for the remaining distinct items. The meal card's VoiceOver count ("2 alimenti") is the same distinct count. kcal is the sum over **all** entries.
- **Disc**: a circle about 28 pt (`@ScaledMetric`), overlapping by about 30%, with a 2 pt ring in the card background so the overlap reads clearly.
  - The content is the **initial letter** of `displayName`: the first `Character` that `isLetter`, uppercased with the current locale, in `.primary` and `.footnote.weight(.semibold)`.
  - When the name has no letter, it is the SF Symbol `fork.knife` in `.secondary`.
- **Stable colour**: `Monogram.paletteIndex(identity:count:)` runs **FNV-1a (64-bit) over the UUID's 16 bytes**, then takes the result modulo the palette size. It is deterministic across launches and devices. Swift's `hashValue` is seeded per process and **must not** be used.
  - The fill is a palette colour at about 22% opacity. The letter is `.primary`, so its contrast does not depend on the hue, and the colour is decoration only.
  - The palette is `pink`, `brown`, `cyan`, `mint`, `indigo` and `gray` (system colours, adaptive in light, dark and increased contrast). It **excludes** the four ring hues (orange, purple, amber and teal-green, reserved for nutrients), yellow (`Warning`), red (destructive) and blue (accent, selection), per 002 `symbols.md › Colour roles` and `color.md › Best practices` ("Avoid using the same color to mean different things").
  - The palette is confirmed or adjusted in the design review (R14).
- **"+N"**: a disc of the same size with `.secondary` text on `Color(.tertiarySystemFill)`.
- **Accessibility**: the stack is `.accessibilityHidden(true)`, because the header label already says how many foods there are.

**Rationale**: the stack always looks complete, there is no network, and colour never carries meaning.

**Alternatives considered**:
- Food-category symbols. Rejected: the app has no categories.
- Colour from a hash of the name. Rejected: a rename would change it, and the identity is stable.
- Loading Open Food Facts images. Rejected by FR-017 and FR-024.

## R10. Goal card, macro tiles, water card (FR-002–FR-006, FR-022, FR-030)

**Decision**:

- **Goal card**: one `List` row that is a `NavigationLink` to `DailyBreakdownView(day:)`. It shows the system disclosure chevron, which tells the user it navigates (US6-1).
  - Content: the `ProgressRing`, then "460 / 1600 kcal" (`.title3.bold`, monospaced digits, grouped with `.number`), then the left or over line (`R2` state; over adds the `Warning` symbol).
  - Without a target it shows eaten kcal and the existing line "Completa il profilo per vedere gli obiettivi." (edge case, FR-006).
- **Macro tiles**: one row containing a `Grid`/`HStack` of three equal tiles. Each tile shows a ring, "34 g" (`.headline`, monospaced), "rimasti"/"oltre" plus the symbol, and the nutrient name.
  - At ≥ `.accessibility1` the tiles stack vertically, through `ViewThatFits`, with an explicit switch at AX sizes like `DayRings` (FR-030).
  - With no target or a zero target, a tile shows "34 g" eaten with no left/over word and an empty ring (FR-006).
- **Water card**: a new `WaterCardView` in a new file, with a day-range `@Query` on `WaterLog`. It replaces the use of `WaterCard` in the Diary.
  - It shows the `drop.fill` symbol (`SvotaoAction.water`), "500 / 2000 ml" and a linear `ProgressView` with the default accent tint, at the same proportion.
  - Quick add "+250 ml" is a bordered button with the accessibility label "Aggiungi 250 ml".
  - The custom amount is `SvotaoButton(.more)` with today's accessibility label "Quantità personalizzata" (an existing string) kept through `.accessibilityLabel`. It opens **the same alert as today** (TextField "ml", "Aggiungi"/"Annulla") and calls `DiaryRepository.logWater(ml:day:origin: .manual)` unchanged (FR-022, US5-2).
  - The old `WaterCard` struct stays in `DiaryComponents.swift`, untouched and unused (see R13).
- **Layout**: header and tiles together must fit with the strip and the goal card in the first screen at the default size on iPhone Air (SC-001, edge case "header ≤ ⅓ screen"). Q3 checks this.

**Alternatives considered**:
- Editing `WaterCard` in place. Rejected: it sits in `DiaryComponents.swift` next to `QuantityField`/`NutrientSummary`/`EntryEditView`, which 002 US2 (T036/T040) depends on. Zero edits to that file is the safer collision rule.
- Making the goal card a `Button` with `navigationDestination`. Kept as an implementation option only if the chevron hurts the layout; the behaviour is the same.

## R11. Daily Breakdown and target editing (FR-025–FR-028)

**Decision**:

- **Navigation**: a push from the goal card inside the Diary's existing `NavigationStack` (from `RootView`, untouched). The back control returns to the same day, because `day` is a binding owned by `RootView` (US6-1).
- **Content**: an inset-grouped `List`, title "Dettaglio del giorno" / "Daily breakdown", with the day as `.navigationSubtitle`:
  1. **Gauge section**: a `ProgressRing` of about 160 pt (`RingEnergy`) with eaten kcal in the centre (`.largeTitle`, monospaced) and "di 1600 kcal" under it, or "+N kcal oltre" with the symbol.
  2. **Macros**: protein, carbohydrates and fat as `LabeledContent` rows. Each row has a small disc in the nutrient colour (decorative) and "80 / 140 g", or just "80 g" with no target.
  3. **Water**: "500 / 2000 ml".
  4. **Other values**: saturated fat, sugars, fibre and salt in grams (salt to 0.1 g, others to whole grams below 10 g with one decimal, using a `.number` format with `precision(.fractionLength(0...1))`), or "—" when no entry states them (FR-026). The VoiceOver value for "—" is "non indicato" / "not stated".
- **No score**, grade or red/green on any row (FR-028). Only nutrients the app records are shown. kJ is not shown: it is redundant with kcal and the spec doesn't list it.
- **Pencil**: a trailing toolbar `NavigationLink { TargetsView() } label: { Label(SvotaoAction.edit) }` with `AdaptiveLabelStyle`, accessibility label "Modifica obiettivi" / "Edit targets", and id `breakdown.editTargets`.
  - `TargetsView` (in `Features/Settings/TargetsView.swift`) is **reused unchanged**. 003 doesn't edit it, so 002 US4 T059 is free to edit it.
  - The Diary and the breakdown read targets through `@Query`, so they update on return (US6-4).
  - **Known behaviour**: `TargetsView` saves a manual `TargetSet` effective **today**. When the breakdown shows a **past** day, the new targets apply from today on, and that day keeps the target in force on it. This is the correct history rule from 001 and is not changed. The quickstart tests US6-4 on today.

**Alternatives considered**:
- A sheet. Rejected: the spec says "back control" (a push), and `modality.md` reserves sheets for self-contained tasks.
- A copy of the target editor inside the breakdown. Rejected: the spec says "the existing target editing screen".

## R12. Accessibility (FR-030, FR-031, SC-005)

**Decision**:

- **One element per block**, with `.accessibilityElement(children: .combine)` or `.ignore` plus an explicit label:
  - header: the title and the status;
  - chip: "giovedì 12, ha voci, selezionato";
  - goal card: "Calorie, 460 su 1600, 1140 rimaste", or "…, 120 oltre l'obiettivo";
  - tile: "Proteine, 34 grammi rimasti", or "Grassi, 14 grammi oltre l'obiettivo";
  - water: "Acqua, 500 su 2000 millilitri";
  - meal card header: "Pranzo, 640 kcal, 2 alimenti". Its value is "espanso"/"compresso" and its hint is "Tocca per mostrare le voci". The "+" and the menu stay separate elements.
- **Every symbol-only control** goes through `SvotaoButton`, or `Label(SvotaoAction)` with `AdaptiveLabelStyle`. It has a title, shows the Large Content Viewer, and shows icon and text at AX sizes.
- **Hit targets** are at least 44 × 44 pt.
- **Text and numbers**: Dynamic Type text styles only, monospaced digits for numbers, and no `minimumScaleFactor` on numbers. Long numbers wrap, and AX layouts stack (FR-030).
- **Identifiers** for UI tests are listed in `contracts/diary-ui.md`.

**Rationale**: `accessibility.md › Vision` and `voiceover.md`, SC-005.

## R13. Collision avoidance with 002 (FR-023, FR-036, SC-011)

**State of 002** (from `specs/002-ui-simplify-food-search/tasks.md`, 2026-12-16):

- **US1 (T026–T033) is all `[X]`** in tasks.md, including **T031**, the diary toolbar "+", which **already exists in code**.
- **Open**: US2 (T034–T041), US4 (T055–T067), US5 re-audit (T074–T077) and the polish tasks (T078–T083).
- **Skipped**: US3 (T042–T054, the diary story) and US6 (T068–T073, English).

**Rules for 003**:

1. **Toolbar "+" and RootView are untouched.**
   - The `ToolbarItem(placement: .topBarTrailing) { SvotaoButton(.add) … "diary.addFood" }` block in `DiaryDayView` is kept exactly as it is: same placement, label, identifier and `AddFoodSheet(day:)` presentation.
   - 003 removes only the chevron/`DatePicker` `ToolbarItemGroup`. It re-adds the `DatePicker` (`diary.calendar`) as its own trailing item and adds "Oggi" at `.topBarLeading`.
   - `RootView.swift` (tabs, `selectedDay`, scan sheets, backup, onboarding) is not edited.
2. **Shared Diary helpers keep their names, signatures and files**:
   - `EntryRow`, `DiaryEntry.quantityDescription`, `MealSlot.localizedName`/`Identifiable` (in `DiaryDayView.swift`);
   - `EntryEditView`, `QuantityField` and `NutrientSummary` (in `DiaryComponents.swift`);
   - `CopyMealView`/`CopyMealButton` (in `CopyMealView.swift`).
   
   002 US2 (T036/T038/T040) and other features use them. In `DiaryDayView.swift` 003 replaces **only the `DiaryDayView` struct**. The helpers below it are byte-identical.
3. **`DiaryComponents.swift` and `CopyMealView.swift` get zero edits.** `DayHeaderView`, `MacroBar` and `WaterCard` become unused there, and stay. The dead code is left on purpose: it keeps 003's diff away from a file 002 T040 may touch.
   - **Follow-up**: once 002 US2 is merged, a one-line cleanup task may delete them. It is listed in tasks as optional and after 002.
4. **New code conforms to 002 `contracts/symbols.md` from the start.** That means `SvotaoButton`/`SvotaoAction` for every icon button, no hard-coded `.orange`, `.yellow`, `.blue` or `.red` carrying meaning, `Warning` for over-target, and close/cancel per the table. 002 **T067** sweeps every file under `Features/`, Diary included, and must find **nothing to change** in 003's files.
   - 003 doesn't restyle `EntryRow` (its `.orange` estimate mark belongs to T067's sweep and is a shared helper). FR-020 only requires the estimate mark to stay visible.
5. **The Add entry point** is only `AddFoodSheet(day:slot:)`, as today, so it works before and after 002 US2 changes the inside of Add (FR-015, FR-036).
6. **Ids kept**: `diary.addFood` and `diary.addMeal.<slot>`. 002's `AddFlowUITests` and `LabelScanFlowTests` must pass unchanged (SC-011).
7. **The one unavoidable shared touch is `Svotao/App/SvotaoApp.swift`**. It gets **one call** to a new `#if DEBUG` seeding function in a new file, `Svotao/App/DiaryUITestSeed.swift`, under a **separate** launch argument `-uiTestingDiarySeed`. That function seeds entries on several days, 30 entries today, nutrients with and without fibre, and water.
   - The existing `-uiTesting` seed is unchanged.
   - No open 002 task edits `SvotaoApp.swift` (T017 is done).
8. **Untouched**: `project.yml`, `SvotaoKit/Package.swift`, `Models.swift`, `Repositories.swift`, `SvotaoAction.swift`, `AdaptiveLabelStyle.swift`, every file under `Features/` other than `Features/Diary/`, and every 002 spec file.
9. **Localizable.xcstrings**: 003 **adds** keys (R15). It doesn't edit existing keys. 002 US6, which would rewrite the catalogue, is skipped, so there is no open overlap.

**Overlap table (003 files × open 002 tasks)**:

| 003 touches | Open 002 task that may touch it | Rule |
|---|---|---|
| `Features/Diary/DiaryDayView.swift` (the `DiaryDayView` struct only) | T067 sweep (US4); T040 mentions "Intents callers and RootView", not this file | 003's code already follows `symbols.md`; helpers below the struct untouched; the toolbar "+" untouched |
| `DesignSystem/DayRings.swift` (private `Ring` → `ProgressRing`) | none (T025 done, T046 skipped) | behaviour identical |
| `Svotao/App/SvotaoApp.swift` (one DEBUG call) | none open | separate launch argument |
| `Resources/Localizable.xcstrings` (new keys only) | none open (US6 skipped) | add only |
| new files under `Features/Diary/`, `DesignSystem/ProgressRing.swift`, `App/DiaryUITestSeed.swift`, NutritionCore sources/tests, new test files | T067 sweep covers `Features/Diary/*` | conform to `symbols.md` |

## R14. HIG review with the `apple-design` skill (FR-035, SC-010)

**Decision**: the review is a recorded step in tasks, producing **`specs/003-diary-ui-redesign/design-review.md`**. It is done **twice**:

1. **Review 1, after implementation** of US1–US6:
   - Run the skill in **Review** mode, plus **Code audit** on the changed sources (`references/code-audit.md › Liquid Glass in code` and `› iPhone Duo readiness in code`).
   - Inputs: screenshots of the Diary (today with data, an empty day, an over-target day, a day without a target) and the Daily Breakdown. Take them in light and dark mode, at default size and at `accessibility-extra-extra-extra-large`, in Italian and English, on the iPhone Air simulator (quickstart Q8).
   - Contrast numbers come from the skill's `scripts/contrast.mjs` using the real asset hex values and the composited tint, never estimated from screenshots.
   - Lenses: accessibility, typography, colour, layout, navigation, dark mode and Liquid Glass at minimum.
   - The skill's always-load set is `accessibility.md`, `layout.md`, `typography.md`, `color.md` and `designing-for-ios.md`. Load by screen content: `tab-bars.md`, `toolbars.md`, `lists-and-tables.md`, `disclosure-controls.md`, `gauges.md`, `dark-mode.md`, `materials.md`, `liquid-glass.md`, `right-to-left.md` and `motion.md`.
   - Every finding gets a severity (Critical, High, Medium, Low) and a citation.
2. **Fix**: fix every Critical and High finding. A Medium or Low finding is either fixed, or deferred with a written reason in the table.
3. **Review 2, after the fixes**: re-run the same scope and confirm 0 open Critical or High findings (SC-010).

`design-review.md` holds a findings table (`id | severity | screen | finding | citation | status (fixed / deferred) | reason / commit`), the screenshot list and the two review dates.

**HIG decisions already folded into this plan**:

| Topic | Decision | Source |
|---|---|---|
| Glass only on the functional layer | No custom glass. The tint is a content-layer gradient, and the cards are opaque list sections | `liquid-glass.md › Where the material belongs`, `› Review checklist` 1, 2, 6 |
| Brand colour in the content | The accent blue is the tint and the selection; the bars stay monochrome | `liquid-glass.md › Color on glass`, `tab-bars.md › Best practices` (similar colours) |
| Fallbacks | Reduce Transparency or Increase Contrast give a plain background; Reduce Motion means no animation | `liquid-glass.md › Review checklist` 5, `dark-mode.md › Best practices`, `motion.md` |
| Not colour alone | Over = symbol + word + second lap; selected = filled, today = outlined; marker = dot + VoiceOver | `accessibility.md › Vision` |
| Contrast | 4.5:1 for text; bold white on the blue chip at 3:1 or more; ring colours at 3:1 or more as graphics (002 table) | `accessibility.md › Vision`, `dark-mode.md › Dark Mode colors` |
| Large title for orientation | The system large title plus the subtitle | `toolbars.md` (large title) |
| System tab bar | Untouched `TabView` | `tab-bars.md › Best practices` |
| Gauge labels | The breakdown gauge states the value and the endpoint ("460 of 1,600 kcal") | `gauges.md › Best practices` |
| RTL | Mirrored stacks; numerals not reversed | `right-to-left.md › Numbers and characters`, `› Controls` |
| One colour, one meaning | Ring hues for nutrients only; the thumbnail palette avoids them | `color.md › Best practices` |

## R15. Localisation (FR-033, SC-009)

**Decision**:

- New strings use Italian source keys, as the rest of the app does. They go through `Text("…")`/`LocalizedStringKey`, `String(localized:)` and `LocalizedStringResource`.
- 003 **adds each new key with an `en` translation (state `translated`) to `Svotao/Resources/Localizable.xcstrings`** by hand, in the same task that introduces the string.
  - The catalogue holds one key today. `xcodebuild` on the command line does not write extracted keys back into the catalogue, so they must be added explicitly.
- **Grouped numbers**: visible numbers follow the device number format, so visible strings interpolate `\(n, format: .number)`, which generates a **`%@`** key (for example `"%@ kcal rimaste"`). Labels that only VoiceOver reads use `%lld`. The rule is implemented that way in `Features/Diary/*.swift`.
  - Measured facts: it_IT does not group 4-digit numbers (CLDR minimum grouping digits is 2): 2150 shows as "2150", and only 5 or more digits are grouped ("12.500"). en_US groups from 4 digits ("2,150", "12,500"). A plain `Int` interpolated in `Text` (`%lld`) is **also grouped** on iOS 27 (en_US "1,140"; `verify-first.md` T005), so `%lld` is not ungrouped. `format: .number` is kept because it states the locale-following format explicitly and does not depend on how the runtime handles `Int`.
  - Corrected 2026-12-17: the earlier text said a plain `Int` renders ungrouped ("1140") and that Italian shows 4-digit numbers as "1.140". Both were wrong.
- **Interpolated strings** must use the exact format key that Swift generates, for example `"%lld g rimasti"` for `Text("\(grams) g rimasti")` with an `Int`, `%@` for strings, and `%lf` for `Double`. A mismatched key silently stays Italian. Prefer `Int` values and separate number `Text`s formatted with `.number`, so keys stay simple.
- **Shared words**: "Oggi", "Scegli il giorno", "Proteine", "Carboidrati" and "Grassi" already exist as literal keys in shared code (`SvotaoAction`, `DayRings`, `TargetsView`). Giving those keys an `en` value would also translate 002-owned screens. 003 therefore uses distinct keys with Italian default values (`diary.today`, `diary.calendar`, `diary.nutrient.*`; `contracts/diary-ui.md › Strings`).
- **Plurals** ("%lld alimenti") use the catalogue's plural variations: it `one: alimento`/`other: alimenti`; en `one: food`/`other: foods`.
- **Dates, weekday names, numbers and units** use `FormatStyle` with the current locale: `.dateTime.weekday(.abbreviated)`, `.day()`, `.month(.abbreviated)`, and `.number` with grouping.
- **The string list** with it and en is in `contracts/diary-ui.md › Strings`. Q7 runs the Diary with `-AppleLanguages (en) -AppleLocale en_US` and checks that every 003 string is English (SC-009).
- **Scope limit**: existing strings that appear on the Diary but are not introduced by 003 stay as they are. These are the meal names (`MealSlot.localizedName`), "Elimina", "Completa il profilo…", `SvotaoAction` titles, and the suggestion and recurring blocks. Translating them is 002 US6's job, which is skipped. Adding `en` for them would change 002-owned screens (Add's title uses the meal name), against FR-036. So **an English device shows a mixed-language Diary** until someone does that work. This is recorded as a known limit, and SC-009 only covers 003's strings.

**Alternatives considered**: a separate `Diary.xcstrings` table. Rejected: it adds a table name to every call site for no gain.

## R16. Testing approach

**Decision**:

- **SvotaoKit (Swift Testing, `npx nx run svotao-ios:test-kit`)**, new files in `SvotaoKit/Tests/NutritionCoreTests/`:
  - `DaySummaryTests.swift`:
    - left/over at the rounding boundaries;
    - an overrun capped at 2;
    - no target and zero target;
    - active energy added to the budget;
    - the stated flags (none stated gives "—", some stated gives the sum with unknown counted as 0);
    - the US1 scenario numbers (460/1600 gives 29%; protein 34 g left; fat 14 g over);
    - the water fill.
  - `WeekStripTests.swift`: `firstWeekday` 1 and 2, the DST weeks, a year boundary, offsets ±520, the title kind, the marked days.
  - `MealCardSummaryTests.swift`: 0, 2, 3 and 30 entries; duplicates of the same food; "+N"; the kcal total over all entries.
  - `MonogramTests.swift`: the initial for accented names ("Écir…"), leading digits or emoji fall back to the symbol, the palette index is deterministic (a known UUID gives a known index) and in range.
- **App unit tests (Swift Testing, `npx nx run svotao-ios:test`)**: `SvotaoTests/DiaryQueriesTests.swift` uses an in-memory `ModelContainer(for: SvotaoSchema.models…)`. It checks that:
  - the day-range query returns only that day's entries;
  - the week query returns the days with entries;
  - deleting the last entry of a day removes it from the week result.
- **UI tests (XCTest, `:test`)**: `SvotaoUITests/DiaryRedesignUITests.swift`, launched with `-uiTesting -uiTestingDiarySeed`:
  - an empty-day snapshot of the 4 cards (`0 kcal` and "+");
  - the markers on seeded days only;
  - a chip tap changes the goal card;
  - paging the strip keeps the selection;
  - "Oggi";
  - the lunch "+" opens Add titled Pranzo;
  - expand, collapse and reset on day change;
  - the menu shows "Copia da un altro giorno";
  - the goal card opens the breakdown, which shows "—" for fibre on a day with no fibre;
  - the pencil opens the target editor;
  - English launch strings for 003 keys.
  
  002's `AddFlowUITests` and `LabelScanFlowTests` must still pass unchanged (SC-011).
- **Manual**: quickstart Q3–Q9 (the SC-001/SC-007 user checks, SC-006 timing, network, VoiceOver and Dynamic Type, the design review).

**Rationale**: logic is covered by fast host tests. Store queries and flows use the project's existing app-test and UI-test patterns.

## Open items after research

None block the plan. Three are **verify-first** items for implementation:

1. `.navigationSubtitle` rendering under the large title on iOS 27 (R6). There is a fallback.
2. The `.id(day)` remount stays under 0.3 s with 30 entries (R4). There is a fallback.
3. The SC-002 "≤ 3 taps to two months back" interpretation (R5). Resolved 2026-12-17: the spec owner accepted SC-002 as is (4 taps via the calendar).
