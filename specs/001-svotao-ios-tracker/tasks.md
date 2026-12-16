---
description: "Task list for Svotao, a local-first calorie tracker for iPhone"
---

# Tasks: Svotao, a local-first calorie tracker for iPhone

**Input**: Design documents from `specs/001-svotao-ios-tracker/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: The spec defines measurable success criteria that need automated checks: SC-001 (label corpus), SC-006 (round trip), US4-1 (seeded suggestions) and SC-005 (network privacy). Test tasks are therefore included for the pure logic in `SvotaoKit` and for these criteria. UI flows are checked with the scenarios in quickstart.md.

**Organization**: Tasks are grouped by user story (US1–US6 in spec.md). The Health integration (FR-032–035) is not a user story, so it has its own cross-cutting phase.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: the user story it serves (US1–US6)
- Paths are relative to the repo root. `KIT` = `apps/svotao-ios/SvotaoKit`, and `APP` = `apps/svotao-ios/Svotao`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Remove the old client and create the iOS project skeleton (plan.md "Project Structure", research R11).

- [X] T001 Commit the already-staged deletion of `apps/svotao-client/`. Then check that `npx nx show projects` no longer lists it, and that `NX_DAEMON=false NX_ISOLATE_PLUGINS=false NX_NO_CLOUD=true npx nx run-many -t build -p svotao-p2p-share-client svotao-share-api` still passes.
- [X] T002 Install XcodeGen (`brew install xcodegen`) and create the folder layout in plan.md under `apps/svotao-ios/`. Add `apps/svotao-ios/.gitignore` that ignores `Svotao.xcodeproj/`, `.build/`, `DerivedData/` and `*.xcuserstate`.
- [X] T003 Create the Swift package `apps/svotao-ios/SvotaoKit/Package.swift`:
  - swift-tools 6.x, platforms iOS 27 and macOS (current);
  - library targets `NutritionCore`, `LabelParser`, `FoodLookup`, `Habits`, `Portability`, with dependencies LabelParser→NutritionCore, FoodLookup→NutritionCore, Habits→NutritionCore, Portability→NutritionCore;
  - matching Swift Testing test targets, with test resources in `Tests/Fixtures`.
- [X] T004 Create `apps/svotao-ios/project.yml` (XcodeGen):
  - targets: `Svotao` app (iOS 27, iPhone only, bundle id from the `BUNDLE_PREFIX` setting), `SvotaoWidgets` extension, `SvotaoTests`, `SvotaoUITests`;
  - the local package `SvotaoKit`;
  - development language `it`, with `en` as a second localisation;
  - build settings `OFF_CONTACT` and `OFF_ENV` (`staging` in Debug, `production` in Release). `OFF_CONTACT` starts with a provisional, non-personal value (the repo or project URL); T089 confirms the final value.
- [X] T005 [P] Add entitlements for the App Group `group.$(BUNDLE_PREFIX).svotao` and for HealthKit in `apps/svotao-ios/Svotao/Svotao.entitlements` and `apps/svotao-ios/SvotaoWidgets/SvotaoWidgets.entitlements`. Add the Info.plist usage strings (camera, photo library, Health share and update, notifications), in it and en, to `apps/svotao-ios/Svotao/Info.plist`.
- [X] T006 [P] Create the Nx project `apps/svotao-ios/project.json` with `nx:run-commands` targets:
  - `generate`: `xcodegen generate`;
  - `test-kit`: `swift test --package-path SvotaoKit`;
  - `build`: `xcodebuild build`, iPhone Air simulator;
  - `test`: `xcodebuild test`, iPhone Air simulator.
  The project is not included in `bun run release`.
- [X] T007 [P] Create the app entry point `apps/svotao-ios/Svotao/App/SvotaoApp.swift` and the widget bundle stub `apps/svotao-ios/SvotaoWidgets/SvotaoWidgetsBundle.swift`. Then run `npx nx run svotao-ios:generate` and `npx nx run svotao-ios:build` until the empty app builds.
- [X] T008 [P] Add the String Catalog `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`, with `it` (source) and `en` (research R12).
- [X] T009 [P] Update only `CLAUDE.md` (Overview, Projects and Commands) to describe `apps/svotao-ios` and its Nx targets. Leave `docs/` unchanged: it is history.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Value types, persistence and the diary shell that every story needs.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T010 [P] Implement the `Nutrients` value type and units in `KIT/Sources/NutritionCore/Nutrients.swift`:
  - all fields of data-model.md `Food.nutrients` (Nutrients);
  - kJ→kcal (÷ 4.184);
  - scaling a per-100 basis to a quantity (data-model.md `Food.basis`, `DiaryEntry.quantity`, `DiaryEntry.unit`);
  - addition for daily totals.
- [X] T011 [P] Implement food validation in `KIT/Sources/NutritionCore/NutrientValidation.swift`, following data-model.md `Food.nutrients` validation: per-100 ceilings, saturatedFat ≤ fat, sugars ≤ carbs, and the 15% energy-consistency check that produces a `consistencyWarning`.
- [X] T012 [P] Implement the target computation in `KIT/Sources/NutritionCore/Targets.swift` (research R9):
  - Mifflin-St Jeor from data-model.md `Profile.sex`, `Profile.birthDate`, `Profile.heightCm`, plus the current weight, which is the latest data-model.md `WeightLog.kg` (see the Profile note). Protein in g/kg uses the same weight;
  - the activity factor from `Profile.activityLevel`;
  - the goal delta from `Profile.goal` and `Profile.weeklyRateKg`;
  - output that respects `TargetSet.kcal` (floor unless `TargetSet.belowFloorConfirmed`) and `TargetSet.proteinG`/`carbsG`/`fatG` (macro kcal within ±5%).
- [X] T013 [P] Write unit tests for T010–T012 in `KIT/Tests/NutritionCoreTests/`: scaling, kJ derivation, validation, and BMR/TDEE against published reference values.
- [X] T014 Create the SwiftData models in `APP/Persistence/Models/`. Each field must follow its definition in data-model.md:
  - **Profile**: data-model.md `Profile.sex`, `Profile.birthDate`, `Profile.heightCm`, `Profile.activityLevel`, `Profile.goal`, `Profile.weeklyRateKg`, `Profile.useActiveEnergy`, `Profile.healthKitEnabled`.
  - **TargetSet**: data-model.md `TargetSet.effectiveFrom` (unique), `TargetSet.kcal`, `TargetSet.proteinG`, `TargetSet.carbsG`, `TargetSet.fatG`, `TargetSet.waterMl`, `TargetSet.source`, `TargetSet.belowFloorConfirmed`.
  - **Food**: data-model.md `Food.name` (non-empty), `Food.brand`, `Food.barcode` (unique, 8–14 digits), `Food.basis`, `Food.nutrients`, `Food.servings`, `Food.source`, `Food.offLastFetched`, `Food.isFavorite`, `Food.isArchived`.
  - **Recipe**: data-model.md `Recipe.name`, `Recipe.ingredients` (≥ 1), `Recipe.servings` (≥ 1), `Recipe.cookedWeightG`.
  - **DiaryEntry**: data-model.md `DiaryEntry.day` (local calendar day), `DiaryEntry.loggedAt`, `DiaryEntry.mealSlot`, `DiaryEntry.food` / `DiaryEntry.recipe` (exactly one of the two), `DiaryEntry.quantity` (> 0), `DiaryEntry.unit` (with `servingLabel`), `DiaryEntry.nutrientsSnapshot`, `DiaryEntry.origin`, `DiaryEntry.isEstimate`, `DiaryEntry.healthKitSyncVersion`.
  - **WaterLog**: data-model.md `WaterLog.ml` (> 0), `WaterLog.origin`.
  - **WeightLog**: data-model.md `WeightLog.kg` (25–350), `WeightLog.source`, `WeightLog.healthKitUUID` (unique per day for source svotao).
  - **RecurringMeal**: data-model.md `RecurringMeal.weekdays`, `RecurringMeal.items`, `RecurringMeal.isActive`, `RecurringMeal.lastConfirmedDay`.
  - **HabitPattern**: data-model.md `HabitPattern.key`, `HabitPattern.mealSlot`, `HabitPattern.weekdayType`, `HabitPattern.medianMinuteOfDay`, `HabitPattern.score`, `HabitPattern.lastSeen`.
  - **ReminderSettings**: `ReminderSettings.*`.
  - **AssistantSettings**: `AssistantSettings.*`.
  - **ImportRecord**: data-model.md `ImportRecord.kind`, `ImportRecord.counts`, `ImportRecord.skipped`.
  - Every model also has `id`/`createdAt`/`updatedAt`.
- [X] T015 Create the shared `ModelContainer` in the App Group container in `APP/App/PersistenceController.swift` (research R2):
  - do not set `isExcludedFromBackup`;
  - provide an in-memory variant for tests and previews.
- [X] T016 Implement the repositories in `APP/Persistence/Repositories/`:
  - `DiaryRepository` (entries by day, totals, which recompute `DiaryEntry.nutrientsSnapshot` on edit per data-model.md);
  - `FoodRepository` (lookup by `Food.barcode`; archive instead of delete when referenced, per data-model.md Relationships);
  - `TargetRepository` (current `TargetSet` by `TargetSet.effectiveFrom`). When a new weight is logged and the current TargetSet has data-model.md `TargetSet.source` = `computed`, it recomputes the targets with T012.
- [X] T017 Build the root navigation and the diary shell in `APP/Features/Diary/`:
  - `RootView.swift` with tabs Diario, Progressi, Aggiungi and Impostazioni;
  - `DiaryDayView.swift`, which groups entries by `DiaryEntry.mealSlot` and shows the totals against the current TargetSet, or placeholders when no profile exists;
  - an "add" entry point that offers manual entry.
- [X] T018 Implement manual food entry and the food form in `APP/Features/FoodSearch/FoodFormView.swift`:
  - create or edit a Food with the validation from T011, and data-model.md `Food.name` must not be empty;
  - the warning is shown, and saving is still allowed (FR-008);
  - log it as a DiaryEntry with quantity, unit and meal slot (`DiaryEntry.origin` = `manual`).
- [X] T019 [P] Add a debug menu in `APP/Features/Settings/DebugMenuView.swift` (DEBUG builds only), with "Seed demo history (N days)" and "Erase store". Quickstart Q9 and Q10 use it.
- [ ] T020 [P] Write app-level persistence tests in `apps/svotao-ios/SvotaoTests/PersistenceTests.swift`: barcode uniqueness, the "food or recipe" exclusivity, archiving a referenced food, totals, and the time zone: an entry logged in Rome keeps its data-model.md `DiaryEntry.day` after the device changes time zone.

**Checkpoint**: The app runs, a food can be created by hand and logged, and the day's totals are shown.

---

## Phase 3: User Story 1 - Log a packaged food by scanning its nutrition label (Priority: P1) 🎯 MVP

**Goal**: Read an EU nutrition table from the camera or the photo library, offline and without AI, and pre-fill an editable food (FR-006–FR-009).

**Independent Test**: In airplane mode, scan 10 real labels. Each one produces an editable entry with the correct values, and the day's totals update (quickstart Q1, Q2).

### Tests for User Story 1

- [ ] T021 [P] [US1] (PARTIAL: 10 synthetic fixtures in place; the ≥ 50 real labels need photos from the device via the T026 DEBUG export) Build the label corpus in `KIT/Tests/Fixtures/labels/`:
  - at least 50 entries, each with `<id>.ocr.json` (OCR lines and boxes, dumped by T026's debug export) and `<id>.expected.json` (expected nutrients per column);
  - photos stay outside git if they are large, with a README explaining how to add more.
- [X] T022 [P] [US1] Write the corpus test `KIT/Tests/LabelParserTests/LabelParserCorpusTests.swift`. It computes the percentage of correct values, asserts ≥ 90% (SC-001), and prints the misses.
- [X] T023 [P] [US1] Write targeted parser unit tests in `KIT/Tests/LabelParserTests/LabelParserUnitTests.swift`:
  - decimal comma; "<0,5 g"; "tracce";
  - kJ only; per-100 g plus per-serving columns; per 100 ml;
  - the English-only label;
  - the energy inconsistency flag beyond 15% (US1-3).

### Implementation for User Story 1

- [X] T024 [P] [US1] Write the nutrient synonym table, IT and EN (energia/energy, grassi/fat, di cui acidi grassi saturi/saturates, carboidrati/carbohydrate, di cui zuccheri/sugars, fibre/fibre, proteine/protein, sale/salt), in `KIT/Sources/LabelParser/NutrientSynonyms.swift`.
- [X] T025 [US1] Implement `LabelParser.parse(_ lines: [OCRLine]) -> ParsedLabel` in `KIT/Sources/LabelParser/LabelParser.swift` (research R3):
  - row matching;
  - column detection (per 100 g/ml, per serving, serving weight);
  - number normalisation;
  - kJ→kcal;
  - a per-field confidence and the set of missing fields;
  - the consistency flag, using NutrientValidation from T011.
- [ ] T026 [US1] Implement the OCR adapter in `APP/Features/LabelScan/LabelOCR.swift`:
  - Vision document recognition, with fallback to text recognition; `it-IT` and `en-US`; output `[OCRLine]`;
  - in DEBUG, an action that exports the OCR JSON for the corpus (T021);
  - check the iOS 27 API names (research R3 "verify").
- [ ] T027 [US1] Build the capture UI in `APP/Features/LabelScan/LabelScanView.swift`: the VisionKit live scanner (text mode), a still-capture button, a photo-library import, a "riprova" flow for blurry results, and an `ImageSource` abstraction that UI tests replace with an image bundled in the test target (used by T030).
- [ ] T028 [US1] Build the review form in `APP/Features/LabelScan/LabelReviewView.swift`:
  - the parsed values, with unread or inconsistent fields highlighted, all editable (FR-008);
  - product name and optional barcode (data-model.md `Food.barcode`);
  - the basis (`Food.basis`) and the servings (`Food.servings`).
- [ ] T029 [US1] Save and log in `APP/Features/LabelScan/LabelScanFlow.swift`:
  - create a Food (data-model.md `Food.source` = `labelScan`) in the personal library (FR-009);
  - choose quantity, unit and meal;
  - create a DiaryEntry with `DiaryEntry.origin` = `labelScan`, scaled correctly (US1-2).
- [ ] T030 [US1] Add a UI test `apps/svotao-ios/SvotaoUITests/LabelScanFlowTests.swift`. It goes through the flow using a bundled test image instead of the camera.

**Checkpoint**: US1 works offline. This is the MVP together with the Phase 2 diary shell.

---

## Phase 4: User Story 2 - Daily diary, goals and progress (Priority: P1)

**Goal**: A profile with computed targets, the full diary (edit, move, copy, delete, past days), water and weight logging, and trends (FR-001–FR-005).

**Independent Test**: Create a profile, log by hand for 7 days, add 3 weights, and check the totals, the remaining values and the trend charts (US2 scenarios).

- [ ] T031 [P] [US2] Build onboarding in `APP/Features/Onboarding/OnboardingFlow.swift`:
  - steps for data-model.md `Profile.sex`, `Profile.birthDate`, `Profile.heightCm`, `Profile.activityLevel`, `Profile.goal`, `Profile.weeklyRateKg`, with their validated ranges;
  - a current-weight step that creates the first WeightLog, following data-model.md `WeightLog.kg` (with `WeightLog.source` = `svotao`);
  - a final screen that shows the TargetSet computed with T012 and a short explanation (US2-1).
- [ ] T032 [P] [US2] Build the target editor in `APP/Features/Settings/TargetsView.swift`:
  - override kcal and macros, creating a TargetSet with `TargetSet.source` = `manual`;
  - going below 1200 kcal needs an explicit confirmation that sets `TargetSet.belowFloorConfirmed`.
- [ ] T033 [US2] Add entry operations in `APP/Features/Diary/EntryActions.swift`:
  - edit quantity and slot;
  - move to another day or slot;
  - copy to another day;
  - delete with immediate totals (US2-2);
  - a day picker for past days in `DiaryDayView.swift`;
  - every entry belongs to the chosen data-model.md `DiaryEntry.day` (default: the local day at the moment of logging); a time zone change does not move entries already saved.
- [ ] T034 [P] [US2] Add water logging in `APP/Features/Diary/WaterCard.swift`: quick +250 ml, a custom amount (data-model.md `WaterLog.ml`), and progress against `TargetSet.waterMl`.
- [ ] T035 [P] [US2] Add weight logging in `APP/Features/Progress/WeightEntryView.swift`, following data-model.md `WeightLog.kg` (range) and one Svotao weight per day.
- [ ] T036 [US2] Build the progress screen in `APP/Features/Progress/ProgressView.swift`:
  - Swift Charts for the weight trend and the daily kcal over 7, 30 and 90 days;
  - average daily intake for the period (US2-3).
- [ ] T037 [P] [US2] Add the macro rings and the "remaining" header in `APP/Features/Diary/DayHeaderView.swift` (FR-004).

**Checkpoint**: US1 and US2 together are a usable tracker.

---

## Phase 5: User Story 3 - Find foods by barcode or search (Priority: P2)

**Goal**: Barcode and text lookup on Open Food Facts. Products that are logged are kept in the personal library and work offline (FR-010–FR-013, contracts/off-client.md).

**Independent Test**: Online, 20 barcodes and 20 searches → hit rate. Offline, the same barcodes are found in the library, and a new barcode offers the label scan (quickstart Q4).

### Tests for User Story 3

- [X] T038 [P] [US3] Record the OFF fixtures in `KIT/Tests/Fixtures/off/`: found, not found, missing nutrients, kJ only, and a search page. Take them from **staging** `world.openfoodfacts.net` (basic auth off/off) and check the field names (research R5 "verify", quickstart Q3). Update `contracts/off-client.md` if the keys differ.
- [X] T039 [P] [US3] Write the decoding and mapping tests in `KIT/Tests/FoodLookupTests/OFFDecodingTests.swift`:
  - the nutrient mapping table;
  - `product_name_it` preferred over `product_name`;
  - `missingFields`;
  - a missing `product` object → nil.
- [X] T040 [P] [US3] Write the tests for the token bucket and the barcode check digit in `KIT/Tests/FoodLookupTests/RateLimiterTests.swift`: 15/min for products, 10/min for searches, `rateLimited(retryAfter:)` without a request.
- [X] T041 [P] [US3] Write an opt-in live test in `KIT/Tests/FoodLookupTests/OFFLiveTests.swift` (runs only when `OFF_LIVE_TESTS=1`): 3 known barcodes and 1 unknown against staging.

### Implementation for User Story 3

- [X] T042 [P] [US3] Write the DTOs and the mapping to `RemoteProduct`/`RemoteSearchPage` in `KIT/Sources/FoodLookup/OFFModels.swift` (contracts/off-client.md, with nutrient values per data-model.md `Food.nutrients`).
- [X] T043 [P] [US3] Implement `TokenBucket` and `BarcodeValidator` (EAN/UPC check digit; data-model.md `Food.barcode`) in `KIT/Sources/FoodLookup/RateLimiting.swift`.
- [X] T044 [US3] Implement `OFFClient: FoodLookupClient` in `KIT/Sources/FoodLookup/OFFClient.swift`:
  - v3 product endpoint and search-a-licious search, using the `fields` lists in the contract;
  - `User-Agent: Svotao/<version> (<OFF_CONTACT>)`;
  - the environment switch with basic auth for staging;
  - a 5 s timeout; 429/503 mapping; the `cgi/search.pl` fallback.
  - No cookies and no identifiers (FR-027).
- [ ] T045 [US3] Add the connectivity check and the dependency injection in `APP/App/Dependencies.swift`: `NWPathMonitor` → `offline` before a request; OFFClient configured from the `OFF_ENV` and `OFF_CONTACT` Info.plist values.
- [ ] T046 [US3] Build the barcode scanner in `APP/Features/BarcodeScan/BarcodeScanView.swift`, using the VisionKit scanner with EAN-13/8, UPC-A/E and ITF-14:
  - look up in FoodRepository first (personal version wins);
  - then OFF;
  - not found or offline → offer the label scan with the barcode prefilled (FR-012, US3-2, US3-4).
- [ ] T047 [US3] Build the product detail and logging in `APP/Features/FoodSearch/RemoteProductView.swift`:
  - prompts to complete the missing fields;
  - on log or save, create a Food with data-model.md `Food.source` = `openFoodFacts` and `Food.offLastFetched` (FR-010a);
  - if the personal version differs, show a comparison view (spec edge case);
  - show the attribution "Dati prodotto: Open Food Facts, ODbL".
- [ ] T048 [US3] Build the search screen in `APP/Features/FoodSearch/FoodSearchView.swift`:
  - live local results as the user types (favourites, recents, own foods; FR-013);
  - an explicit "Cerca online" submit;
  - paging of the online results, with duplicates of library barcodes removed;
  - a rate-limit message "riprova tra N secondi" (quickstart Q5).
- [ ] T049 [P] [US3] Add the About and attribution screen in `APP/Features/Settings/AboutView.swift` (ODbL notice, research R5).

**Checkpoint**: Barcode and search work, and logged products stay available offline.

---

## Phase 6: User Story 4 - Automations that reduce manual logging (Priority: P2)

**Goal**: Suggestions, copies, recurring meals, recipes, adaptive reminders, target adjustment, and logging from outside the app (FR-014–FR-019, contracts/app-intents.md).

**Independent Test**: With 14 seeded days of repeated breakfasts, the usual breakfast is the first suggestion on day 15 and is logged with one tap (quickstart Q9, Q10, Q15).

### Tests for User Story 4

- [X] T050 [P] [US4] Write the HabitEngine tests in `KIT/Tests/HabitsTests/HabitEngineTests.swift`: the seeded scenario of US4-1 (5 of 7 weekdays → top suggestion), the recency decay, and the weekday/weekend split.
- [X] T051 [P] [US4] Write the reminder-time and adaptive-target tests in `KIT/Tests/HabitsTests/ReminderAndTargetTests.swift`:
  - median + 30 min;
  - one reminder per slot per day (US4-2);
  - the 21-day regression proposal, clamped to ±300 kcal and to the 1200 floor (US4-4).
- [X] T052 [P] [US4] Write the recipe-serving tests in `KIT/Tests/NutritionCoreTests/RecipeTests.swift` (4 ingredients, 3 servings, logging 1 → one third; US4-3).

### Implementation for User Story 4

- [X] T053 [P] [US4] Implement `HabitEngine` in `KIT/Sources/Habits/HabitEngine.swift` (research R8). Its output follows data-model.md `HabitPattern.key`, `HabitPattern.mealSlot`, `HabitPattern.weekdayType`, `HabitPattern.medianMinuteOfDay`, `HabitPattern.score`, `HabitPattern.lastSeen`, with a 28-day window and a 7-day half-life.
- [X] T054 [P] [US4] Implement the reminder-time model and `AdaptiveTargetAdvisor` in `KIT/Sources/Habits/ReminderModel.swift` and `KIT/Sources/Habits/AdaptiveTargetAdvisor.swift`. The proposal respects data-model.md `TargetSet.kcal`, and `TargetSet.source` = `adaptiveProposal`.
- [X] T055 [P] [US4] Implement recipe nutrition per serving in `KIT/Sources/NutritionCore/RecipeMath.swift`, following data-model.md `Recipe.ingredients`, `Recipe.servings`, `Recipe.cookedWeightG`.
- [ ] T056 [US4] Build the suggestions UI in `APP/Features/Suggestions/SuggestionsSection.swift`:
  - the top 5 for the current slot, at the top of the diary;
  - one tap logs with `DiaryEntry.origin` = `suggestion` (data-model.md);
  - HabitPattern is rebuilt when the app opens and after each entry.
- [ ] T057 [US4] Add copy of a meal or a day in `APP/Features/Diary/CopyMealView.swift`: copy from yesterday or any day, to a slot and day (`DiaryEntry.origin` = `copy`; FR-016).
- [ ] T058 [US4] Build recurring meals in `APP/Features/Recurring/`:
  - an editor for data-model.md `RecurringMeal.weekdays`, `RecurringMeal.items`, `RecurringMeal.isActive`;
  - "da confermare" cards in the diary that use `RecurringMeal.lastConfirmedDay` so a card is never shown twice;
  - confirming logs with `DiaryEntry.origin` = `recurring`; nothing is logged automatically.
- [ ] T059 [US4] Build the recipes UI in `APP/Features/Recipes/`: create and edit (data-model.md `Recipe.name` required, ingredients from the library, servings, optional cooked weight), and log by serving or grams (FR-014).
- [X] T060 [US4] Build the reminders in `APP/Features/Reminders/ReminderScheduler.swift`:
  - local notifications for the next 7 days using data-model.md `ReminderSettings.*`;
  - a `BGAppRefreshTask` that reschedules them;
  - cancel the reminder of a slot when that meal is logged;
  - water and weigh-in reminders;
  - the settings UI in `APP/Features/Settings/RemindersSettingsView.swift`.
- [X] T061 [US4] Add the adaptive target card in `APP/Features/Progress/TargetProposalCard.swift`. It shows the proposal from T054 and creates a new TargetSet only after the user accepts (FR-018).
- [X] T062 [P] [US4] Implement the App Intents in `APP/Intents/`:
  - `LogWaterIntent`, `LogFoodIntent`, `RepeatMealIntent`, `TodaySummaryIntent`, `OpenScannerIntent`;
  - `FoodEntity` with a library-only query;
  - the `MealSlot` AppEnum;
  - entries get `DiaryEntry.origin` = `intent`;
  - follow contracts/app-intents.md.
- [X] T063 [US4] Add the `AppShortcutsProvider` with the it and en phrases in `APP/Intents/SvotaoShortcuts.swift` (contracts/app-intents.md).
- [X] T064 [US4] Build the widgets in `apps/svotao-ios/SvotaoWidgets/`:
  - Today (small, medium, lock-screen);
  - Quick log (water +250 ml, the top 2 suggestions), using the intents from T062;
  - both read the App Group store;
  - timelines reload after diary writes.

**Checkpoint**: Repeated meals take one tap. Logging works from Siri, Shortcuts and widgets.

---

## Phase 7: User Story 5 - AI assistant on the device (Priority: P2)

**Goal**: Free-text meal logging and questions about the diary, with the on-device system model. The model never produces nutrition values, and everything stays offline (FR-020–FR-022, research R6).

**Independent Test**: In airplane mode, 10 free-text meals produce editable proposals. With Apple Intelligence off, the AI options are disabled and every other way to log works (quickstart Q11, Q12).

- [ ] T065 [P] [US5] Add the availability gate in `APP/Features/Assistant/AssistantAvailability.swift`: `SystemLanguageModel.default.availability` mapped to UI states, with an explanation for each "unavailable" reason (FR-022). Check the iOS 27 API (research R6 "verify").
- [ ] T066 [P] [US5] Write the `@Generable MealDraft` and the free-text parser session in `APP/Features/Assistant/MealDraftParser.swift`. The model returns only name, quantity, unit and slot; there is no nutrient field in the schema. Write the instructions in Italian.
- [ ] T067 [US5] Build the matching and proposals in `APP/Features/Assistant/MealDraftResolver.swift`:
  - match each item against FoodRepository;
  - unmatched items offer an explicit "Cerca su Open Food Facts" (it uses the OFF client, so it depends on US3 when available, and otherwise falls back to manual entry);
  - vague quantities use the matched food's first serving, with data-model.md `DiaryEntry.isEstimate` = true.
- [ ] T068 [US5] Build the assistant UI in `APP/Features/Assistant/AssistantView.swift`:
  - text input;
  - an editable list of proposals;
  - nothing is saved until the user confirms (FR-021);
  - confirmed entries get `DiaryEntry.origin` = `freeText`.
- [ ] T069 [US5] Add the diary question tools in `APP/Features/Assistant/DiaryTools.swift` (`DiaryTotalsTool`, `WeightTrendTool`, `TopFoodsTool`, which run local queries) and a Q&A mode in `AssistantView.swift`. All numbers in the answers come from the tools.
- [ ] T070 [P] [US5] Add an evaluation set in `apps/svotao-ios/SvotaoTests/AssistantEvalTests.swift` (device only, skipped in the simulator when the model is unavailable): 20 Italian meal sentences, with the expected item names and quantities, and a tolerance-based pass rate.

**Checkpoint**: Free-text logging works offline on the iPhone Air. Without the model, the app works without it.

---

## Phase 8: User Story 6 - Own and move your data (Priority: P3)

**Goal**: Export and import of a `.svotao` file, erase all, device backup, and the YAZIO GDPR import when the file is available (FR-028, FR-029, FR-029a, FR-031; contracts/export-format.md, contracts/yazio-import.md).

**Independent Test**: Export → erase → import restores everything. A device backup and restore keeps all records (quickstart Q7, Q8).

### Tests for User Story 6

- [X] T071 [P] [US6] Write the round-trip test in `KIT/Tests/PortabilityTests/ExportRoundTripTests.swift`:
  - 90 seeded days → export → import into an empty store → deep equality;
  - a second import skips everything as `alreadyPresent`;
  - a truncated file changes nothing (contracts/export-format.md).

### Implementation for User Story 6

- [X] T072 [P] [US6] Write the backup document codec in `KIT/Sources/Portability/SvotaoBackup.swift`:
  - the schema from contracts/export-format.md;
  - field names follow data-model.md;
  - `schemaVersion` with migration hooks;
  - excluded: HabitPattern, ImportRecord, and WeightLog with `WeightLog.source` = `healthKit`.
- [X] T073 [P] [US6] Write the `Importer` protocol and the merge engine in `KIT/Sources/Portability/Importer.swift` and `KIT/Sources/Portability/MergePlan.swift`:
  - validate everything before writing;
  - merge by id, with no overwrite;
  - the `barcodeConflict` re-link on data-model.md `Food.barcode`;
  - produce counts and skipped reasons following data-model.md `ImportRecord.counts` and `ImportRecord.skipped`.
- [ ] T074 [US6] Build the app-side export and import in `APP/Features/Settings/DataPortabilityView.swift`:
  - declare the `com.svotao.backup` UTType in `Info.plist`;
  - export with `fileExporter` or ShareLink;
  - import with `fileImporter`, open-in, then a preview, then a commit in one transaction;
  - show the ImportRecord summary;
  - rebuild HabitEngine after the import.
- [ ] T075 [US6] Add "Cancella tutti i dati" in `APP/Features/Settings/EraseAllView.swift`: a double confirmation; it deletes the store and pending notifications, and resets the settings (FR-029, US6-2). If Health is enabled, the confirmation also asks "Rimuovere anche i dati scritti in Salute?"; only if the user agrees, delete Svotao's meal correlations and weights by their sync identifiers (T081, T082). Data from other apps is never touched.
- [ ] T076 [US6] Validate the device backup (FR-029a, research R2 "verify"): run quickstart Q7 on the device, write down the result in `specs/001-svotao-ios-tracker/research.md` R2, and if the App Group store turns out not to be backed up, move the store and update T015.
- [ ] T077 [US6] **BLOCKED until the user's YAZIO GDPR export arrives.** Add an anonymised sample to `KIT/Tests/Fixtures/yazio/`, document the mapping in `specs/001-svotao-ios-tracker/contracts/yazio-import.md`, and implement `YazioGDPRImporter` in `KIT/Sources/Portability/YazioGDPRImporter.swift`. It creates Foods with data-model.md `Food.source` = `yazioImport` and entries with `DiaryEntry.origin` = `import`, and it never overwrites (FR-031, US6-3).

**Checkpoint**: The data is portable and protected against losing the device.

---

## Phase 9: Health app integration (FR-032–FR-035, cross-cutting)

**Purpose**: Exchange weight, active energy and meal nutrition with the Health app (research R7). It depends only on Phase 2 and can run in parallel with Phases 6–8.

- [ ] T078 [P] Implement the authorization and status in `APP/Features/Health/HealthAuthorization.swift`:
  - request read for bodyMass and activeEnergyBurned, and share for bodyMass and the dietary energy, protein, carbs and fat types;
  - store data-model.md `Profile.healthKitEnabled`;
  - when the user denies, everything else keeps working (FR-035).
- [ ] T079 Implement the weight import in `APP/Features/Health/HealthWeightSync.swift`:
  - read bodyMass, excluding Svotao's own samples;
  - map to data-model.md `WeightLog.source` = `healthKit` with `WeightLog.healthKitUUID`;
  - hide it on days that have a Svotao weight (FR-032);
  - use an observer query to refresh.
- [ ] T080 Implement active energy in `APP/Features/Health/ActiveEnergyProvider.swift`: day sums, added to the budget in `DayHeaderView.swift` only when data-model.md `Profile.useActiveEnergy` is true (FR-033, default off). Add a toggle in Settings.
- [ ] T081 Implement the meal export in `APP/Features/Health/HealthMealWriter.swift`:
  - one `.food` correlation per DiaryEntry;
  - `HKMetadataKeySyncIdentifier` = entry id and `HKMetadataKeySyncVersion` = data-model.md `DiaryEntry.healthKitSyncVersion`, incremented on each edit;
  - deleted when the entry is deleted;
  - hooks in DiaryRepository, the intents and the importers (FR-034).
- [ ] T082 [P] Write Svotao weights to Health in `APP/Features/Health/HealthWeightSync.swift`, with a sync identifier.
- [ ] T083 [P] Write the mapping tests in `apps/svotao-ios/SvotaoTests/HealthMappingTests.swift`: the correlation built from a DiaryEntry, the sync version increasing on edit, and the deduplication of weights.

**Checkpoint**: Quickstart Q13 and Q14 pass on the device.

---

## Phase 10: Polish & Cross-Cutting Concerns

- [ ] T084 [P] Complete the `en` translations and review the Italian copy in `APP/Resources/Localizable.xcstrings`. Numbers, units and dates use `FormatStyle` with the user's locale (FR-030).
- [ ] T085 [P] Do an accessibility pass: Dynamic Type, VoiceOver labels on rings, charts and scan results, and contrast, across `APP/Features/**`.
- [ ] T086 Run a network privacy audit (SC-005) for quickstart Q6: a day of use with the Network instrument. Write the result in `specs/001-svotao-ios-tracker/quickstart.md`, and fix any unexpected host or payload.
- [ ] T087 Check performance against the goals in plan.md (label to form < 2 s, library lookup < 1 s, cold start < 1.5 s, diary scrolling) with Instruments, and fix the regressions.
- [ ] T088 Measure SC-002, SC-003 (share of `DiaryEntry.origin` values from automations, after 2 weeks of real use), SC-008 and SC-009. Write the results in the quickstart.
- [ ] T089 Confirm the final value of `OFF_CONTACT` in `apps/svotao-ios/project.yml`, replacing the provisional one from T004: the developer chooses the contact, and it is never user data. Before switching Release to production, read the OFF terms of use and the ODbL wiki page.
- [ ] T090 Run every quickstart.md scenario (Q1–Q16) on the iPhone Air and record pass or fail.

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)**: none. T001 comes first and is on its own.
- **Foundational (Phase 2)**: depends on Setup and blocks every story.
- **US1 (Phase 3)** and **US2 (Phase 4)**: both depend only on Phase 2 and can run in parallel. Together they are the MVP.
- **US3 (Phase 5)**: Phase 2. It links to US1, because a barcode that is not found opens the label scan. Without US1 it falls back to manual entry.
- **US4 (Phase 6)**: Phase 2. Suggestions need diary history, which comes from Phase 2 and the seeding debug menu. The widgets need T062.
- **US5 (Phase 7)**: Phase 2. Searching OFF for unmatched items uses US3 when it is present.
- **US6 (Phase 8)**: Phase 2. T077 is blocked on an external input, the YAZIO file.
- **Health (Phase 9)**: Phase 2. T081 hooks into every place that writes entries, so do it after the phases that add writers, or add the hooks afterwards.
- **Polish (Phase 10)**: after the stories you want to ship.

### Story completion order (recommended)

```text
Setup → Foundational → US1 ∥ US2 (MVP) → US3 → US4 ∥ US5 ∥ Health → US6 → Polish
```

### Within each story

The tests for the pure `SvotaoKit` logic come first and must fail. Then the kit implementation, then the app glue, then the UI.

---

## Parallel Examples

```text
# Phase 2: these value types and tests can run together
T010 Nutrients.swift   T011 NutrientValidation.swift   T012 Targets.swift   T013 NutritionCoreTests

# US1: corpus, tests and synonyms together, then the parser
T021 label corpus   T022 corpus test   T023 parser unit tests   T024 NutrientSynonyms.swift

# US3: fixtures, tests and pure kit parts together
T038 OFF fixtures   T039 decoding tests   T040 rate limiter tests   T042 OFFModels.swift   T043 RateLimiting.swift

# US4: pure logic together
T050 / T051 / T052 tests   T053 HabitEngine   T054 Reminder/AdaptiveTarget   T055 RecipeMath   T062 App Intents

# Health in parallel with US4/US5
T078 HealthAuthorization   T082 weight writer   T083 mapping tests
```

---

## Implementation Strategy

### MVP first

1. Phase 1 Setup (starting with T001, the commit that removes the old client).
2. Phase 2 Foundational.
3. Phase 3 US1 (label scan) and Phase 4 US2 (diary, goals, progress).
4. **Stop and validate**: quickstart Q1, Q2 and Q16 on the iPhone Air. Svotao is now a usable offline tracker.

### Incremental delivery

1. Add US3 (barcode and search) → Q3, Q4, Q5.
2. Add US4 (automations) → Q9, Q10, Q15.
3. Add US5 (assistant) → Q11, Q12.
4. Add Health → Q13, Q14.
5. Add US6 (portability) → Q7, Q8, and later T077 when the YAZIO file arrives.
6. Polish → Q6 and the measurements.

---

## Notes

- `[P]` means different files and no dependency on an incomplete task.
- Each phase ends with a checkpoint that can be checked with the quickstart scenarios.
- Never invoke reverse-engineering tools on YAZIO. Its data comes only from the user's own GDPR export (spec scope note).
- Write commits in English, one per task or per logical group.
