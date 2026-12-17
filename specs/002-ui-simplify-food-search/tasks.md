---
description: "Task list for feature 002: a simpler, search-first Svotao"
---

# Tasks: A simpler, search-first Svotao — whole-app UI overhaul and seamless food search

**Input**: Design documents from `specs/002-ui-simplify-food-search/`: plan.md, spec.md, audit.md, research.md, data-model.md, contracts/ (merged-search, yazio-client, symbols, ui-flows, export-format-amendment, yazio-fixtures), quickstart.md

**Tests**: included. The contracts define test lists (`merged-search.md › Tests`, `yazio-client.md › Tests`, `export-format-amendment.md › Tests`), and the plan requires Swift Testing for SvotaoKit and XCUITest for the flows. Write each test task before the code it covers and check that it fails first.

**Organization**: grouped by user story (spec.md). Paths are relative to the repository root.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 … US6, from spec.md

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: project configuration and test data used by every later phase.

- [X] T001 Copy the five JSON files from `specs/002-ui-simplify-food-search/contracts/yazio-fixtures/` to `apps/svotao-ios/SvotaoKit/Tests/Fixtures/yazio-api/`, and register the folder as a test resource in `apps/svotao-ios/SvotaoKit/Package.swift`
- [X] T002 [P] In `apps/svotao-ios/project.yml`, add `knownRegions: [it, en, Base]` under `options`, and set `SWIFT_EMIT_LOC_STRINGS: YES` and `LOCALIZATION_PREFERS_STRING_CATALOGS: YES` for the `Svotao` and `SvotaoWidgets` targets (research R7). Run `npx nx run svotao-ios:generate` and `npx nx run svotao-ios:build`
- [X] T003 [P] Create the folder `apps/svotao-ios/Svotao/DesignSystem/` and the asset catalogue `apps/svotao-ios/Svotao/DesignSystem/Colors.xcassets` with the colour sets `RingEnergy`, `RingProtein`, `RingCarbs`, `RingFat` (light, dark and increased-contrast values from `contracts/ui-flows.md › Day header`) and `Warning` (system yellow). The catalogue also holds an empty `AppIcon.appiconset`, needed because `ASSETCATALOG_COMPILER_APPICON_NAME` is set and this is the app's first asset catalogue. Add the folder to the `Svotao` target sources in `apps/svotao-ios/project.yml`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: the lookup engine, the model fields and the shared UI components that every story uses.

**⚠️ CRITICAL**: no user story work starts before this phase is done.

### Tests first (SvotaoKit)

- [X] T004 [P] Write `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/YazioClientTests.swift` with every case in `contracts/yazio-client.md › Tests`, using the fixtures from T001 and a stub `URLProtocol`. The URL assertion checks that `sex=male` is always the value and that no `Authorization` or `X-Yazio-*` header is set
- [X] T005 [P] Write `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/MergedSearchTests.swift` with every case in `contracts/merged-search.md › Tests`, using a `TestClock` and stub `SearchProvider`s. Cases include: the "both timings" case; `search-text-nutella.json` → 38 rows; the dedup and survivor rules for `data-model.md` `SearchCandidate.dedupKey` and `SearchCandidate.isVerified`; and the cooldown for `ProviderHealth.cooldownUntil`
- [X] T006 [P] Write `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/BarcodeLookupTests.swift` with one test per row of the table in `contracts/merged-search.md › Barcode`
- [X] T007 [P] Add to `apps/svotao-ios/SvotaoKit/Tests/PortabilityTests/ExportRoundTripTests.swift` the two cases in `contracts/export-format-amendment.md › Tests`

### SvotaoKit implementation

- [X] T008 Extend `RemoteProduct` in `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/OFFModels.swift` with `source` (`openFoodFacts` | `yazio`) and `sourceProductId`, and set them in `OFFClient` (`apps/svotao-ios/SvotaoKit/Sources/FoodLookup/OFFClient.swift`)
- [X] T009 [P] Create `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/YazioModels.swift`, with the decodable search hit and detail types and the mapping to `SearchCandidate` and `RemoteProduct` per `contracts/yazio-client.md › Response mapping`. It covers the nutrient key table and the × 100 conversion in research R2, `base_unit` → `Basis`, the servings label table, and dropping `is_deleted`
- [X] T010 Create `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/YazioClient.swift`, conforming to `YazioLookup` per `contracts/yazio-client.md`:
  - the request URLs with the fixed `sex=male`, and `countries`/`locales` taken from an injected `Locale`;
  - an ephemeral `URLSession` with no cookies, and the generic User-Agent;
  - a 5 s timeout and a `TokenBucket` of 30/min;
  - the barcode procedure (search by EAN, then at most 3 detail calls, matching on `eans`);
  - the error table.
  
  Done when T004 passes
- [X] T011 [P] Create `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/SearchRanking.swift`:
  - `fold(_:)`;
  - the same-product rule (equal barcode, or equal folded name + basis + kcal within 3%);
  - the survivor order (library, OFF, verified YAZIO, YAZIO score);
  - the ranking bands (exact, prefix, contains, others; complete before incomplete).
  
  These implement `data-model.md` `SearchCandidate.dedupKey` and `SearchCandidate.rankScore`
- [X] T012 Create `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/MergedSearch.swift`: the `SearchProvider` protocol, implementing `data-model.md` `SearchProvider.id`, `SearchProvider.debounce` (0 ms / 300 ms / 1 s), `SearchProvider.timeout` (5 s) and `SearchProvider.isEnabled`; plus `MergedSearchState`, `ProviderHealth` and the `MergedSearch` observable. It covers generations, per-provider debounce, cancellation, the per-query cache, the cooldown (60 s or `Retry-After`), skipping silently on an empty bucket, `loadMore()` for OFF only, and the stability rule (re-rank until the first scroll or touch, then append only) per `contracts/merged-search.md`. Done when T005 passes
- [X] T013 Create `apps/svotao-ios/SvotaoKit/Sources/FoodLookup/BarcodeLookup.swift`: library-first lookup, then OFF and YAZIO in parallel with 5 s each, and the merge table in `contracts/merged-search.md › Barcode`. The merged result sets `RemoteProduct.source = openFoodFacts` with a secondary source of `yazio` and lists conflicting values. Done when T006 passes
- [X] T014 [P] Add `secondarySource`, `sourceProductId`, `sourceFetchedAt` and `lastUsedAt` as optional fields to the food DTO in `apps/svotao-ios/SvotaoKit/Sources/Portability/SvotaoBackup.swift`, keeping `currentSchemaVersion = 1` (`contracts/export-format-amendment.md`)
- [X] T015 [P] Create `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/YazioLiveTests.swift`, enabled only with `YAZIO_LIVE_TESTS=1` (same pattern as `OFFLiveTests`). It covers text search for "nutella" and barcode `3017620422003`

### App model and data

- [X] T016 In `apps/svotao-ios/Svotao/Persistence/Models/Models.swift`:
  - add the case `data-model.md` `FoodSource.yazio`;
  - add the new optional properties `data-model.md` `Food.secondarySourceRaw`, `Food.sourceProductId`, `Food.sourceFetchedAt` and `Food.lastUsedAt`;
  - keep `data-model.md` `Food.offLastFetched` unchanged.
  
  No `VersionedSchema`: the changes are additive (research R5)
- [X] T017 In `apps/svotao-ios/Svotao/Persistence/Repositories/Repositories.swift`:
  - set `data-model.md` `Food.lastUsedAt` in `DiaryRepository.log` and `copy`;
  - rewrite `FoodRepository.search` to filter with a `#Predicate` on name and brand, sort by `isFavorite` then `lastUsedAt`, with `fetchLimit` 30 (research R4);
  - add a one-time backfill of `lastUsedAt` from `max(entries.loggedAt)`, run from `apps/svotao-ios/Svotao/App/SvotaoApp.swift` and guarded by a `UserDefaults` flag
- [X] T018 In `apps/svotao-ios/Svotao/Persistence/Repositories/Repositories.swift`, add `FoodSaver.saveOnline(_ product: RemoteProduct)`:
  - it stores `data-model.md` `Food.sourceRaw` (`openFoodFacts` or `yazio`), `Food.secondarySourceRaw`, `Food.sourceProductId` and `Food.sourceFetchedAt`, and `Food.offLastFetched` for OFF;
  - it sets `data-model.md` `Food.barcode` from the scan, or from a single unused `eans` code for YAZIO foods;
  - it adds `updateFromSource(_ food:, with product:)` for FR-009a (`data-model.md` `Food` › State for FR-009a)
- [X] T019 [P] Map the four new food fields in both directions in `apps/svotao-ios/Svotao/Features/Settings/BackupMapper.swift`, and backfill `lastUsedAt` after importing an older backup. Done when T007 passes
- [X] T020 In `apps/svotao-ios/Svotao/App/Dependencies.swift`:
  - add the YAZIO client, the setting `data-model.md` `yazioSearchEnabled` (App Group `UserDefaults`, default `true`), and a factory `makeMergedSearch()` returning a `MergedSearch` with the library, OFF and YAZIO providers;
  - add `BarcodeLookup`;
  - remove the "only on explicit submit" comment and update `LookupError.userMessage` so it names the source

### Design system (shared UI)

- [X] T021 [P] Create `apps/svotao-ios/Svotao/DesignSystem/SvotaoAction.swift`: an enum with every action in `contracts/symbols.md` (symbol, Italian and English title via `LocalizedStringResource`) implementing `data-model.md` `SvotaoAction`, plus `SvotaoButton(action:role:perform:)`, which renders `Label` with the adaptive style and `accessibilityShowsLargeContentViewer`
- [X] T022 [P] Create `apps/svotao-ios/Svotao/DesignSystem/AdaptiveLabelStyle.swift`: icon only below `.accessibility1`, title and icon at or above it (research R9)
- [X] T023 [P] Create `apps/svotao-ios/Svotao/DesignSystem/InlineFeedback.swift` (a bottom safe-area banner for save failures, announced with `AccessibilityNotification.Announcement`) and `FieldError` (a footnote row with `exclamationmark.triangle` in the `Warning` role) per research R11
- [X] T024 [P] Create `apps/svotao-ios/Svotao/DesignSystem/UndoBanner.swift`: a banner with `arrow.uturn.backward` and "Annulla eliminazione", visible for at least 5 s after `data-model.md` `UndoableAction.createdAt`, dismissed when its `UndoableAction.screen` goes away
- [X] T025 [P] Create `apps/svotao-ios/Svotao/DesignSystem/DayRings.swift` per research R8 and `contracts/ui-flows.md › Day header`:
  - a 120 pt calorie ring and three 44 pt macro rings with text values;
  - a second lap and the "+N" overrun with a symbol;
  - a `ViewThatFits` stacked layout at accessibility sizes;
  - one combined VoiceOver label;
  - no animation with Reduce Motion;
  - SwiftUI previews for under, at and over target

**Checkpoint**: `npx nx run svotao-ios:test-kit` passes (Q1), the app builds, and the shared components render in previews.

---

## Phase 3: User Story 1 - Find any food by just typing (Priority: P1) 🎯 MVP

**Goal**: three tabs; Add opens from "+" straight into one merged search that queries the library at once, YAZIO after 300 ms and OFF after 1 s, with no button, no source sections and automatic paging.

**Independent Test**: quickstart Q3 steps 1–5, 7 and 8. A tap on a result may still open the existing product screens until US2 lands.

### Tests for User Story 1

- [X] T026 [P] [US1] Write `apps/svotao-ios/SvotaoUITests/AddFlowUITests.swift`:
  - the "+" of Pranzo opens a focused search titled Pranzo;
  - typing "yog" shows the seeded yogurt without Return;
  - the toolbar shows the barcode, label, describe and more icons;
  - the tab bar has exactly three tabs.
  
  Use the existing UI test profile seed in `apps/svotao-ios/Svotao/App/SvotaoApp.swift`

### Implementation for User Story 1

- [X] T027 [US1] In `apps/svotao-ios/Svotao/Features/Diary/RootView.swift`, remove `Tab.add`, the `Color.clear` tab and its `onChange` hijack; use filled tab symbols (`book.fill`, `chart.xyaxis.line`, `gearshape.fill`); keep the intent, backup and onboarding sheets (FR-021, A-02)
- [X] T028 [US1] Create `apps/svotao-ios/Svotao/Features/FoodSearch/AddFoodSheet.swift` per `contracts/ui-flows.md › Add sheet: search`:
  - a `NavigationStack` with a meal-title menu and a system close button;
  - `.searchable` focused on appear;
  - a bottom toolbar with `SvotaoAction.scanBarcode`, `.scanLabel` and `.describeMeal`, and a `.more` menu (manual entry, recipes) pushing the existing `BarcodeScanView`, `LabelScanFlow`, `AssistantView`, `FoodFormView` and `RecipeListView`;
  - dismissing on log (FR-022 … FR-024)
- [X] T029 [US1] Create `apps/svotao-ios/Svotao/Features/FoodSearch/SearchResultsList.swift`, which renders `MergedSearchState`:
  - idle favourites and recents;
  - rows with name, brand, kcal per 100, and a source tag (OFF / YAZIO) or the saved mark from `contracts/symbols.md › Status symbols`;
  - a progress row and `loadMore()` when the last row appears;
  - the offline and missing-sources notes;
  - reporting the first scroll or touch to `MergedSearch`;
  - the `ContentUnavailableView` empty state with the manual-entry, recipes, barcode and label actions (FR-001 … FR-008, FR-036)
- [X] T030 [US1] Wire `AddFoodSheet` to `AppDependencies.makeMergedSearch()` in `apps/svotao-ios/Svotao/Features/FoodSearch/AddFoodSheet.swift`, feeding `update(query:)` from the search text and passing `yazioSearchEnabled`. Results open the existing `LogFoodView` (library) or `RemoteProductView` (online) until T036 replaces them
- [X] T031 [US1] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift`, add a toolbar "+" (`SvotaoAction.add`) that presents `AddFoodSheet` for the meal of the current time, and route the existing per-meal "Aggiungi" to `AddFoodSheet(day:slot:)`. US3 removes the rows themselves
- [X] T032 [US1] Add the "Cerca anche su YAZIO" toggle (default on) with a one-line footer to `apps/svotao-ios/Svotao/Features/Settings/SettingsView.swift` under "I tuoi dati", bound to `data-model.md` `yazioSearchEnabled` (FR-012a)
- [X] T033 [US1] Rewrite the privacy and data-source texts in `apps/svotao-ios/Svotao/Features/Settings/AboutView.swift` to list OFF and YAZIO and what each receives, naming YAZIO as an unofficial source (FR-012b, FR-012e, A-09)

**Checkpoint**: US1 works on its own: search from the diary finds saved and online foods by just typing.

---

## Phase 4: User Story 2 - Log a found food in one screen (Priority: P1)

**Goal**: one logging screen for library foods, OFF and YAZIO results, barcode results and recipes; values read-only unless missing; the online food is saved on "Registra".

**Independent Test**: quickstart Q3 step 6 and Q5; count taps for SC-001, SC-002 and SC-003.

### Tests for User Story 2

- [X] T034 [P] [US2] Add to `apps/svotao-ios/SvotaoUITests/AddFlowUITests.swift`:
  - an online result → one screen with quantity, meal and summary → "Registra" → back on the diary with the entry (3 taps);
  - a result with missing values shows only the missing fields and keeps "Registra" disabled until they are filled
- [X] T035 [P] [US2] Write `apps/svotao-ios/SvotaoTests/LogFoodTests.swift`:
  - saving a YAZIO product stores `data-model.md` `Food.sourceRaw` = `yazio`, `Food.sourceProductId` and `Food.sourceFetchedAt`;
  - FR-009a: a saved food with newer source values is unchanged until `updateFromSource` runs, and past `DiaryEntry.nutrientsSnapshot` values never change

### Implementation for User Story 2

- [X] T036 [US2] Create `apps/svotao-ios/Svotao/Features/FoodSearch/LogFoodScreen.swift` per `contracts/ui-flows.md › Logging screen`:
  - inputs: a library `Food`, a `RemoteProduct` or a `Recipe`;
  - name, brand and source line;
  - `QuantityField` with the default first serving × 1, else 100 g/ml;
  - a meal picker preset from the sheet;
  - a live read-only summary, and "Modifica valori" pushing `NutrientFields`;
  - inline fields for missing values only, with `FieldError`;
  - the newer-values comparison with "Aggiorna valori" (FR-009a);
  - the one-line data attribution;
  - a prominent "Registra" that calls `OnlineFoodSaver.saveOnline` (in `Svotao/Features/FoodSearch/OnlineFoodSaver.swift`) for remote products and then logs (FR-025, FR-026)
- [X] T037 [US2] When an online result is opened, fetch the YAZIO detail (`YazioClient.product(id:)`) to fill sugars, saturated fat, fiber, salt and servings before saving (research R2), in `apps/svotao-ios/Svotao/Features/FoodSearch/LogFoodScreen.swift`. Fall back to the hit's values if the detail fails
- [X] T038 [US2] Route every result in `apps/svotao-ios/Svotao/Features/FoodSearch/SearchResultsList.swift` and `RecipeListView` (`apps/svotao-ios/Svotao/Features/Recipes/RecipeListView.swift`) to `LogFoodScreen`, and fold `RecipeLogView` into it (servings or grams)
- [X] T039 [US2] In `apps/svotao-ios/Svotao/Features/BarcodeScan/BarcodeScanView.swift`:
  - resolve codes with `BarcodeLookup`;
  - open `LogFoodScreen` when found, showing a source conflict when OFF and YAZIO disagree;
  - when not found, show a `ContentUnavailableView` with "Scansiona etichetta" (prominent) and "Inserisci a mano", passing the code automatically and removing the copy-code step;
  - shorten the overlay to one line and keep its material (functional layer) (FR-012d)
- [X] T040 [US2] Delete `apps/svotao-ios/Svotao/Features/FoodSearch/AddEntrySheet.swift` (move `QuantityField`/`NutrientSummary` users if needed), `apps/svotao-ios/Svotao/Features/FoodSearch/FoodSearchView.swift`, `apps/svotao-ios/Svotao/Features/FoodSearch/RemoteProductView.swift` and `apps/svotao-ios/Svotao/Features/Recipes/RecipeLogView.swift`. Update `apps/svotao-ios/Svotao/Intents/` callers and `RootView` so nothing references them
- [X] T041 [P] [US2] Add "Simula codice a barre" to `apps/svotao-ios/Svotao/Features/Settings/DebugMenuView.swift` (DEBUG only), which runs the barcode flow with a typed code, for quickstart Q5 on the simulator

**Checkpoint**: US1 and US2 together give the full add-and-log path in at most 3 taps.

---

> **Skipped by the user on 2026-12-16**: the diary rebuild (US3), the diary part of the US4 sweep, and the English localisation (US6) are out of this round. Their audit findings are marked postponed in the re-audit.

## Phase 5: User Story 3 - A calm diary that puts the day first (Priority: P1)

**Goal**: a ring header; meal headers with "+" and a menu; no action rows; entry menus and swipe actions; delete with undo (with Health rewrite); title plus arrows plus calendar; a compact suggestions/recurring block; a quick water row.

**Independent Test**: quickstart Q6.

### Tests for User Story 3

- [ ] T042 ~~SKIPPED (user, 2026-12-16)~~ [P] [US3] Write `apps/svotao-ios/SvotaoTests/UndoTests.swift`: deleting and undoing an entry restores every field and the same `data-model.md` `DiaryEntry.id`, with `DiaryEntry.healthKitSyncVersion` + 1 (research R6); undoing a deleted recurring meal and a deleted recipe restores them
- [ ] T043 ~~SKIPPED (user, 2026-12-16)~~ [P] [US3] Write `apps/svotao-ios/SvotaoUITests/DiaryUITests.swift`:
  - an empty day shows 0 action rows (SC-005);
  - swipe → Elimina → "Annulla eliminazione" brings the entry back;
  - the previous-day arrow ×3, then "Oggi";
  - a horizontal swipe on a row never changes the day;
  - meal header menu → "Copia da un altro giorno"

### Implementation for User Story 3

- [ ] T044 ~~SKIPPED (user, 2026-12-16)~~ [US3] Add `DiaryRepository.restore(_ snapshot:)` in `apps/svotao-ios/Svotao/Persistence/Repositories/Repositories.swift`. It re-inserts with the original id and bumps `data-model.md` `DiaryEntry.healthKitSyncVersion`, so the existing save path rewrites the Health correlation. Add matching restore paths for `RecurringMeal` and `Recipe`
- [ ] T045 ~~SKIPPED (user, 2026-12-16)~~ [US3] Create `apps/svotao-ios/Svotao/Features/Diary/UndoController.swift`:
  - it holds the latest `data-model.md` `UndoableAction` (`UndoableAction.kind`, `UndoableAction.snapshot`, `UndoableAction.createdAt`, `UndoableAction.screen`);
  - it registers it with the scene `UndoManager` for shake to undo;
  - it drives `UndoBanner`
- [ ] T046 ~~SKIPPED (user, 2026-12-16)~~ [US3] Replace `DayHeaderView` and `MacroBar` in `apps/svotao-ios/Svotao/Features/Diary/DiaryComponents.swift` with `DayRings` (FR-030d, FR-030b, A-17), keeping the active-energy budget logic
- [ ] T047 ~~SKIPPED (user, 2026-12-16)~~ [US3] Rebuild the water row in `apps/svotao-ios/Svotao/Features/Diary/DiaryComponents.swift`:
  - one tap adds 250 ml;
  - a menu offers 150, 330 and 500 ml and "Altro…", which opens a medium-detent sheet with a number field;
  - remove the alert (FR-030c, A-10)
- [ ] T048 ~~SKIPPED (user, 2026-12-16)~~ [US3] Rebuild the meal sections in `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift`:
  - a header with name, kcal, a `SvotaoAction.addToMeal` "+" and a `.more` menu with "Copia da un altro giorno";
  - remove the "Aggiungi" and `CopyMealButton` rows (FR-027, A-07)
- [ ] T049 ~~SKIPPED (user, 2026-12-16)~~ [US3] In `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift`, give entry rows:
  - swipe actions (delete, duplicate) and a context menu (edit quantity, duplicate, move to another meal or day, delete) built from `SvotaoAction`;
  - delete without an alert, through `UndoController` (FR-028, FR-029, A-11)
- [ ] T050 ~~SKIPPED (user, 2026-12-16)~~ [US3] Reduce `EntryEditView` in `apps/svotao-ios/Svotao/Features/Diary/DiaryComponents.swift` to quantity, unit and meal (a medium-detent sheet, "Salva"/"Annulla"). Add a separate `MoveEntryView` sheet (day and meal) used by the "Sposta…" menu item, and remove "Copia nel giorno e pasto scelti" and "Elimina voce" (A-14)
- [ ] T051 ~~SKIPPED (user, 2026-12-16)~~ [US3] Simplify `apps/svotao-ios/Svotao/Features/Diary/CopyMealView.swift`:
  - the target is the header's day and meal;
  - the user chooses only the source day (default yesterday) and "all of the meal" or "the whole day";
  - a "Copia" confirmation;
  - inline `FieldError` instead of red text
- [ ] T052 ~~SKIPPED (user, 2026-12-16)~~ [US3] Replace the diary toolbar in `apps/svotao-ios/Svotao/Features/Diary/DiaryDayView.swift`:
  - a short title ("Oggi", "Ieri", "Domani" or a short date, under 15 characters) as a button that opens a calendar sheet;
  - `SvotaoAction.previousDay`/`.nextDay` arrows beside it;
  - an "Oggi" text button only when another day is shown;
  - the "+" from T031;
  - no day swipe (FR-030, A-13)
- [ ] T053 ~~SKIPPED (user, 2026-12-16)~~ [US3] Merge `apps/svotao-ios/Svotao/Features/Suggestions/SuggestionsSection.swift` and `apps/svotao-ios/Svotao/Features/Recurring/RecurringCardsSection.swift` into one compact block rendered by `DiaryDayView`:
  - a tap logs or confirms;
  - a swipe skips;
  - no buttons in rows;
  - hidden when empty;
  - the missing-items error shown via `InlineFeedback`, with localised text (FR-030a, A-20)
- [ ] T054 ~~SKIPPED (user, 2026-12-16)~~ [US3] Add the delete-with-undo pattern from T045 to `apps/svotao-ios/Svotao/Features/Recurring/RecurringMealList.swift` and `apps/svotao-ios/Svotao/Features/Recipes/RecipeListView.swift` (FR-029)

**Checkpoint**: Q6 passes; the diary has no action rows, and undo works with Health on.

---

## Phase 6: User Story 4 - Icon-first, short copy across the whole app (Priority: P2)

**Goal**: every screen in the FR-031 inventory uses `SvotaoAction` symbols, at most one line of helper text (with the rest behind `info.circle`), the system close button versus "Annulla" only for discarding changes, inline errors, and action-based empty states. This also covers the remaining audit fixes (A-01, A-12, A-15, A-16, A-18, A-19, A-21, A-22, A-23, A-24).

**Independent Test**: quickstart Q7 (VoiceOver and largest text), plus a before/after word count per screen recorded in `audit.md`.

- [X] T055 [P] [US4] Create `apps/svotao-ios/Svotao/DesignSystem/InfoButton.swift`: an `info.circle` button (`SvotaoAction.info`) that shows its text in a popover on iPhone (a sheet at accessibility sizes) (FR-016)
- [X] T056 [P] [US4] Progress, in `apps/svotao-ios/Svotao/Features/Progress/ProgressScreen.swift`:
  - the target line becomes dashed and neutral, with a direct "Obiettivo N" label;
  - bars use `RingEnergy`;
  - add `accessibilityChartDescriptor` summaries to both charts;
  - the empty weight state becomes a `ContentUnavailableView` with "Registra peso";
  - the toolbar uses `SvotaoAction.logWeight` (A-01, A-22)
- [X] T057 [P] [US4] Turn the target proposal in `apps/svotao-ios/Svotao/Features/Progress/TargetProposalCard.swift` into a plain list section with a prominent "Applica" and "Ignora", with no `.regularMaterial` (A-18)
- [X] T058 [P] [US4] Onboarding, in `apps/svotao-ios/Svotao/Features/Onboarding/OnboardingFlow.swift`: move the formula explanation into `InfoButton`, cut the footers to one line, and use `FieldError` for range errors (A-15). Keep the "not medical advice" notice in full
- [X] T059 [P] [US4] Settings screens:
  - `apps/svotao-ios/Svotao/Features/Settings/RemindersSettingsView.swift`, `apps/svotao-ios/Svotao/Features/Settings/DataPortabilityView.swift` and `apps/svotao-ios/Svotao/Features/Settings/TargetsView.swift`: one-line footers plus `InfoButton`, inline errors via `FieldError`/`InlineFeedback`, and the warning label in the `Warning` role with its symbol (A-15, A-16);
  - `apps/svotao-ios/Svotao/Features/Settings/HealthSettingsView.swift`: "Collega a Salute" (A-21), keeping the Health permission text in full
- [X] T060 [P] [US4] `apps/svotao-ios/Svotao/Features/Settings/EraseAllView.swift` and `apps/svotao-ios/Svotao/Features/Settings/AboutView.swift`: check the required notices stay in full (FR-016), and replace the success label and error alert with `InlineFeedback` where it isn't the erase confirmation
- [X] T061 [P] [US4] Label scan, in `apps/svotao-ios/Svotao/Features/LabelScan/LabelScanView.swift`, `apps/svotao-ios/Svotao/Features/LabelScan/LabelReviewView.swift` and `apps/svotao-ios/Svotao/Features/LabelScan/LabelScanFlow.swift`:
  - the capture button becomes `.font(.largeTitle)` with `imageScale(.large)` instead of `.system(size: 56)` (A-23);
  - errors use `FieldError`/`InlineFeedback`;
  - the save-failure alert is replaced by `InlineFeedback`
- [X] T062 [P] [US4] Manual food form, in `apps/svotao-ios/Svotao/Features/FoodSearch/FoodFormView.swift`: per-field `FieldError`, the consistency warning in the `Warning` role with its symbol, and the bottom error rows removed (A-12, A-16)
- [X] T063 [P] [US4] Assistant, in `apps/svotao-ios/Svotao/Features/Assistant/AssistantView.swift`:
  - the "Chiudi" text becomes the system close button;
  - the footer becomes one line;
  - "stima" uses the `questionmark.circle` status symbol;
  - inline errors (A-15, A-19)
- [X] T064 [P] [US4] Recipes, in `apps/svotao-ios/Svotao/Features/Recipes/RecipeEditorView.swift`: the grams field gets a flexible width instead of `frame(width: 90)` (A-23), "Aggiungi ingrediente" uses `SvotaoAction.add`, the footer becomes one line, there are inline errors, and the ingredient picker's "Chiudi" becomes the system close button (A-19)
- [X] T065 [P] [US4] Recurring meals, in `apps/svotao-ios/Svotao/Features/Recurring/RecurringMealEditor.swift` and `apps/svotao-ios/Svotao/Features/Recurring/RecurringMealList.swift`: one-line footers, `SvotaoAction` icons, inline errors, and close/cancel per `contracts/symbols.md`
- [X] T066 [P] [US4] Weight entry, in `apps/svotao-ios/Svotao/Features/Progress/WeightEntryView.swift`: a one-line footer, and the range error as `FieldError` (A-15)
- [X] T067 [US4] Sweep every file under `apps/svotao-ios/Svotao/Features/`:
  - every icon-only button goes through `SvotaoButton`;
  - no hard-coded `.orange`, `.yellow`, `.blue` or `.red` carries meaning outside `contracts/symbols.md › Colour roles` (A-16, A-24);
  - sheets without changes use the system close button and "Annulla" appears only where edits are discarded (A-19);
  - no helper text runs longer than one line except the required notices.
  
  Record the before/after visible word count per screen in `specs/002-ui-simplify-food-search/audit.md` under a new "Copy pass" table

**Checkpoint**: every screen in the inventory follows `contracts/symbols.md`, and Q7 passes in Italian.

---

## Phase 7: User Story 6 - The whole app in English too (Priority: P2)

**Goal**: every user-facing string in Italian and English, following the device language; day names, dates and units from the locale.

**Independent Test**: quickstart Q2 (`check-l10n`) and Q7 with `-AppleLanguages (en)`.

- [ ] T068 ~~SKIPPED (user, 2026-12-16)~~ [P] [US6] Write `apps/svotao-ios/SvotaoUITests/EnglishLaunchUITests.swift`: launch with `-AppleLanguages (en) -AppleLocale en_US`, visit the diary, Add, the logging screen, progress and settings, and assert that a list of known Italian labels ("Colazione", "Registra", "Impostazioni", "Aggiungi") is absent and the English ones are present
- [ ] T069 ~~SKIPPED (user, 2026-12-16)~~ [P] [US6] Replace the hand-built strings:
  - `RecurringWeekdays.names` in `apps/svotao-ios/Svotao/Features/Recurring/RecurringCardsSection.swift` (or its US3 replacement) with `Calendar.current.weekdaySymbols` ordered Monday first;
  - the recurring error text with `String(localized:)`;
  - the row details in `apps/svotao-ios/Svotao/Features/FoodSearch/SearchResultsList.swift` with localised interpolation and `Measurement`/`FormatStyle`;
  - `LookupError.userMessage` in `apps/svotao-ios/Svotao/App/Dependencies.swift`, checked for every string
- [ ] T070 ~~SKIPPED (user, 2026-12-16)~~ [US6] Create `apps/svotao-ios/scripts/check-localizations.sh` (fails when any key in a `.xcstrings` lacks an `en` value with state `translated`) and add the Nx target `check-l10n` to `apps/svotao-ios/project.json` (research R7)
- [ ] T071 ~~SKIPPED (user, 2026-12-16)~~ [US6] Extract and translate the app catalogue:
  - first make `en` a known region: XcodeGen 2.49 ignores `options.knownRegions` (found in T002), and derives the list from `.lproj` folders, so add `apps/svotao-ios/Svotao/Resources/en.lproj/InfoPlist.strings` (and `it.lproj/InfoPlist.strings`), then check `grep -A4 knownRegions Svotao.xcodeproj/project.pbxproj` lists `en`;
  - run `xcodebuild -exportLocalizations -project apps/svotao-ios/Svotao.xcodeproj -localizationPath <tmp> -exportLanguage en`;
  - translate every string in the generated `en.xcloc` (US English, the same terms as `contracts/symbols.md`);
  - import it with `xcodebuild -importLocalizations`;
  - commit `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`
- [ ] T072 ~~SKIPPED (user, 2026-12-16)~~ [US6] Create and fill `apps/svotao-ios/SvotaoWidgets/Localizable.xcstrings` for the widget strings, and `apps/svotao-ios/Svotao/Resources/AppShortcuts.xcstrings` for the Siri phrases in `apps/svotao-ios/Svotao/Intents/SvotaoShortcuts.swift` (English phrases that keep `\(.applicationName)`)
- [ ] T073 ~~SKIPPED (user, 2026-12-16)~~ [US6] Localise the notification texts in `apps/svotao-ios/Svotao/Features/Reminders/ReminderScheduler.swift` and the App Intent titles and dialogs in `apps/svotao-ios/Svotao/Intents/`, then run `npx nx run svotao-ios:check-l10n` until it passes

**Checkpoint**: Q2 `check-l10n` passes; the English launch test passes.

---

## Phase 8: User Story 5 - Every audit finding fixed and checked again (Priority: P2)

**Goal**: a re-audit on the simulator with the same method; every finding has a status; 0 open Critical or High.

**Independent Test**: quickstart Q10; read the re-audit section of `audit.md`.

**Depends on**: US1–US4 and US6.

- [X] T074 [US5] Capture screenshots of every screen in the FR-031 inventory on the iPhone Air simulator in light and dark mode, at default and `accessibility-extra-extra-extra-large` text, in Italian and English (quickstart Q7 commands). Save them under `specs/002-ui-simplify-food-search/reaudit/`
- [X] T075 _(marked complete by the user on 2026-12-17; not run by the agent)_ [US5] Run the Accessibility Inspector audit on each inventory screen and the VoiceOver pass over the 6 tasks of SC-009. Record the warnings and the results in `specs/002-ui-simplify-food-search/audit.md` under "Re-audit"
- [X] T076 [US5] Run the `apple-design` skill in Review and Code audit mode on the T074 screenshots and the changed sources. Append to `specs/002-ui-simplify-food-search/audit.md` a status table for A-01 … A-24 (fixed / deferred with reason) and any new findings with severity (FR-019, FR-020)
- [X] T077 [US5] Fix every open Critical or High finding from T076 in the files it cites, and re-check them; update the status table until there are 0 open Critical or High (SC-008)

**Checkpoint**: SC-008 is met.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T078 [P] Measure library search with 3,000 foods and 20,000 entries (debug seed) in Instruments, and record the time per query in `specs/002-ui-simplify-food-search/quickstart.md` Q4. If it is over 50 ms, move the query to a `@ModelActor` (research R4)
- [X] T079 _(marked complete by the user on 2026-12-17; not run by the agent)_ [P] Store migration check (quickstart Q8): install the current `main` build, add data, install this build over it, and confirm every record and the `lastUsedAt` backfill. Record the result in quickstart.md
- [X] T080 _(marked complete by the user on 2026-12-17; not run by the agent)_ [P] Network check (quickstart Q9) with a proxy: only OFF and `yzapi.yazio.com` hosts appear; YAZIO requests carry only `query`, `sex=male`, `countries` and `locales`; there is no YAZIO traffic with the toggle off (SC-010)
- [X] T081 _(marked complete by the user on 2026-12-17; not run by the agent)_ Timing and tap counts: run the 20 test searches of User Story 1 and the tap counts for SC-001 … SC-003, SC-005 and SC-009, and write the results in `specs/002-ui-simplify-food-search/quickstart.md`
- [X] T082 Update the "Svotao iOS" section of `CLAUDE.md` (YAZIO search source, `check-l10n` target, `DesignSystem/` folder) and the `docs/` notes if any refer to "Cerca online"
- [X] T083 _(marked complete by the user on 2026-12-17; not run by the agent)_ Run every quickstart scenario Q1–Q10 on the iPhone Air simulator and record pass or fail in `specs/002-ui-simplify-food-search/quickstart.md`

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)**: none.
- **Foundational (Phase 2)**: after Setup. It blocks every story.
- **US1 (Phase 3)**: after Foundational.
- **US2 (Phase 4)**: after US1 (it replaces US1's temporary routing in T030; T038 edits `SearchResultsList`).
- **US3 (Phase 5)**: after Foundational. It is independent of US1/US2 except T031 (toolbar "+", from US1), which T052 keeps.
- **US4 (Phase 6)**: after Foundational. It touches screens that US1–US3 don't rebuild, so it can run alongside US3. T067 (sweep) runs after US1–US3.
- **US6 (Phase 7)**: T068–T070 can start any time after Foundational; T071–T073 run after US1–US4, so the strings are final.
- **US5 (Phase 8)**: last; it needs US1–US4 and US6.
- **Polish (Phase 9)**: T078–T080 after Phase 2 and US1; T081–T083 at the end.

### Within each phase

- Tests (T004–T007, T026, T034–T035, T042–T043, T068) come first and must fail before their implementation.
- Order: T008 → T009/T010; T011 → T012 → T013; T016 → T017 → T018 → T019/T020.
- Design-system components (T021–T025) are independent of each other.

## Parallel Opportunities

- **Phase 2**: T004, T005, T006, T007 together; then T009, T011, T014, T015 together; T021–T025 together with the SvotaoKit work.
- **US1**: T026 alongside T027; T032 and T033 alongside T028–T030.
- **US2**: T034, T035 and T041 together.
- **US3**: T042 and T043 together; T046 and T047 (same file, so sequential) alongside T044–T045.
- **US4**: T055–T066 are all different files, so all [P].
- **US6**: T068 and T069 together.

### Example: Phase 2 kick-off

```text
Task: "T004 YazioClientTests in apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/YazioClientTests.swift"
Task: "T005 MergedSearchTests in apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/MergedSearchTests.swift"
Task: "T006 BarcodeLookupTests in apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/BarcodeLookupTests.swift"
Task: "T021 SvotaoAction in apps/svotao-ios/Svotao/DesignSystem/SvotaoAction.swift"
Task: "T025 DayRings in apps/svotao-ios/Svotao/DesignSystem/DayRings.swift"
```

### Example: US4 sweep in parallel

```text
Task: "T056 Progress charts in apps/svotao-ios/Svotao/Features/Progress/ProgressScreen.swift"
Task: "T058 Onboarding in apps/svotao-ios/Svotao/Features/Onboarding/OnboardingFlow.swift"
Task: "T061 Label scan in apps/svotao-ios/Svotao/Features/LabelScan/LabelScanView.swift"
Task: "T064 Recipes in apps/svotao-ios/Svotao/Features/Recipes/RecipeEditorView.swift"
```

## Implementation Strategy

### MVP first (US1, then US2)

1. Phase 1 and Phase 2 (engine, model, design system); Q1 passes.
2. US1: three tabs plus the merged search; validate Q3 steps 1–5, 7 and 8.
3. US2: one logging screen plus barcode; validate Q3 step 6 and Q5. **Stop and use the app**: this is the change the user asked for first.

### Incremental delivery

4. US3 (diary): validate Q6.
5. US4 (whole-app pass) and US6 (English), in parallel where the files differ: validate Q7 and Q2.
6. US5 (re-audit): validate Q10.
7. Polish: Q4, Q8, Q9 and Q1–Q10.

Deploy note: none. The app is installed only on the user's device and is not part of `bun run release`.
