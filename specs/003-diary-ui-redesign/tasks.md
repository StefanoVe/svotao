---
description: "Task list for feature 003: Diary UI redesign (week strip, goal card, macro tiles, meal cards, Daily Breakdown)"
---

# Tasks: Diary UI Redesign

**Input**: Design documents from `specs/003-diary-ui-redesign/`: plan.md, spec.md, research.md (R1–R16), data-model.md, contracts/diary-ui.md, quickstart.md (Q1–Q10). `.specify/memory/constitution.md` is an unfilled template and is ignored.

**Tests**: included. The plan lists NutritionCore Swift Testing tests, `SvotaoTests/DiaryQueriesTests.swift` and `SvotaoUITests/DiaryRedesignUITests.swift`, and 002's `AddFlowUITests` and `LabelScanFlowTests` must pass **unchanged**. Inside each phase, every test task comes before the implementation it covers. Run the test first and check that it fails (or does not compile yet).

**Organization**: grouped by user story (spec.md), in priority order. Paths are relative to the repository root. `apps/svotao-ios/` is written in full.

## Format: `- [ ] T### [P?] [US#?] Description with file path`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[US#]**: user story from spec.md, used only in story phases
- `data-model.md › Entity.field` points to a constrained field. The task must implement its rule exactly as written there.
- Every code task ends with the command that verifies it. All commands run from the repository root:
  - `npx nx run svotao-ios:test-kit` (SvotaoKit host tests)
  - `npx nx run svotao-ios:generate` (after adding files; run it before `build` or `test`)
  - `npx nx run svotao-ios:build`
  - `npx nx run svotao-ios:test` (needs the iPhone Air iOS 27 simulator)

## Collision rules that apply to EVERY task (plan.md › Overlap with 002; R13)

- **Never edit**: `apps/svotao-ios/Svotao/Features/Diary/RootView.swift`, `DiaryComponents.swift`, `CopyMealView.swift`, `apps/svotao-ios/Svotao/Features/Settings/TargetsView.swift`, `apps/svotao-ios/Svotao/Persistence/Models/Models.swift`, `apps/svotao-ios/Svotao/Persistence/Repositories/Repositories.swift`, `apps/svotao-ios/project.yml`, `apps/svotao-ios/SvotaoKit/Package.swift`, `SvotaoAction.swift`, `AdaptiveLabelStyle.swift`, any 002 spec file, `AddFlowUITests.swift`, `LabelScanFlowTests.swift`.
- In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift` replace **only the `DiaryDayView` struct**. `EntryRow`, `DiaryEntry.quantityDescription` and `MealSlot.localizedName`/`Identifiable` stay byte-identical. The 002 toolbar "+" item (`SvotaoButton(.add)`, id `diary.addFood`, `AddFoodSheet(day:)`) stays verbatim.
- Follow 002 `specs/002-ui-simplify-food-search/contracts/symbols.md`: icon buttons use `SvotaoButton`/`SvotaoAction` or `Label(SvotaoAction.x)` with `AdaptiveLabelStyle`. Use no hard-coded `.orange`, `.yellow`, `.blue` or `.red` meaning. Use the `Ring*` and `Warning` assets for nutrient and over-target colour.
- No network call, no `URLSession`, no stored-data change (FR-024). No `minimumScaleFactor` on numbers.
- Hand-add each new string to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings` with an `en` value in state `translated`, using the exact key `contracts/diary-ui.md › Strings` gives and the Swift-generated format key (R15). Add keys only; never edit an existing key.

---

## Phase 1: Setup (verify-first items and test seed)

**Purpose**: settle the three verify-first items (R4, R6, R15) and create the DEBUG seed that later tests need.

- [X] T001 Create `apps/svotao-ios/Svotao/App/DiaryUITestSeed.swift`, entirely inside `#if DEBUG`, with `func seedDiaryUITestData(context: ModelContext)`. Read `apps/svotao-ios/Svotao/App/SvotaoApp.swift › seedUITestProfile` first and reuse its profile, its `TargetSet` and its saved food. Do not change that function. Seed (quickstart.md › Launch arguments, `-uiTestingDiarySeed`): entries on 3 of the last 7 days (not today); **30 entries today** spread over the 4 meals (use `DiaryEntry` with `nutrientsSnapshot`, `day` = start of day, increasing `loggedAt`); one meal with **5 distinct foods**; foods **with and without** `fiber`, `sugars`, `salt` (one past day where no entry states fibre; one day where one does); today's fat **above** its target and protein **below**; today's `WaterLog` total of **500 ml**. Put a doc comment at the top listing the exact seeded values (dates as offsets from today, kcal/protein/carbs/fat totals, water) so UI-test authors can read them. Verify: `npx nx run svotao-ios:build`.
- [X] T002 In `apps/svotao-ios/Svotao/App/SvotaoApp.swift`, add **one** `#if DEBUG` block that calls `seedDiaryUITestData(context:)` only when the launch arguments contain both `-uiTesting` and `-uiTestingDiarySeed`, right after the existing `-uiTesting` seeding. Leave the existing `-uiTesting` path unchanged (R13.7). Verify: `npx nx run svotao-ios:build`.
- [X] T003 **Verify-first 1 (R6)**: on the iPhone Air simulator with `-uiTesting -uiTestingDiarySeed`, temporarily add `.navigationSubtitle("1.140 kcal rimaste")` to the `List` in `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift` (remove your own temporary line afterwards; do not run `git checkout` or `git stash`, the file has other uncommitted work). Check that the subtitle shows under the large title and is not truncated at the default size and at `accessibility-extra-extra-extra-large`. Create `specs/003-diary-ui-redesign/verify-first.md` and record the result and the **decision**: use `.navigationSubtitle`, or use the R6 fallback (a `.subheadline`, `.secondary` first content row above the strip). Task T027 follows this decision.
- [X] T004 **Verify-first 2 (R4)**: in `specs/003-diary-ui-redesign/verify-first.md`, record a baseline for the day-switch time. Temporarily wrap the `List` in `DiaryDayView.swift` in a child view with `.id(day)` (remove it afterwards, same caution as T003). With the seed, tap the existing next-day chevron and time until the new day's content shows (an `XCTClockMetric` measure in a temporary UI test, or Instruments). Record the figure against the 0.3 s limit (SC-006) and the **decision**: keep `.id(day)` (R4), or build `DiaryDayContent` with the R4 fallback (one content view, a `day`-keyed query wrapper) from the start. T021 follows this decision.
- [X] T005 **Verify-first 3 (R15)**: in `specs/003-diary-ui-redesign/verify-first.md`, record the result of a temporary two-key test. Add the keys `"%lld kcal rimaste"` and `"%@ kcal rimasti"` to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings` with `en` values. Show `Text("\(1140) kcal rimaste")` and `Text("\(1140, format: .number) kcal rimaste")` in a temporary view, launched with `-AppleLanguages (en) -AppleLocale en_US`. Record whether the plain `Int` shows no grouping and the `.number` one does, and which exact keys Swift generated. Remove the temporary keys and the temporary view. The record is the rule for every visible number (R15: visible numbers use `format: .number` and `%@` keys; VoiceOver-only labels may use `%lld`).

**Checkpoint**: three verify-first decisions recorded; the `-uiTestingDiarySeed` argument works.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the NutritionCore logic with tests, the shared ring, the bounded queries and the day-content restructuring. No user story starts before this phase is done.

**⚠️ CRITICAL**: complete all of Phase 2 first.

### Tests first (SvotaoKit, Swift Testing)

- [X] T006 [P] Write `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/DaySummaryTests.swift` (R16, R2). Cases: the US1 numbers (460 against 1600 gives `.left(1140)` and `ringProgress` ≈ 0.2875; protein 34 g under gives `.left(34)`; fat 14 g over gives `.over(14)` with ring > 1); 12 500 against 1 600 caps `data-model.md › MacroProgress.ringProgress` at 2; rounding boundary (eaten 100.4 vs target 100 is `.left(0)`, never "0 over"); `data-model.md › MacroProgress.target` nil for no `TargetValues` and for a target ≤ 0 with `.noTarget(eaten:)` and ring 0; negative eaten clamps to 0 (`data-model.md › MacroProgress.eaten`); `data-model.md › DaySummary.budgetKcal` adds `activeEnergyKcal` and is nil with no target; `data-model.md › DaySummary.stated` (none state fibre gives fibre not in the set; one entry states it gives it in the set and the total counts unknowns as 0; kcal, fat, carbs, protein always stated); `data-model.md › DaySummary.waterTargetMl` defaults to 2000 with no target; `data-model.md › DaySummary.waterFill` caps at 1 and never divides by zero; `data-model.md › DaySummary.status` for left, over and noTarget; `entryCount`/`hasEntries`. Verify the failure: `npx nx run svotao-ios:test-kit` (does not compile yet).
- [X] T007 [P] Write `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/WeekStripTests.swift` (R3, R16). Cases: `firstWeekday` 1 and 2 (`data-model.md › WeekStrip.weekStart`); `days` returns 7 distinct increasing start-of-day dates whose first has `weekday == firstWeekday`, including the Europe/Rome DST weeks of 2026-03-29 and 2026-10-25 and a year boundary; offsets ±520 and far past/future weeks with no range limit (`WeekStrip.weekStart(offset:)`, `WeekStrip.offset(of:)`; FR-013); `titleKind` for today, yesterday and other; `markedDays` normalises times to start of day and drops duplicates; `data-model.md › DayChip.hasEntries`, `.isToday`, `.isSelected` and `.isFuture` (a future day is selectable). Verify the failure: `npx nx run svotao-ios:test-kit`.
- [X] T008 [P] Write `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/MealCardSummaryTests.swift` (R9, R16). Cases: 0, 2, 3 and 30 entries; `data-model.md › MealCardSummary.kcal` sums **all** entries and rounds once; `entryCount` counts all entries; `data-model.md › MealCardSummary.distinctFoodCount` de-duplicates the same identity; `data-model.md › MealCardSummary.thumbnails` has at most 3 items in `loggedAt` order (feed the inputs out of order); `data-model.md › MealCardSummary.overflowCount` is `max(distinct − 3, 0)` (5 foods gives "+2", 3 foods gives 0); `data-model.md › ThumbnailItem.identity`. Verify the failure: `npx nx run svotao-ios:test-kit`.
- [X] T009 [P] Write `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/MonogramTests.swift` (R9, R16). Cases: `data-model.md › Monogram.initial` for an accented name (the initial of "écir…" is "É") and for a name that starts with a digit or emoji and has a later letter (first `isLetter` wins); `nil` when the name has no letter at all; `data-model.md › Monogram.paletteIndex` is deterministic (a fixed UUID gives a fixed index, computed as FNV-1a-64 over the 16 UUID bytes modulo `paletteCount`; hard-code the expected value), always in `0..<paletteCount` for 1,000 random UUIDs, and equal for equal identity; `paletteCount` below 1 traps (precondition; test only if the test framework can check it, otherwise leave a comment). Verify the failure: `npx nx run svotao-ios:test-kit`.

### SvotaoKit implementation

- [X] T010 [P] Create `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/DaySummary.swift`, part 1 (R1, R2). All types `public`, `Sendable`, `Equatable`, with no user-facing strings: `NutrientGoal` (`kcal`, `protein`, `carbs`, `fat`), `ProgressState` (`.noTarget(eaten: Int)`, `.left(Int)`, `.over(Int)`), `MacroProgress` and `TargetValues` (`kcal`, `proteinG`, `carbsG`, `fatG`, `waterMl`). `MacroProgress.make(goal:eaten:target:)` follows `data-model.md › MacroProgress.eaten`, `› MacroProgress.target`, `› MacroProgress.state` (compare the **rounded** values) and `› MacroProgress.ringProgress` (cap at 2). Verify: `npx nx run svotao-ios:test-kit` (the MacroProgress cases of T006 pass).
- [X] T011 Extend `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/DaySummary.swift`, part 2: `DayStatus` (`.left(Int)`, `.over(Int)`, `.noTarget(eatenKcal: Int)`), `DaySummary` and `DaySummary.make(day:snapshots:target:activeEnergyKcal:waterMl:calendar:)`. Implement `data-model.md › DaySummary.day`, `› DaySummary.totals` (use the existing `Nutrients.total`; do not change it), `› DaySummary.stated`, `› DaySummary.budgetKcal`, `› DaySummary.kcal`, `› DaySummary.waterMl`, `› DaySummary.waterTargetMl`, `› DaySummary.waterFill`, `› DaySummary.entryCount`, `› DaySummary.hasEntries` and `› DaySummary.status`. The protein, carbs and fat targets come from `TargetValues`. Verify: `npx nx run svotao-ios:test-kit` (all of `DaySummaryTests` pass).
- [X] T012 [P] Create `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/WeekStrip.swift` (R3): the `WeekStrip` namespace, `DayTitleKind` and `DayChip`. Implement `data-model.md › WeekStrip.weekStart` (`dateInterval(of: .weekOfYear, for:)`, honours `firstWeekday`), `days(weekStart:calendar:)` (7 dates built with `calendar.date(byAdding: .day)`, never +86 400 s), `weekStart(offset:from:calendar:)`, `offset(of:from:calendar:)`, `titleKind(for:today:calendar:)` and `markedDays(entryDays:calendar:)`. `DayChip` follows `data-model.md › DayChip.date`, `› DayChip.isSelected`, `› DayChip.isToday`, `› DayChip.hasEntries` and `› DayChip.isFuture`. Inject the `Calendar` everywhere. Verify: `npx nx run svotao-ios:test-kit` (`WeekStripTests` pass).
- [X] T013 [P] Create `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/Monogram.swift` (R9): `Monogram.make(name:identity:paletteCount:locale:)` implementing `data-model.md › Monogram.initial` (first `isLetter` Character, uppercased with the locale; `nil` means the app shows `fork.knife`) and `data-model.md › Monogram.paletteIndex` (FNV-1a 64-bit over the UUID's 16 bytes, modulo `paletteCount`; never `hashValue`; precondition `paletteCount >= 1`). Verify: `npx nx run svotao-ios:test-kit` (`MonogramTests` pass).
- [X] T014 Create `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/MealCardSummary.swift` (R9): `MealItemInput` (`identity: UUID`, `name: String`, `kcal: Double`, `loggedAt: Date`), `ThumbnailItem` (`data-model.md › ThumbnailItem.identity`, plus its `Monogram`) and `MealCardSummary.make(slot:items:)` per `data-model.md › MealCardSummary.kcal`, `› entryCount`, `› distinctFoodCount`, `› thumbnails` and `› overflowCount`. It uses `Monogram` from T013. Verify: `npx nx run svotao-ios:test-kit` (`MealCardSummaryTests` pass).
- [X] T015 Checkpoint: run `npx nx run svotao-ios:test-kit` and confirm that all suites are green, the four new ones and the existing ones (Portability, FoodLookup and so on). Fix failures in the T010–T014 files only. Do not edit existing suites or `Package.swift`.

### App infrastructure

- [X] T016 [P] Create `apps/svotao-ios/Svotao/DesignSystem/ProgressRing.swift` (R7): an internal `ProgressRing(progress: Double, color: Color, lineWidth: CGFloat)` with the drawing copied from the private `Ring` in `apps/svotao-ios/Svotao/DesignSystem/DayRings.swift`: a track at 20%, the arc, then a second lap above 1 with `brightness(-0.15)` and a small shadow. Mark it `.accessibilityHidden(true)`. Animate with `.animation(reduceMotion ? nil : .snappy, value: progress)` using `@Environment(\.accessibilityReduceMotion)` (FR-032). Verify: `npx nx run svotao-ios:generate` then `npx nx run svotao-ios:build`.
- [X] T017 In `apps/svotao-ios/Svotao/DesignSystem/DayRings.swift`, delete the private `Ring` and use `ProgressRing` from T016. Do not change `DayRings`, `DayRingsModel` or the rendering (R7, R13). Verify: `npx nx run svotao-ios:build` and `npx nx run svotao-ios:test-kit`.
- [X] T018 [P] Write `apps/svotao-ios/SvotaoTests/DiaryQueriesTests.swift` (Swift Testing, in-memory `ModelContainer(for: SvotaoSchema.models…)`, R4, R16). Cases against the descriptors that T019 will provide: the day-range descriptor for `DiaryEntry` returns only that day's entries (including a boundary entry at the day's start and none from the next day); the water descriptor returns only that day's `WaterLog`s; the week descriptor, passed through `WeekStrip.markedDays`, returns exactly the days with entries; deleting the last entry of a day removes that day from the week result (edge case "Deleting the last entry of a day"). Verify the failure: `npx nx run svotao-ios:test` (does not compile yet).
- [X] T019 Create `apps/svotao-ios/Svotao/Features/Diary/DiaryQueries.swift` (R4): `FetchDescriptor<DiaryEntry>` builders for a day range (sorted by `loggedAt`), for a week range `[weekStart, weekStart + 7 days)` with `propertiesToFetch = [\.day]`, and for `WaterLog` on a day, using the calendar passed in. Use `data-model.md › DaySummary.day` for the day start, and `WeekStrip.days` for the week end (DST-safe). Read only; no write and no `Repositories.swift` change. Verify: `npx nx run svotao-ios:generate` then `npx nx run svotao-ios:test` (`DiaryQueriesTests` pass).
- [X] T020 Create `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift` (R4, R13): a `DiaryDayContent(day:activeEnergyKcal:)` view that is the `List`. First move today's list body from the `DiaryDayView` struct into it **unchanged in behaviour** (the old `DayHeaderView`, `WaterCard`, `SuggestionsSection`, `RecurringCardsSection`, the entry rows with tap and swipe-delete, the `diary.addMeal.<slot>` rows and `CopyMealButton`). Replace the unfiltered `@Query allEntries` with the day-range query from T019 (`@Query` built in `init`). Add the app-side builders: `DiaryEntry` to `MealItemInput` (identity = `food?.id ?? recipe?.id ?? entry.id`) and `TargetSet` to `TargetValues` (latest set with `effectiveFrom <= day`, the same rule as today). The app must look and behave as before. Verify: `npx nx run svotao-ios:build`.
- [X] T021 In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift`, replace only the `DiaryDayView` struct (R4 view ownership). It keeps the toolbar exactly as it is for now (chevrons and `DatePicker` included, and the 002 "+" verbatim). It owns `@State activeEnergyKcal`, loaded by `.task(id: day) { activeEnergyKcal = 0; activeEnergyKcal = await ActiveEnergyProvider(context:).activeKcal(on: day) }` (the provider is unchanged), and it renders `DiaryDayContent(day:activeEnergyKcal:)` keyed with `.id(day)`. If T004 decided on the R4 fallback, use that instead of `.id(day)`. Do not touch `EntryRow`, `quantityDescription`, `MealSlot.localizedName`. Verify: `npx nx run svotao-ios:build`, then confirm with `git diff` that nothing below the struct changed.
- [X] T022 Checkpoint: run `npx nx run svotao-ios:test`. `SmokeTests`, `SmokeUITests`, `DiaryQueriesTests`, `AddFlowUITests` and `LabelScanFlowTests` must all pass with no edits to them. Fix only 003's files.

**Checkpoint**: foundation ready; the Diary behaves as before on bounded queries. Story phases can start.

---

## Phase 3: User Story 1 - See how my day is going at a glance (Priority: P1) 🎯 MVP

**Goal**: a large-title header with a status line over a light blue tint, a goal card (kcal against budget, ring) and three macro tiles ("left"/"over" with rings).

**Independent Test**: with a profile and targets set, log foods so that protein is below target, carbs below target and fat above target. Open the Diary for that day and check the goal card and the three tiles without opening anything else (spec US1; quickstart Q3).

### Tests for User Story 1

- [X] T023 [US1] Create `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` (XCTest, launch with `-uiTesting -uiTestingDiarySeed`, Italian) with US1 tests. Read the seeded values from the doc comment in `DiaryUITestSeed.swift` (T001). Check that: `diary.goalCard` exists and its accessibility label reads "Calorie, {eaten} su {budget}, {n} rimaste" (contracts/diary-ui.md › Goal card); `diary.macro.protein` reads "…grammi rimasti", `diary.macro.fat` reads "…grammi oltre l'obiettivo" (› Macro tiles; FR-005); the large title "Oggi" is shown; and deleting a fat entry (swipe from the old UI is still valid at this point) flips the fat tile to "rimasti" (US1-5). Verify the failure: `npx nx run svotao-ios:test` (these tests fail until T027).

### Implementation for User Story 1

- [X] T024 [P] [US1] Create `apps/svotao-ios/Svotao/Features/Diary/DiaryHeaderBackground.swift` (R6, FR-001, FR-029): a view modifier or view that draws `Color(.systemGroupedBackground)` plus a top-aligned `LinearGradient` from `Color.accentColor.opacity(0.10)` (light) or `0.16` (dark) to `.clear`, about 280 pt tall, `ignoresSafeArea(edges: .top)`. When `@Environment(\.accessibilityReduceTransparency)` is true **or** `@Environment(\.colorSchemeContrast) == .increased`, draw no gradient. No `toolbarBackground`, no glass. Verify: `npx nx run svotao-ios:build`.
- [X] T025 [P] [US1] Create `apps/svotao-ios/Svotao/Features/Diary/GoalCardView.swift` (R10, contracts/diary-ui.md › Goal card; FR-002, FR-003, FR-005, FR-006). Input: a `DaySummary`. Show a `ProgressRing` (about 56 pt with `@ScaledMetric`, `RingEnergy`), "{eaten} / {budget} kcal" (`.title3.bold`, `.monospacedDigit()`, numbers formatted with `format: .number`), and the line for each state of `data-model.md › DaySummary.status`: left (`DaySummary.kcal.ringProgress` drives the ring), over (second lap, `exclamationmark.circle.fill` in `Warning`, "{n} kcal oltre"), no target (empty ring, "{eaten} kcal" and the existing line "Completa il profilo per vedere gli obiettivi."). Wrap it in one combined accessibility element with the three VoiceOver sentences from the contract; id `diary.goalCard`. Do not add the NavigationLink yet (T057). Verify: `npx nx run svotao-ios:build`.
- [X] T026 [P] [US1] Create `apps/svotao-ios/Svotao/Features/Diary/MacroTilesView.swift` (R10, contracts/diary-ui.md › Macro tiles; FR-004, FR-005, FR-006, FR-030). Input: a `DaySummary`. Three equal tiles (protein, carbs, fat), each with a `ProgressRing` (about 36 pt, `RingProtein`/`RingCarbs`/`RingFat`), "{n} g" (`.headline`, monospaced), "rimasti" or "oltre" with the `Warning` symbol, and the nutrient name from the keys `diary.nutrient.protein`, `diary.nutrient.carbs`, `diary.nutrient.fat`. Use `data-model.md › MacroProgress.state` for the word and `› MacroProgress.target` for the no-target case (grams eaten only, empty ring). At `dynamicTypeSize >= .accessibility1` stack the tiles vertically. One combined element per tile with the contract VoiceOver sentences; ids `diary.macro.protein`, `diary.macro.carbs`, `diary.macro.fat`. Keep the tile compact so that, together with the strip and goal card, the lunch card's "+" stays on screen (R10, Q2 layout check). Verify: `npx nx run svotao-ios:build`.
- [X] T027 [US1] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift`, build the one `DaySummary` (`DaySummary.make` with the day's snapshots, the `TargetValues` from T020, `activeEnergyKcal`, the day-range water total and `@Environment(\.calendar)`). Set `.navigationTitle` from `WeekStrip.titleKind` ("Oggi", "Ieri" via `diary.today` and "Ieri", or a short date `.dateTime.weekday(.abbreviated).day().month(.abbreviated)`), large display mode, and the status line from `data-model.md › DaySummary.status` using the strings of contracts/diary-ui.md › Header, following T003's decision (`.navigationSubtitle` on the `List`, or the fallback first row). Apply `DiaryHeaderBackground` with `.scrollContentBackground(.hidden)` and `.listStyle(.insetGrouped)`. Replace the old `DayHeaderView` row with `GoalCardView` and `MacroTilesView` as the first sections (no names, avatars or bell: FR-001). Leave the old `WaterCard` in place until T049. Verify: `npx nx run svotao-ios:build`.
- [X] T028 [US1] Add the US1 strings to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings` (contracts/diary-ui.md › Strings; R15): `diary.today`, Ieri, "%@ kcal rimaste", "%@ kcal oltre l'obiettivo", "%@ kcal mangiate", rimasti, rimaste, oltre, `diary.nutrient.protein`, `diary.nutrient.carbs`, `diary.nutrient.fat`, and the goal-card and tile VoiceOver keys ("Calorie, %lld su %lld, %lld rimaste", "Calorie, %lld su %lld, %lld oltre l'obiettivo", "Calorie, %lld mangiate", "%@, %lld grammi rimasti", "%@, %lld grammi oltre l'obiettivo", "%@, %lld grammi"). Make the code's keys match the catalogue exactly, using T005's finding (visible numbers `%@`, VoiceOver-only `%lld`). `diary.today` must use `String(localized: "diary.today", defaultValue: "Oggi")` and must not touch the shared "Oggi" key. Verify: `npx nx run svotao-ios:build`.
- [X] T029 [US1] Run `npx nx run svotao-ios:test`. The US1 tests from T023 must pass, together with `AddFlowUITests` and `LabelScanFlowTests` unchanged. Fix 003's files only (a lunch "+" below the fold is fixed by making the header or tiles more compact, never by editing the 002 test).

**Checkpoint**: US1 is independently testable. **MVP = Phase 1 + Phase 2 + Phase 3.**

---

## Phase 4: User Story 2 - Move between days with a week strip (Priority: P1)

**Goal**: a 7-day strip that pages by week, with markers, a today control and the system calendar.

**Independent Test**: log food on 3 of the last 7 days. Open the Diary and check which chips carry markers, tap each day, page back one week and forward again, return to today and open the calendar to pick a date two months ago (spec US2; quickstart Q4).

### Tests for User Story 2

- [X] T030 [US2] Append US2 tests to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` (ids from contracts/diary-ui.md › Week strip; compute `diary.day.<yyyy-MM-dd>` with `en_US_POSIX` and a Gregorian calendar). Cases: markers (chip accessibility label contains "ha voci") only on the seeded days (FR-009); a chip tap changes `diary.goalCard`'s label (FR-010); dragging `diary.weekStrip` pages a week and the selected chip is still selected when paging back (FR-011, US2-4); `diary.today` is absent on today, shown after selecting another day, and tapping it selects today and removes itself (FR-012); a future day's chip shows the day and carries no marker (US2-8); swiping an entry row shows only the swipe action and does not change the day (US2-7). Verify the failure: `npx nx run svotao-ios:test`.

### Implementation for User Story 2

- [X] T031 [US2] Create `apps/svotao-ios/Svotao/Features/Diary/WeekStripView.swift`, part 1: `DayChipView(chip: DayChip)` (R5, contracts/diary-ui.md › Week strip; FR-007, FR-008, FR-009, FR-031, FR-032). Selected: filled accent capsule, white bold text. Today (not selected): 1.5 pt accent outline. Default: weekday `.caption`, day number `.body` monospaced, formatted with `.dateTime.weekday(.abbreviated)` and `.day()`. Marker: a dot under the number (`.secondary`, white on selected). Use `data-model.md › DayChip.isSelected`, `› DayChip.isToday` and `› DayChip.hasEntries`; do not disable future days (`› DayChip.isFuture`, informational only). Hit target at least 44 × 44 pt. VoiceOver: "{weekday wide} {day}" plus ", oggi" and ", ha voci"; `.isSelected` trait; id `diary.day.<yyyy-MM-dd>` (`en_US_POSIX`, Gregorian). Verify: `npx nx run svotao-ios:build`.
- [X] T032 [US2] In `apps/svotao-ios/Svotao/Features/Diary/WeekStripView.swift`, part 2 (R3, R4, R5; FR-007, FR-011, FR-013, FR-032): `WeekPage(weekStart:)` with its own `@Query` built in `init` from the week descriptor of T019 and `WeekStrip.markedDays`; and `WeekStripView(selectedDay:today:anchorWeekStart:visibleWeekOffset:)`. It is a horizontal `ScrollView` + `LazyHStack` of pages with `.containerRelativeFrame(.horizontal)`, `.scrollTargetBehavior(.paging)`, `.scrollPosition(id:)`, offsets −520…+520 relative to the anchor, and `WeekStrip.days(weekStart:)` for the 7 chips (honours the calendar's `firstWeekday`; read `@Environment(\.calendar)`). Dragging changes only `visibleWeekOffset`, never `selectedDay`. At `dynamicTypeSize >= .accessibility1` use one continuous horizontally scrolling row with `.scrollTargetBehavior(.viewAligned)` positioned on the selected day. Paging has no animation under Reduce Motion. Id `diary.weekStrip` on the container. Verify: `npx nx run svotao-ios:build`.
- [X] T033 [US2] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift` (struct only), rework the toolbar and strip state (R5; FR-010–FR-013). Remove only the previous/next chevrons `ToolbarItemGroup`. Add: "Oggi" `Button` at `.topBarLeading` with the key `diary.today`, text only, `accessibilityShowsLargeContentViewer()`, id `diary.today`, shown **only when `selectedDay != today`**, which sets `selectedDay = today` and re-anchors the strip on the current week; the compact `DatePicker` as its own `.topBarTrailing` item (label via key `diary.calendar`, `.labelsHidden()`, id `diary.calendar`) whose pick selects the date and re-anchors the strip on its week (no range limit); keep the 002 "+" item **verbatim**, next to the picker. Add `@State today` (outside the `.id(day)` boundary) refreshed on appear, on `scenePhase == .active` and on `.NSCalendarDayChanged`, plus `anchorWeekStart` and `visibleWeekOffset` `@State`, passed down as bindings. A midnight rollover changes only `today`, never `selectedDay`. Verify: `npx nx run svotao-ios:build`.
- [X] T034 [US2] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift`, place `WeekStripView` as the first row of the `List` (no row separators, clear row background), reading and writing only the parent's bindings, so paging position and `today` survive a chip tap. Horizontal swipes elsewhere stay inert (US2-7). Verify: `npx nx run svotao-ios:build`.
- [X] T035 [US2] Add the US2 strings to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: `diary.calendar` ("Scegli il giorno" / "Choose day"), "ha voci" / "has entries", "oggi" / "today". Verify: `npx nx run svotao-ios:build`.
- [X] T036 [US2] Run `npx nx run svotao-ios:test`. The US2 tests of T030, the US1 tests and the 002 suites (`AddFlowUITests`, `LabelScanFlowTests`) must pass.

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Log into a meal from its card (Priority: P1)

**Goal**: four meal cards with name, kcal, thumbnail stack, menu and a per-meal "+".

**Independent Test**: on an empty day, add a food to lunch using only the lunch card's "+". Check that the lunch card then shows the calories and a thumbnail, and that the other cards are unchanged (spec US3; quickstart Q5).

### Tests for User Story 3

- [X] T037 [US3] Append US3 tests to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift`. Cases: with the plain `-uiTesting` seed, an empty day shows four cards (`diary.meal.breakfast`…`snack`), each with "0 kcal", a `diary.meal.<slot>.menu` and a `diary.addMeal.<slot>`, and nothing else (SC-003, US3-1); `diary.addMeal.lunch` is **hittable without scrolling** (the Q2 layout check); tapping `diary.addMeal.dinner` opens Add with dinner preselected (sheet titled "Cena") (US3-5, FR-015); the lunch "+" opens the sheet titled "Pranzo"; with `-uiTestingDiarySeed` the 5-food meal's card label ends with 5 foods (a combined label like "…, 5 alimenti") (US3-3); the menu shows "Copia da un altro giorno" (US3-6, FR-019). Verify the failure: `npx nx run svotao-ios:test`.

### Implementation for User Story 3

- [X] T038 [P] [US3] Create `apps/svotao-ios/Svotao/Features/Diary/FoodThumbnailStack.swift` (R9; FR-014, FR-016, FR-017). Input: `[ThumbnailItem]` and `overflowCount`. Overlapping 28 pt discs (`@ScaledMetric`, about 30% overlap, a 2 pt ring in the card background). Each shows `Monogram.initial` (`.footnote.weight(.semibold)`, `.primary`) or `fork.knife` (`.secondary`) when it is nil, on the palette colour chosen by `data-model.md › Monogram.paletteIndex` at 22% opacity. The palette is exactly `pink`, `brown`, `cyan`, `mint`, `indigo`, `gray` (6 colours; passed as `paletteCount`; never the ring hues, yellow, red or blue). A "+N" disc (`.secondary` text on `Color(.tertiarySystemFill)`) iff `data-model.md › MealCardSummary.overflowCount` > 0. Draw nothing when `thumbnails` is empty (no placeholder). `.accessibilityHidden(true)`. No image loading, no network. Verify: `npx nx run svotao-ios:build`.
- [X] T039 [US3] Create `apps/svotao-ios/Svotao/Features/Diary/MealCardView.swift` (R8; FR-014–FR-016, FR-019, FR-030, FR-031). Input: a `MealCardSummary`, `isExpanded`, and closures for toggle, add, copy. Build the header row as three borderless hit targets (each at least 44 × 44 pt with `.contentShape`): a toggle `Button` (name `.headline`, kcal `.subheadline` `.secondary` monospaced, `FoodThumbnailStack`, a decorative chevron down/up), id `diary.meal.<slot>` (`MealSlot.rawValue`), that toggles only when `data-model.md › MealCardSummary.entryCount` > 0 (an empty card has no chevron and no toggle: FR-016); a `Menu` with `Label(SvotaoAction.more)` and `AdaptiveLabelStyle` containing only `SvotaoAction.copyFromDay`, id `diary.meal.<slot>.menu`; and `SvotaoButton(.addToMeal)` with the id `diary.addMeal.<slot>` kept, label "Aggiungi a {pasto}". Add the same copy item in `.contextMenu` on the header. Header VoiceOver: "{pasto}, {kcal} kcal, {n} alimenti" using `MealCardSummary.distinctFoodCount` and plural variants, value "espanso"/"compresso" only when `entryCount > 0`, hint "Mostra o nasconde le voci"; the "+" and the menu stay separate elements. Verify: `npx nx run svotao-ios:build`.
- [X] T040 [US3] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift`, replace each meal `Section`'s old header, "Aggiungi" row and `CopyMealButton` row with a `MealCardView` header row (as the first row of the same `Section`). Build each `MealCardSummary` with `MealCardSummary.make(slot:items:)` from the day-range query. Keep the entry rows (the existing `Button { editing = entry } label: { EntryRow(entry:) }` with the destructive "Elimina" swipe calling `DiaryRepository.delete`) as the following rows, shown only when the slot is in `@State expanded: Set<MealSlot>` (starts empty). Lift the sheets: `@State addingSlot: MealSlot?` presents `AddFoodSheet(day:slot:)` (the only call into Add: FR-015, FR-036) and `@State copying: MealSlot?` presents `NavigationStack { CopyMealView(day:slot:) }` (R8; `CopyMealButton` is not used and not edited). Keep the order: strip, goal card, tiles, water, `SuggestionsSection`, `RecurringCardsSection`, then the cards in `MealSlot.allCases` order. Verify: `npx nx run svotao-ios:build`.
- [X] T041 [US3] Add the US3 strings to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: "%@, %lld kcal, %lld alimenti" with plural variations (it `one: alimento` / `other: alimenti`, en `one: food` / `other: foods`), espanso / expanded, compresso / collapsed, "Mostra o nasconde le voci" / "Shows or hides the entries", "Aggiungi a %@" / "Add to %@". Verify: `npx nx run svotao-ios:build`.
- [X] T042 [US3] Run `npx nx run svotao-ios:test`. The US3 tests of T037, all earlier tests and the 002 suites (`AddFlowUITests` taps `diary.addFood` and `diary.addMeal.lunch`, `LabelScanFlowTests`) must pass unchanged.

**Checkpoint**: US1–US3 work independently; the three P1 stories are done.

---

## Phase 6: User Story 4 - Keep the entry controls the Diary has today (Priority: P2)

**Goal**: nothing is lost: expand and collapse in place, the entry editor, swipe delete without alert, the estimate mark, copy meal, suggestions and recurring meals.

**Independent Test**: on a day with entries in two meals, run: expand lunch, edit a quantity, change an entry's meal, copy an entry to another day, swipe-delete an entry, copy a meal from another day, confirm a due recurring meal and log a suggestion. Compare each result with the behaviour before the redesign (spec US4; quickstart Q5 steps 4–7).

### Tests for User Story 4

- [X] T043 [US4] Append US4 tests to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift`. Cases: every card is collapsed on first display (no `diary.entry` rows visible), including cards that have entries (FR-018, US4-6); tapping `diary.meal.lunch` expands it and a second tap collapses it (US4-1); expand two cards, switch to another tab and back, they are still expanded; select another day, all are collapsed; tapping an entry opens the entry editor (US4-2); swiping an entry and tapping "Elimina" deletes it with **no alert** and the card's kcal updates (US4-3, FR-020); the card of an empty meal has no chevron and its tap does nothing. Verify the failure on any state T040 does not yet cover: `npx nx run svotao-ios:test`.

### Implementation for User Story 4

- [X] T044 [US4] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift` and `apps/svotao-ios/Svotao/Features/Diary/MealCardView.swift`, finish the expansion behaviour (R8; FR-018, FR-032). The toggle changes `expanded` with `.snappy`, or without animation under `accessibilityReduceMotion`. `expanded` lives in `DiaryDayContent` (inside the `.id(day)` boundary), so it starts empty and resets on a day change, and it survives a tab switch and a push to the breakdown. The toggle is a no-op when `entryCount == 0`. Verify: `npx nx run svotao-ios:build`.
- [X] T045 [US4] Audit the preserved behaviour in `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift` and fix any gap in 003's files only (FR-020, FR-021, FR-023). Check that: entry rows still use `EntryRow(entry:)` unchanged, so the estimate mark shows (US4-4); tapping opens `EntryEditView(entry:)` (quantity, unit, meal, day, copy, delete); the swipe action is `Button("Elimina", role: .destructive)` calling `DiaryRepository.delete` with no alert and no undo, duplicate or move action; `SuggestionsSection` and `RecurringCardsSection` are placed as they are, with today's relative order and no restyle (US4-5); the 002 toolbar "+" is verbatim. Verify: `git diff -- apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift` shows no change under the `DiaryDayView` struct, then `npx nx run svotao-ios:build`.
- [X] T046 [US4] Run `npx nx run svotao-ios:test`. The US4 tests of T043 and all earlier tests pass, and `AddFlowUITests` and `LabelScanFlowTests` are unchanged and green. Record the manual part of the US4 checklist (edit quantity, change meal, copy to another day, delete from the editor, copy a meal from another day, confirm a recurring meal, log a suggestion) as pass/fail in the Q5 row of the table at the end of `specs/003-diary-ui-redesign/quickstart.md`, comparing each result with `main`.

**Checkpoint**: US1–US4 work independently.

---

## Phase 7: User Story 5 - Water and a calm, readable look (Priority: P2)

**Goal**: a compact water card with quick add and custom amount, and a look that meets the HIG and the accessibility requirements.

**Independent Test**: walk through the Diary in light and dark appearance, at the default and the largest text sizes, with a screen reader and with reduced motion, on a small and a large iPhone (spec US5; quickstart Q7).

### Tests for User Story 5

- [X] T047 [US5] Append US5 tests to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift`. Cases: `diary.water` label reads "Acqua, 500 su 2000 millilitri" per the contract format with the seeded 500 ml (US5-1); tapping `diary.water.add250` raises the amount by 250 (US5-2); `diary.water.custom` opens the existing alert "Acqua (ml)", entering a value and tapping "Aggiungi" logs it; launched with the content-size argument `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`, the three macro tiles are stacked (the protein tile's frame is above the carbs tile's frame, not beside it) and `diary.goalCard` has non-zero size (FR-030). Verify the failure: `npx nx run svotao-ios:test`.

### Implementation for User Story 5

- [X] T048 [P] [US5] Create `apps/svotao-ios/Svotao/Features/Diary/WaterCardView.swift` (R10, contracts/diary-ui.md › Water card; FR-022, FR-031, FR-032). Input: `day` and a day-range water query (T019). Show `drop.fill` (`SvotaoAction.water`), "{ml} / {target} ml" (numbers `format: .number`, monospaced), and a linear `ProgressView` at `data-model.md › DaySummary.waterFill`. Provide a bordered "+250 ml" button (label "Aggiungi 250 ml", id `diary.water.add250`) calling `DiaryRepository.logWater(ml:day:origin: .manual)` and `SvotaoButton(.more)` (accessibility label "Quantità personalizzata" kept, id `diary.water.custom`) opening the **same alert as today** (TextField "ml", "Aggiungi"/"Annulla"; copy its behaviour from `WaterCard` in `DiaryComponents.swift`, without editing that file). One combined VoiceOver element: "Acqua, {ml} su {target} millilitri" with id `diary.water`. The fill changes without animation under Reduce Motion. The target is `data-model.md › DaySummary.waterTargetMl`. Verify: `npx nx run svotao-ios:build`.
- [X] T049 [US5] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayContent.swift`, replace the old `WaterCard` row with `WaterCardView` between the macro tiles and `SuggestionsSection`. The water values come from the same `DaySummary` (`waterMl`, `waterTargetMl`, `waterFill`). `WaterCard` stays unused in `DiaryComponents.swift` (R13.3). Verify: `npx nx run svotao-ios:build`.
- [X] T050 [US5] Look and accessibility pass over the new files in `apps/svotao-ios/Svotao/Features/Diary/` (`DiaryHeaderBackground.swift`, `WeekStripView.swift`, `GoalCardView.swift`, `MacroTilesView.swift`, `WaterCardView.swift`, `MealCardView.swift`, `FoodThumbnailStack.swift`) and `apps/svotao-ios/Svotao/DesignSystem/ProgressRing.swift` (contracts/diary-ui.md › §3; FR-029, FR-030, FR-032, FR-034, R12). Check and fix: Dynamic Type text styles only; `.monospacedDigit()` on numbers; no `minimumScaleFactor`; every hit target at least 44 × 44 pt; no hard-coded `.orange/.yellow/.blue/.red` (use semantic colours, `Ring*` and `Warning`); every ring, fill, strip page and expansion honours `accessibilityReduceMotion`; leading/trailing alignment instead of left/right so right-to-left mirrors (digits not reversed). Run `grep -nE '\.(orange|yellow|blue|red)\b|minimumScaleFactor|URLSession' apps/svotao-ios/Svotao/Features/Diary/{DiaryHeaderBackground,WeekStripView,GoalCardView,MacroTilesView,WaterCardView,MealCardView,FoodThumbnailStack,DiaryDayContent,DailyBreakdownView}.swift` (skip files that do not exist yet) and expect no hit. Verify: `npx nx run svotao-ios:build`.
- [X] T051 [US5] Add the US5 strings to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: "Acqua, %lld su %lld millilitri" / "Water, %lld of %lld millilitres" and "Aggiungi 250 ml" / "Add 250 ml". Verify: `npx nx run svotao-ios:build`.
- [X] T052 [US5] Run `npx nx run svotao-ios:test`. The US5 tests of T047, all earlier tests and the 002 suites pass.

**Checkpoint**: US1–US5 work independently.

---

## Phase 8: User Story 6 - See the day in more detail (Priority: P3)

**Goal**: tapping the goal card opens a Daily Breakdown with the gauge, macros, water and the other recorded nutrients, and a pencil to edit targets.

**Independent Test**: log foods that include fibre, sugars and salt. Tap the goal card and check that every value equals the sum of the day's entries, then use the pencil to open target editing and return (spec US6; quickstart Q8 steps 1–4).

### Tests for User Story 6

- [X] T053 [US6] Append US6 tests to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift`. Cases: tapping `diary.goalCard` shows `breakdown.screen` and Back returns to the same selected day (US6-1); `breakdown.gauge` and the rows `breakdown.row.protein`, `.carbs`, `.fat`, `.water`, `.saturatedFat`, `.sugars`, `.fiber`, `.salt` exist (US6-2); on the seeded past day where no entry states fibre, `breakdown.row.fiber` shows "—" and not "0", and on a day where one entry does it shows a number (US6-3, FR-026); `breakdown.editTargets` opens the existing targets screen (US6-4); the screen contains no static text with "punteggio", "score", "ottimo" or "voto" (US6-5, FR-028). Verify the failure: `npx nx run svotao-ios:test`.

### Implementation for User Story 6

- [X] T054 [US6] Create `apps/svotao-ios/Svotao/Features/Diary/DailyBreakdownView.swift`, part 1 (R11, contracts/diary-ui.md › Daily Breakdown; FR-025). `DailyBreakdownView(day:activeEnergyKcal:)` builds its own `DaySummary` from the T019 day-range queries and the target set in force on `day`. Inset-grouped `List`, title key "Dettaglio del giorno", subtitle = the day's short date, id `breakdown.screen`. Gauge section: `ProgressRing` about 160 pt (`@ScaledMetric`, `RingEnergy`), centre eaten kcal (`.largeTitle`, monospaced) with "di {budget} kcal" under it; over-target adds `exclamationmark.circle.fill` (`Warning`) and "{n} kcal oltre l'obiettivo"; no target shows eaten only. VoiceOver "Calorie, {eaten} su {budget}"; id `breakdown.gauge`. Macros section ("Macronutrienti"): `LabeledContent` rows for protein, carbs, fat with a decorative colour dot, "{eaten} / {target} g" or "{eaten} g" when `data-model.md › MacroProgress.target` is nil; ids `breakdown.row.protein`, `.carbs`, `.fat`. Verify: `npx nx run svotao-ios:build`.
- [X] T055 [US6] Extend `apps/svotao-ios/Svotao/Features/Diary/DailyBreakdownView.swift`, part 2 (FR-025, FR-026, FR-028). Define the file-private `BreakdownRow` (fields per `data-model.md › BreakdownRow.key`, `› BreakdownRow.value`, `› BreakdownRow.target`, `› BreakdownRow.unit` and `› BreakdownRow.colourRole`) and build the fixed order: gauge, protein, carbs, fat, water, saturated fat, sugars, fibre, salt. Water section ("Acqua"): "{ml} / {target} ml", id `breakdown.row.water`. "Altri valori" section: saturated fat, sugars, fibre and salt in grams (salt to 0.1 g, others to whole grams, or one decimal below 10 g, via `.number` with `precision(.fractionLength(0...1))`), shown as "—" with VoiceOver "non indicato" when `data-model.md › DaySummary.stated` lacks the key (`BreakdownRow.value == nil`); ids `breakdown.row.saturatedFat`, `.sugars`, `.fiber`, `.salt`. No colour on these rows. No score, grade, rating or red/green anywhere and no kJ or other unrecorded nutrient. Verify: `npx nx run svotao-ios:build`.
- [X] T056 [US6] Extend `apps/svotao-ios/Svotao/Features/Diary/DailyBreakdownView.swift`, part 3 (FR-027). Add a trailing toolbar `NavigationLink { TargetsView() } label: { Label(SvotaoAction.edit) }` with `AdaptiveLabelStyle`, accessibility label "Modifica obiettivi", id `breakdown.editTargets`. `TargetsView` is reused as is. The breakdown reads targets through `@Query`, so it updates on return (US6-4); on a past day the new targets apply from today (known behaviour, R11). Verify: `npx nx run svotao-ios:build`.
- [X] T057 [US6] In `apps/svotao-ios/Svotao/Features/Diary/GoalCardView.swift`, make the goal card a `NavigationLink` to `DailyBreakdownView(day:activeEnergyKcal:)` (pass the same `activeEnergyKcal` that `DiaryDayContent` uses, so the budget matches: US1-6). Add the hint "Apre il dettaglio del giorno". Keep the id `diary.goalCard`. If the system chevron hurts the layout, use a `Button` with `navigationDestination` instead (R10; same behaviour). Verify: `npx nx run svotao-ios:build`.
- [X] T058 [US6] Add the US6 strings to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: "Calorie, %lld su %lld" / "Calories, %lld of %lld", "Apre il dettaglio del giorno" / "Opens the daily breakdown", "Dettaglio del giorno" / "Daily breakdown", "di %@ kcal" / "of %@ kcal", Macronutrienti, "Altri valori", "Grassi saturi", Zuccheri, Fibre, Sale, "non indicato", "Modifica obiettivi" with their `en` values from contracts/diary-ui.md › Strings. The existing "Acqua" key stays untouched (a new key only if the shared one cannot be reused as is). Verify: `npx nx run svotao-ios:build`.
- [X] T059 [US6] Run `npx nx run svotao-ios:test`. The US6 tests of T053, all earlier tests and the 002 suites pass.

**Checkpoint**: all six stories are independently functional.

---

## Phase 9: Polish and cross-cutting concerns

**Purpose**: localisation, identifiers, regression, performance, the HIG review and the validation record.

- [X] T060 Localisation pass over `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings` (FR-033, SC-009). Compare every key of contracts/diary-ui.md › Strings with the catalogue and with the keys used in code (`grep -rn 'String(localized\|Text("' apps/svotao-ios/Svotao/Features/Diary`). Fix missing keys, wrong format specifiers (`%@` for visible numbers, `%lld` for VoiceOver labels), and wrong plural variations. Each key needs `en` in state `translated`. Confirm that no existing key was edited (`git diff` shows only additions). Verify: `npx nx run svotao-ios:build`.
- [X] T061 Append an English test to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` (launch with `-AppleLanguages (en) -AppleLocale en_US`): the Today button reads "Today", `diary.goalCard` label contains "Calories" and "left", the tile reads "Protein, … grams left", and `diary.day.<…>` chips begin the week on Sunday (US locale; US2-1). Meal names and other existing strings may stay Italian (R15 known limit; do not assert on them). Verify: `npx nx run svotao-ios:test`.
- [X] T062 Accessibility identifier audit against contracts/diary-ui.md (§1 and §2). Check by grep over `apps/svotao-ios/Svotao/Features/Diary/` that these ids exist exactly: `diary.weekStrip`, `diary.day.<yyyy-MM-dd>`, `diary.today`, `diary.calendar`, `diary.addFood` (002, unchanged), `diary.goalCard`, `diary.macro.protein|carbs|fat`, `diary.water`, `diary.water.add250`, `diary.water.custom`, `diary.meal.<slot>`, `diary.meal.<slot>.menu`, `diary.addMeal.<slot>`, `diary.entry`, `breakdown.screen`, `breakdown.gauge`, `breakdown.row.*`, `breakdown.editTargets`. Fix missing or misspelled ids in 003's files. Verify: `npx nx run svotao-ios:build`.
- [X] T063 Scope guard (FR-023, FR-024, FR-036, SC-011). Run `git diff --stat` and confirm that these files have **no** changes from 003: `RootView.swift`, `DiaryComponents.swift`, `CopyMealView.swift`, `TargetsView.swift`, `Models.swift`, `Repositories.swift`, `SvotaoBackup.swift`, `BackupMapper.swift`, `project.yml`, `Package.swift`, `SvotaoAction.swift`, `AdaptiveLabelStyle.swift`, `AddFlowUITests.swift`, `LabelScanFlowTests.swift`. Confirm that `DiaryDayView.swift` differs only in the `DiaryDayView` struct, and that `SvotaoApp.swift` differs only by the one DEBUG block of T002. Run `grep -rnE 'URLSession|URLRequest|AsyncImage' apps/svotao-ios/Svotao/Features/Diary` on 003's new files and expect no hit. Record the result in `specs/003-diary-ui-redesign/verify-first.md` under a "Scope guard" heading. (If the working tree holds unrelated uncommitted changes from other work, compare only the paths named here.)
- [X] T064 002 regression run (SC-004, SC-011; quickstart Q2). Run `npx nx run svotao-ios:test` and confirm that `AddFlowUITests` and `LabelScanFlowTests` pass **with no edit to them**. Add one test to `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` that launches with the plain `-uiTesting` seed (empty day) and asserts `diary.addMeal.lunch` is hittable without scrolling on the iPhone Air (the Q2 layout check). If it fails, make 003's header or tiles more compact (R10); never edit the 002 tests. Verify: `npx nx run svotao-ios:test`.
- [X] T065 Performance check (SC-006; quickstart Q6; R4). In `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift`, add two `measure(metrics: [XCTClockMetric()])` tests with the 30-entry seed: cold Diary open until `diary.goalCard` exists (20 iterations), and a chip tap until `diary.goalCard`'s label changes. Record the 90th percentile and the device (Release build on the reference device if available, otherwise the iPhone Air simulator, and say which) in the Q6 row of `specs/003-diary-ui-redesign/quickstart.md`. Pass: open under 1.0 s, day switch under 0.3 s. If the switch fails, apply the R4 fallback in `DiaryDayContent.swift` and measure again. Verify: `npx nx run svotao-ios:test`.
- [X] T066 Capture the review screenshots (FR-035; quickstart Q9 step 1). Under `specs/003-diary-ui-redesign/review/`, save screenshots made with `xcrun simctl io booted screenshot` on the iPhone Air: Diary (today with data, an empty day, an over-target day, a day without targets) and the Breakdown, each in light and dark appearance, at the default size and at `accessibility-extra-extra-extra-large`, in Italian and English. Name them `diary-<state>-<light|dark>-<default|ax>-<it|en>.png`. Also check Reduce Transparency and Increase Contrast once (the tint must be gone) and note it in `verify-first.md`.
- [X] T067 **HIG review 1** (FR-035, SC-010; R14; quickstart Q9 steps 2–3). Run the `apple-design` skill (`.claude/skills/apple-design/`) in Review mode on the screenshots from T066 and in Code audit mode on `apps/svotao-ios/Svotao/Features/Diary/*` (the new files) and `apps/svotao-ios/Svotao/DesignSystem/ProgressRing.swift`. Cover accessibility, typography, colour, layout, navigation, dark appearance and Liquid Glass (`references/code-audit.md › Liquid Glass in code`). Compute the contrast with `node .claude/skills/apple-design/scripts/contrast.mjs` using the real asset hex values and the composited tint, never from screenshots. Confirm or adjust the thumbnail palette (R9). Create `specs/003-diary-ui-redesign/design-review.md` with the findings table (`id | severity | screen | finding | citation | status (fixed / deferred) | reason / commit`), the screenshot list, and the review 1 date.
- [X] T068 Fix the findings of review 1 in 003's files (only under `apps/svotao-ios/Svotao/Features/Diary/` new files, `ProgressRing.swift`, `Localizable.xcstrings`): every Critical and High finding, and each Medium or Low finding is either fixed or deferred with a written reason in `specs/003-diary-ui-redesign/design-review.md`. If a fix would need a change in a file on the collision list, defer it with that reason and flag it. Verify: `npx nx run svotao-ios:test`.
- [X] T069 **HIG review 2** (SC-010). Repeat the review of T067 on the fixed build with fresh screenshots (replace the files under `specs/003-diary-ui-redesign/review/`). Record in `specs/003-diary-ui-redesign/design-review.md` the review 2 date and the result. Pass: 0 open Critical or High findings and a written reason for every deferral.
- [X] T070 Run the manual validation Q1–Q10 from `specs/003-diary-ui-redesign/quickstart.md` and fill the results table at the bottom of that file (date, pass/fail, notes). Q1 and Q2 come from T015, T022 and T064. Q3 (including the SC-001 5-user test and the header at no more than ⅓ of the screen height), Q4 (**record the tap count for two months back**), Q5, Q7 (light, dark, AX5, VoiceOver, Reduce Motion, English, right-to-left, Accessibility Inspector audit) and Q8 (including the network proxy check, SC-008, and the pencil on today) are manual. Q6 comes from T065 and Q9 from T067–T069. For Q10 (SC-007) run the 5-task test. Mark anything that cannot be run (for example Health data for US1-6 on the simulator) as skipped with the reason.
- [X] T071 Final gate: run `npx nx run svotao-ios:test-kit`, `npx nx run svotao-ios:build` and `npx nx run svotao-ios:test` once more from a clean `npx nx run svotao-ios:generate`. Everything must be green with `AddFlowUITests` and `LabelScanFlowTests` unchanged.
- [ ] T072 **OPTIONAL, only after 002 US2 (T036/T040) has merged**: in `apps/svotao-ios/Svotao/Features/Diary/DiaryComponents.swift` delete the now unused `DayHeaderView`, `MacroBar` and `WaterCard` (R13.3). This is the only task that may touch that file, and it falls outside this feature's delivery. Do not run it while 002 is in flight. Verify: `npx nx run svotao-ios:build` and `npx nx run svotao-ios:test`.

---

## Dependencies & execution order

### Phase dependencies

- **Phase 1 Setup**: starts at once. T001 → T002. T003, T004 and T005 each need T002 for the seed and write the same file, `verify-first.md`, so run them one after the other.
- **Phase 2 Foundational**: depends on Phase 1 (T004's decision feeds T021). It **blocks every story**.
  - T006–T009 (tests) can be written in parallel, then T010–T014 (T010→T011 share one file, T014 needs T013's `Monogram`), then T015.
  - T016 can run any time in the phase; T017 follows T016.
  - T018 → T019 → T020 → T021 → T022.
- **Phases 3–8 (stories)**: all depend on Phase 2. They share `DiaryDayContent.swift`, `DiaryDayView.swift`, `DiaryRedesignUITests.swift` and `Localizable.xcstrings`, so run them **one after another in priority order** (US1 → US2 → US3 → US4 → US5 → US6). Inside a story only the marked [P] tasks run in parallel.
- **Phase 9 Polish**: depends on the stories it checks. T060–T065 need all stories. T066–T069 need T060–T065 done. T070–T071 come last. T072 is optional and external.

### Story independence

- **US1** needs only Phase 2. It is the MVP.
- **US2** needs only Phase 2 (the strip, the toolbar). It does not need US1's views, but both edit `DiaryDayContent.swift`.
- **US3** needs only Phase 2 (the cards, the kcal, the sheets). It does not need US1 or US2.
- **US4** builds on US3's card (it finishes the expansion behaviour and audits the preserved controls).
- **US5** needs only Phase 2 (water). Its look pass (T050) covers files from the other stories, so run it after them.
- **US6** needs Phase 2 and US1's `GoalCardView` (T057 adds the link). It can be dropped without affecting US1–US5 (spec Assumptions).

### Within each story

Tests first (check that they fail) → independent views [P] → wiring in `DiaryDayContent.swift`/`DiaryDayView.swift` → strings → the `:test` run.

---

## Parallel examples

```text
Foundational tests (different files):
  T006 DaySummaryTests.swift      T007 WeekStripTests.swift
  T008 MealCardSummaryTests.swift T009 MonogramTests.swift

Foundational implementation (different files; T010→T011 are sequential, same file):
  T010 DaySummary.swift (part 1)  T012 WeekStrip.swift
  T013 Monogram.swift             T016 ProgressRing.swift      T018 DiaryQueriesTests.swift

US1 views:  T024 DiaryHeaderBackground.swift | T025 GoalCardView.swift | T026 MacroTilesView.swift
US3 views:  T038 FoodThumbnailStack.swift (then T039 MealCardView.swift uses it)
US5 view:   T048 WaterCardView.swift
```

Stories 2, 4 and 6 are mostly sequential inside one file (`WeekStripView.swift`, `DailyBreakdownView.swift`). Do not run those tasks in parallel.

---

## Implementation strategy

### MVP first

1. Phase 1 Setup (seed, three verify-first decisions).
2. Phase 2 Foundational (NutritionCore logic with tests, `ProgressRing`, bounded queries, `DiaryDayContent`).
3. Phase 3 US1 (header, goal card, macro tiles).
4. **Stop and validate**: run T029, and quickstart Q3 on the iPhone Air. The Diary already answers "what can I still eat today?".

### Incremental delivery

- Add US2 (week strip) → test → US3 (meal cards) → test. After these three, every P1 story is delivered.
- Add US4 (nothing lost) and US5 (water, look and accessibility) → test.
- Add US6 (Daily Breakdown) → test. It may be dropped without affecting US1–US5.
- Run Polish: localisation, identifiers, scope guard, 002 regression, performance, the two HIG reviews, the Q1–Q10 record.

### Constraints that apply throughout

- No change to stored data, export, schema or network (FR-024). No pictures.
- 002 stays untouched (FR-036): its suites pass unchanged after every story. If a 002 test fails, fix 003.
- Delegation: implement with Haiku subagents and keep research or review with Sonnet/Opus, per `CLAUDE.md › Working with subagents`.

---

## FR coverage

| FR | Task(s) |
|---|---|
| FR-001 | T024, T027, T067 |
| FR-002 | T011, T025, T027, T057 |
| FR-003 | T025, T054 |
| FR-004 | T026 |
| FR-005 | T025, T026, T023 |
| FR-006 | T006, T025, T026, T054 |
| FR-007 | T012, T031, T032 |
| FR-008 | T031 |
| FR-009 | T012, T018, T030, T031 |
| FR-010 | T030, T033, T034 |
| FR-011 | T030, T032 |
| FR-012 | T030, T033 |
| FR-013 | T007, T032, T033 |
| FR-014 | T014, T038, T039, T040 |
| FR-015 | T037, T040 |
| FR-016 | T037, T038, T039 |
| FR-017 | T013, T038 |
| FR-018 | T043, T044 |
| FR-019 | T037, T039, T040 |
| FR-020 | T043, T045 |
| FR-021 | T045 |
| FR-022 | T047, T048, T049 |
| FR-023 | T033, T045, T063 |
| FR-024 | T063 (guard), constraint in every task |
| FR-025 | T054, T055, T053 |
| FR-026 | T055, T053 |
| FR-027 | T056, T053 |
| FR-028 | T055, T053 |
| FR-029 | T024, T050, T067 |
| FR-030 | T026, T032, T047, T050 |
| FR-031 | T031, T039, T048, T062 |
| FR-032 | T016, T032, T044, T050 |
| FR-033 | T028, T035, T041, T051, T058, T060, T061 |
| FR-034 | T024, T050 (no custom glass, native controls), T067 |
| FR-035 | T066, T067, T068, T069 |
| FR-036 | T022, T042, T063, T064 |

All 36 FRs are covered by at least one task. SC coverage: SC-001 and SC-007 in T070 (user tests), SC-002 in T070 (tap count), SC-003 in T037, SC-004 and SC-011 in T064, SC-005 in T050 and T070, SC-006 in T065, SC-008 in T070, SC-009 in T060 and T061, SC-010 in T067–T069.

---

## Notes

- **SC-002 (resolved 2026-12-17)**: "two months back in at most 3 taps" takes **4 taps** with the native calendar (open the calendar, month chevron twice, the day). The spec owner accepted SC-002 as is. No custom calendar is built (FR-034; R5).
- **Closed 2026-12-17 by the spec owner**: T065 accepted with the in-app figures (Diary screen appears in p90 308 ms, day switch p90 158 ms; cold app launch p90 3.0 s is app startup outside 003). T070 closed with the automated checks done; the manual device and user checks listed in quickstart.md (Open items) were not run. T072 stays optional until 002 US2 merges.
- **SC-007 task 4 (resolved 2026-12-17)**: corrected in the spec to "delete an entry", in line with FR-020, which excludes undo.
- Known limit (R15): on an English device the Diary shows mixed language, because meal names and other shared strings stay Italian until 002 US6 is done. SC-009 covers only 003's strings.
- Known behaviour (R11): the pencil edits targets from today on; a past day keeps the target in force on it. Test US6-4 on today.
- The unused `DayHeaderView`, `MacroBar`, `WaterCard` (in `DiaryComponents.swift`) and `CopyMealButton` (in `CopyMealView.swift`) are left on purpose. T072 is the only, optional cleanup, and only after 002 US2 merges.
- Commit after each checkpoint. Keep each commit to the files its tasks name.
