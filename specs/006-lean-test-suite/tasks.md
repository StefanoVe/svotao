---
description: "Task list for feature 006: Lean Test Suite"
---

# Tasks: Lean Test Suite

**Input**: Design documents from `specs/006-lean-test-suite/`: plan.md, spec.md (5 user stories, FR-001 – FR-023), research.md (R0–R10), data-model.md, contracts/test-commands.md, contracts/testing-policy-outline.md, quickstart.md (Q0–Q11). `.specify/memory/constitution.md` is an unfilled template and is ignored.

**Tests**: this feature removes and merges tests; it adds no feature tests. The checks are scripts (inventory, coverage, fault check) and targeted runs. Targets agreed with the user: at most 270 tests (60% fewer, plan.md aims at 249), at most 10 app launches, fast tier under 60 s warm, Kit coverage drop at most 10 points, full tier only at the final gate.

**Organization**: Setup, Foundational, then user stories, then Polish. US2 (tiers, P1) comes before US1 (prune, P1) although both are P1: the fast tier and the targeted run commands are the check tool every pruning task uses, so they must exist first. Paths are relative to the repository root; `apps/svotao-ios/` is written in full.

**Execution**: implementation tasks, including the documentation edits T051 to T056, are delegated to a Haiku subagent (`model: "haiku"`) told the no-comments rule; the research tasks T012 to T014 (guard ledger from git history and test comments) are delegated to a Sonnet subagent, per CLAUDE.md; when a touched file has comments, delete them. The guard ledger (`specs/006-lean-test-suite/regression-guards.md`) must be filled for an area before any test file of that area is edited, because comments may be the only record of a regression guard.

## Format: `- [ ] T### [P?] [US#?] Description with file path`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[US#]**: user story from spec.md, used only in story phases
- `data-model.md` `Entity.field` points to a constrained field; the task implements the rule as written there and does not copy it.
- Commands, all from the repository root:
  - `swift test --package-path apps/svotao-ios/SvotaoKit --filter <Target>[.<Suite>]` (targeted Kit run, research R6)
  - `scripts/test-full.sh -only-testing:<Target>/<Class>[/<test>]` (targeted simulator run, after T018)
  - `bun run test:fast`, `bun run test:full` (after T019)
  - `scripts/fault-check.sh <NN...>` (after T010)

## Rules that apply to EVERY task

- **No code comments**: no `//`, `///`, `/* */`, `// MARK:`, `#` comments in scripts, HTML comment markers in docs, in any file type. Names and small functions explain the code. If you touch an existing comment, delete it. Only tool-required lines (shebang, `// swift-tools-version`) stay.
- **Zero production behavior change** (FR-021): never edit `apps/svotao-ios/SvotaoKit/Sources` or `apps/svotao-ios/Svotao`. The only allowed paths are `apps/svotao-ios/Svotao/Resources/UITestFixtures/` and `apps/svotao-ios/Svotao/App/AssistantUITestSupport.swift` (code active only with `-uiTesting`), plus the minimal change needed to move a check from a UI test to the shared-logic tests (state it in the task report). Fault patches are applied and reverted by `scripts/fault-check.sh` only, and the temporary edits of T007 and T008 are reverted before the task ends.
- **Never schedule the full tier or the whole Kit** between pruning tasks: run only the targeted command named in the task.
- **Live tests stay off**: never export `OFF_LIVE_TESTS`, `YAZIO_LIVE_TESTS`, `BRIDGE_LIVE_TESTS`; the bridge address and password never appear in any file or logged command. Use `https://bridge.example`.
- **Do not run** `git checkout`, `git stash` or `git reset` and do not commit unless a task says so. Never touch `apps/svotao-ios/build-ipa/`.
- **Counting**: a parameterized `@Test(arguments:)` is one test, with a row type that carries a readable label (FR-003). A guard is merged into a table row or a flow step, never dropped.

---

## Phase 1: Setup

**Purpose**: confirm the starting point and create the two records. The user must commit spec 005 before `/speckit-implement` is run; this feature never commits it.

- [X] T001 Prerequisite (research R0, blocking): run `git status --short apps/svotao-ios` and `git log -1 --format=%h`. Spec 005 must already be committed by the user and the output of `git status` empty. If not, STOP the whole feature, tell the user plainly that they must commit spec 005 first and ask them to do it; do not commit it yourself and change nothing.
- [X] T002 Create `specs/006-lean-test-suite/baseline.md` with skeleton headings "before" and "after", each with the Coverage baseline fields of data-model.md (commit, inventory, kitLinePct, kitRegionPct, kitBranchPct, fastSeconds, fullSeconds, launches) left empty.
- [X] T003 Create `specs/006-lean-test-suite/regression-guards.md` with a table whose columns are the Regression guard fields of data-model.md (testId, protects, evidence, after) plus a state column (`listed`, `moved`, `verified`).

**Checkpoint**: clean tree confirmed, both records exist.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: counting, coverage, fault check and the guard ledger. No tier work and no pruning starts before this phase is done.

**⚠️ CRITICAL**: complete all of Phase 2 first.

- [X] T004 Create `scripts/test-inventory.sh` per research R1 and contracts/test-commands.md: read-only, TSV columns `target tier tests files lines launches`, one row per test target and Jest config, then `TOTAL`; count `@Test` once per declaration, `func test` in XCTest, `it(`/`test(` in Jest specs; opt-in rows flagged `opt-in`; launches counted as `.launch()` calls in non-opt-in UI test files. Make it executable and run it.
- [X] T005 [P] Create `scripts/kit-coverage.sh` per research R2: `swift test --enable-code-coverage` on `apps/svotao-ios/SvotaoKit`, then `xcrun llvm-cov report` on Sources only; print `KIT COVERAGE line=<pct> region=<pct> branch=<pct|n/a>`; exit 2 when llvm-cov is missing. Make it executable.
- [X] T006 Run `scripts/test-inventory.sh` and `scripts/kit-coverage.sh` on the clean tree and record the inventory TSV, the commit sha, Kit lines, and kitLinePct, kitRegionPct, kitBranchPct (per data-model.md Coverage baseline; when branch reads 0/0 note that region is the branch measure) in the "before" block of `specs/006-lean-test-suite/baseline.md`. Cross-check the Kit count against `swift test --package-path apps/svotao-ios/SvotaoKit list`.
- [X] T007 Create fault patches 01 to 05 under `scripts/faults/` per research R3 sample: `01-nutrition-totals.patch` (Nutrients.swift `forAmount` divides by 1000), `02-nutrition-totals.patch` (DaySummary.swift active energy not added), `03-portion-resolution.patch` (PortionResolver.swift uses Claude grams instead of record serving weight), `04-portion-resolution.patch` (AssistantAnswers.swift serving tolerance 10% to 100%), `05-barcode-merge.patch` (BarcodeLookup.swift kcal conflict threshold 5% to 50%). Each is a unified diff against a file under `apps/svotao-ios/SvotaoKit/Sources`; generate by editing, `git diff > patch`, then `git apply -R`; confirm `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources` afterwards.
- [X] T008 Create fault patches 06 to 10 under `scripts/faults/` the same way, only after T007 is done (both tasks temporarily edit `apps/svotao-ios/SvotaoKit/Sources`, so they never run in parallel): `06-search-merge.patch` (MergedSearch.swift same barcode no longer deduplicates), `07-backup-import.patch` (MergePlan.swift barcode conflict no longer relinks references), `08-backup-export.patch` (SvotaoBackup.swift newer schema version accepted), `09-answer-parsing.patch` (AssistantAnswers.swift prose around the JSON accepted), `10-answer-parsing.patch` (AssistantAnswers.swift grams upper bound removed). Same revert and clean check.
- [X] T009 Create `scripts/faults/faults.tsv` (id, area per data-model.md Fault sample.area, file, filter per Fault sample.filter) and `scripts/fault-check.sh` per research R3 and contracts/test-commands.md: refuse with exit 3 if patched files are dirty or a patch is stale, `git apply`, trap-based revert on EXIT INT TERM, run the filtered `swift test`, `git apply -R`, print `NN <area> CAUGHT|MISSED|STALE` (Fault sample.result) and `FAULT CHECK PASS n/n` or `FAULT CHECK FAIL`; accepts optional ids.
- [X] T010 Run `scripts/fault-check.sh` on the unpruned baseline. Every fault must be `CAUGHT`; replace any `MISSED` or `STALE` patch with another fault in the same area and rerun until `FAULT CHECK PASS 10/10`. Confirm `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources` holds. Record the result in `specs/006-lean-test-suite/baseline.md`.
- [X] T011 Record the baseline durations in the "before" block of `specs/006-lean-test-suite/baseline.md`: fastSeconds as the median of three warm runs (per research R5, using the raw commands `swift test --package-path apps/svotao-ios/SvotaoKit` and both Jest configs run in parallel, since `test:fast` does not exist yet), and fullSeconds plus launches from one run of `npx nx run svotao-ios:test` with output saved to a scratch log and `grep -c 'Launch com\.'` (per data-model.md Coverage baseline.fastSeconds, fullSeconds, launches). The measured baseline fullSeconds is a hard requirement (SC-005 is judged against it): if the iOS 27 iPhone Air simulator is unavailable, STOP and ask the user; do not write "not measured" and continue.
- [X] T012 (Sonnet research subagent) Fill `specs/006-lean-test-suite/regression-guards.md` from research R9 step 1: run `git log --format='%h %s' -i -E --grep='fix|crash|bug|regress' -- apps/svotao-ios` and, per hit, `git show --stat` for the test files touched; add one row per guard (state `listed`), including c7f2715 (two-deletes crash check in `testUS4ExpandEditDeleteFlow`) and fc438be (`slowAnswerForAnOlderQueryIsIgnored`).
- [X] T013 (Sonnet research subagent) Extend `specs/006-lean-test-suite/regression-guards.md` per research R9 step 2: `grep -rniE 'regression|bug|crash|guard' apps/svotao-ios/SvotaoKit/Tests apps/svotao-ios/SvotaoTests apps/svotao-ios/SvotaoUITests` and add a row for every comment that marks a guard, copying the comment text into `evidence`, because comments are deleted when files are touched.
- [X] T014 (Sonnet research subagent) Extend `specs/006-lean-test-suite/regression-guards.md` per research R9 step 3: search `specs/*/tasks.md` and `specs/*/spec.md` for named tests (for example 003 T064 lunch hittable, 001 US4-4 target proposal floor) and add a row for each test that still exists in the tree. Check every row's `testId` exists with `grep`; the `after` column stays empty until the area is pruned.

**Checkpoint**: baseline recorded, 10/10 faults caught on the baseline, guard ledger complete. Test files may now be edited.

---

## Phase 3: User Story 2 - Tiered test runs (Priority: P1)

**Goal**: one command for the fast tier (Kit plus both Jest configs, simulator-free) and one for the full tier (simulator app and UI tests), with opt-in tests gated and still compiling.

**Independent Test**: `bun run test:fast` passes without a simulator; `scripts/test-full.sh` exits 2 with `FULL TIER NOT RUN` when no simulator exists; gated tests show as skipped.

- [X] T015 [US2] Create `scripts/test-fast.sh` per contracts/test-commands.md: run `swift test --package-path apps/svotao-ios/SvotaoKit` and both Jest commands (`--runInBand` each) in parallel, print `PASS|FAIL <part> <seconds>s` with the failing log, then `FAST TIER PASS <seconds>s` or `FAST TIER FAIL`; exit 1 on any failure, 2 when `swift` or `npx` is missing; never call `simctl` or `xcodebuild` (FR-023). Make it executable.
- [X] T016 [P] [US2] Create `scripts/test-full.sh` per research R4 and R10: check `xcrun simctl list devices available` for an `iPhone Air` on an iOS 27 runtime (first id when several, print it); when none, print `FULL TIER NOT RUN: no iOS 27 iPhone Air simulator available` to stderr and exit 2; otherwise `xcodegen generate` and `xcodebuild test -project Svotao.xcodeproj -scheme Svotao -destination 'platform=iOS Simulator,id=<id>' CODE_SIGNING_ALLOWED=NO` plus extra args, then `FULL TIER PASS <seconds>s launches=<n>` (launches counted from the log) or `FULL TIER FAIL`. Make it executable.
- [X] T017 [P] [US2] Edit `package.json`: add scripts `test:fast` (`scripts/test-fast.sh`) and `test:full` (`scripts/test-full.sh`); leave the placeholder `test` script and all other scripts unchanged.
- [X] T018 [P] [US2] Edit `apps/svotao-ios/project.json`: change the `test` target so it runs `scripts/test-full.sh` from the repository root and remove its `dependsOn` (the script runs xcodegen, T016); leave `generate`, `test-kit` and `build` unchanged.
- [X] T019 [US2] Edit `apps/svotao-ios/SvotaoTests/LibrarySearchPerformanceTests.swift`: gate the test with `.enabled(if: ProcessInfo.processInfo.environment["PERF_TESTS"] == "1")` (FR-011).
- [X] T020 [US2] Create `apps/svotao-ios/SvotaoUITests/ReviewToolsUITests.swift`: move the three gated diary tools out of `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` and merge them into two tests (performance, review screenshots) in a new class with no launch in `setUp`, gated by `DIARY_TOOLS` before any launch (research R4). Delete the moved tools and their `setUp` launch from `DiaryRedesignUITests.swift` (the file is consolidated later in T042).
- [X] T021 [US2] Verify the tiers: run `bun run test:fast` (must print `FAST TIER PASS`); run `scripts/test-full.sh -only-testing:SvotaoUITests/ReviewToolsUITests -only-testing:SvotaoTests/LibrarySearchPerformanceTests` and check the tests show as skipped and no app launch happened; simulate a missing simulator by running `scripts/test-full.sh` with a stub `xcrun` first on `PATH` that prints no devices and confirm exit code 2 and the `FULL TIER NOT RUN` message.

**Checkpoint**: both tier commands work; opt-in tests compile and skip. Pruning can now be checked with the fast tier and targeted runs.

---

## Phase 4: User Story 1 - Prune and consolidate redundant tests (Priority: P1) 🎯 MVP

**Goal**: at most 270 tests (plan target 249) with at most 10 launches, no regression guard lost, helpers and fixtures with no user removed.

**Independent Test**: `scripts/test-inventory.sh` TOTAL ≤ 270, launches ≤ 10; each area passes its targeted run and its fault ids.

**Method for every task below** (research R7): first update `specs/006-lean-test-suite/regression-guards.md` for the files of the task (set `after` to the planned `<Target>/<Suite>/<test>` plus table row label or flow step, state `moved`); then list each file's tests, merge rows that differ only by input into one `@Test(arguments:)` with a labelled row type, delete trivial shape tests and checks owned by another layer, delete comments, delete helpers and fixtures nobody uses any more; finally run the targeted command. All tasks in this phase are sequential, none is [P]: they share the guard ledger, `Fixtures/` and `TestSupport.swift`. The per-area "after" counts come from plan.md Per-area targets and are targets and guidance; the hard gate is a total of ≤ 270 (T046, T057).

### SvotaoKit: NutritionCore (103 to 28)

- [X] T022 [US1] Delete `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/MonogramTests.swift` and `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/FoodCategoryIconTests.swift` (trivial shapes, research R7). Consolidate `DaySummaryTests.swift` (to 6), `NutrientsTests.swift` (to 2), `KcalLeftTests.swift` (to 2), `TargetsTests.swift` (to 4) in the same folder. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter NutritionCoreTests`.
- [X] T023 [US1] Consolidate `NutrientValidationTests.swift` (to 3), `MealCardSummaryTests.swift` (to 4), `WeekStripTests.swift` (to 4), `RecipeMathTests.swift` (to 2), `QuantityConverterTests.swift` (to 1) in `apps/svotao-ios/SvotaoKit/Tests/NutritionCoreTests/`. Target: area total 28. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter NutritionCoreTests`, then `scripts/fault-check.sh 01 02`.

### SvotaoKit: LabelParser, Habits, Portability

- [X] T024 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/LabelParserTests/LabelParserUnitTests.swift` (line-format table, priority, kJ confidence, missing/empty/inconsistent table), `NutritionTableDetectorTests.swift` (2) and `LabelParserCorpusTests.swift` (1). Target: area total 8. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter LabelParserTests`.
- [X] T025 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/HabitsTests/HabitEngineTests.swift` and `ReminderAndTargetTests.swift` into suggestion, window/weekday, usual-minute, reminder-plan and target-proposal tables. Target: area total 5, and the 001 US4-4 target proposal floor guard stays as a table row. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter HabitsTests`.
- [X] T026 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/PortabilityTests/ExportRoundTripTests.swift` (round trip, import-plan tables, rejected-document table, legacy fixture table) and `BackupMigrationV2Tests.swift` (3). Target: area total 8. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter PortabilityTests`, then `scripts/fault-check.sh 07 08`.

### SvotaoKit: FoodLookup (109 to 41)

- [X] T027 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/BarcodeLookupTests.swift` to 5 (OFF×YAZIO outcome matrix table; merge, kJ, servings, timeout tables). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter FoodLookupTests.BarcodeLookupTests`, then `scripts/fault-check.sh 05`.
- [X] T028 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/MergedSearchTests.swift` to 12 (identity table, merged duplicate-ranking tests, source availability table) and keep `slowAnswerForAnOlderQueryIsIgnored` (guard fc438be). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter FoodLookupTests.MergedSearchTests`, then `scripts/fault-check.sh 06`.
- [X] T029 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/YazioClientTests.swift` to 6 (decode tables, error mapping table). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter FoodLookupTests.YazioClientTests`.
- [X] T030 [US1] Consolidate `OFFClientTests.swift` (4), `OFFDecodingTests.swift` (3), `OneShotSearchTests.swift` (4), `RateLimiterTests.swift` (3), `SearchServingsTests.swift` (2) and keep the two live files `OFFLiveTests.swift` and `YazioLiveTests.swift` unchanged apart from comment deletion, all in `apps/svotao-ios/SvotaoKit/Tests/FoodLookupTests/`. Target: area total 41. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter FoodLookupTests`.

### SvotaoKit: MealAssistant (292 to 95)

- [X] T031 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantAnswersTests.swift` to 15 (one valid-decode table over all answer fixtures, one invalid table per answer kind, portions tolerance table) and `PromptPayloadTests.swift` to 11 (task/model/image table per round, one user-text-in-JSON-string test, system-rules table, photo-descriptions table). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests.AssistantAnswersTests` and `--filter MealAssistantTests.PromptPayloadTests`, then `scripts/fault-check.sh 04 09 10`.
- [X] T032 [US1] Consolidate `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift` to 34 (retry/invalid/timeout rows per round in 3 tables, photo route switches 1 table, payload-shape checks dropped because PromptPayload owns them, portion decisions 23 to 12). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests.AssistantEngineTests`.
- [X] T033 [US1] Consolidate `DayResolverTests.swift` to 4 (relative days, weekdays, explicit dates, DST and year boundary tables) and `CandidateSelectorTests.swift` to 6 (decisive/ambiguous, usability, alternatives tables) in `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/`. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests.DayResolverTests` and `--filter MealAssistantTests.CandidateSelectorTests`.
- [X] T034 [US1] Consolidate `PortionResolverTests.swift` to 5 (stated, served, per-unit, edited tables), `BridgeClientTests.swift` to 6 (status mapping and timeout tables) and `AssistantModelsTests.swift` to 2 (state transition and needs-portion tables) in `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/`. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests.PortionResolverTests`, `--filter MealAssistantTests.BridgeClientTests`, `--filter MealAssistantTests.AssistantModelsTests`, then `scripts/fault-check.sh 03`.
- [X] T035 [US1] Consolidate the small MealAssistant files to 12 tests in total: `PhotoEncoderTests.swift` 4, `CameraRouteDeciderTests.swift` 1, `BridgeAddressTests.swift` 2, `EstimateNamingTests.swift` 1, `AssistantAvailabilityTests.swift` 1, `AssistantCorpusTests.swift` 1, `BridgeLiveTests.swift` 2 (opt-in, only comments removed). Then remove helpers in `TestSupport.swift` and `StubBridgeTransport.swift` that no test uses any more. Target: area total 96. Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests`, then `scripts/fault-check.sh 03 04 09 10`.
- [X] T036 [US1] Delete every file under `apps/svotao-ios/SvotaoKit/Tests/Fixtures/` (assistant, backup, labels, off, yazio, yazio-api) that no remaining Kit test references (`grep -rn` each file name; FR-019). Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter PortabilityTests`, `--filter LabelParserTests`, `--filter FoodLookupTests` and `--filter MealAssistantTests` as a spot check that no used fixture was removed.

### SvotaoTests (76 to 35), simulator

- [X] T037 [US1] Delete `apps/svotao-ios/SvotaoTests/SmokeTests.swift` (any flow proves launch) and consolidate `AssistantLoggerTests.swift` to 6 (candidate sources, no-save-before-log, undo tables) and `AssistantSessionTests.swift` to 1 in `apps/svotao-ios/SvotaoTests/`. Run `scripts/test-full.sh -only-testing:SvotaoTests/AssistantLoggerTests -only-testing:SvotaoTests/AssistantSessionTests`.
- [X] T038 [US1] Consolidate `EstimateMarkTests.swift` to 5 (delete `assistantOriginRoundTripsThroughStoredRaw`, a plain round trip) and `EstimateFoodSaverTests.swift` to 4 in `apps/svotao-ios/SvotaoTests/`. Run `scripts/test-full.sh -only-testing:SvotaoTests/EstimateMarkTests -only-testing:SvotaoTests/EstimateFoodSaverTests`.
- [X] T039 [US1] Consolidate `HealthMappingTests.swift` to 6, `DiaryQueriesTests.swift` to 3, `LogFoodTests.swift` to 3 in `apps/svotao-ios/SvotaoTests/`. Run `scripts/test-full.sh -only-testing:SvotaoTests/HealthMappingTests -only-testing:SvotaoTests/DiaryQueriesTests -only-testing:SvotaoTests/LogFoodTests`.
- [X] T040 [US1] Consolidate `StoreMigrationTests.swift` to 2, `BackupPrivacyTests.swift` to 2, `BridgeCredentialStoreTests.swift` to 2 in `apps/svotao-ios/SvotaoTests/`. Target: SvotaoTests total 35 including the opt-in performance test. Run `scripts/test-full.sh -only-testing:SvotaoTests/StoreMigrationTests -only-testing:SvotaoTests/BackupPrivacyTests -only-testing:SvotaoTests/BridgeCredentialStoreTests`.

### SvotaoUITests (26 to 12, 9 launches)

- [X] T041 [US1] Delete `apps/svotao-ios/SvotaoUITests/SmokeUITests.swift`. In `apps/svotao-ios/SvotaoUITests/AddFlowUITests.swift` merge into `testAddAndLogSavedFood` with one launch: tab bar, toolbar add, partial search, two-tap log, per-meal add, and the assistant-off state (Claude mode hidden, 0 calls) moved from `testAssistantOffAndFailures` (research R7). Remove comments from `LabelScanFlowTests.swift` and keep `testScanLabelSavesAndLogsFood` at 1 launch. Run `scripts/test-full.sh -only-testing:SvotaoUITests/AddFlowUITests -only-testing:SvotaoUITests/LabelScanFlowTests`.
- [X] T042 [US1] Consolidate `apps/svotao-ios/SvotaoUITests/DiaryRedesignUITests.swift` into three flows with the launch in the test body only: `testSeededDayFlow` (header/tiles, seeded cards, expand/edit/delete including the two-deletes crash guard c7f2715, breakdown), `testNavigationFlow` (week strip, empty day and lunch-hittable check from 003 T064, water), `testEnglishLargeTextFlow` (English locale, Sunday week start, XXXL stacked tiles in one launch). Update the guard ledger first. Run `scripts/test-full.sh -only-testing:SvotaoUITests/DiaryRedesignUITests/testSeededDayFlow`, then the other two the same way, one at a time.
- [X] T043 [US1] Create combined assistant fixtures under `apps/svotao-ios/Svotao/Resources/UITestFixtures/assistant/` so each of four flows is served in one launch: text flow (oneFood, twoFoods, alternatives steps in order), portion and estimate flow (from `kebab.json`), photo flow (from `plate.json`), failure flow (`timeout.json`). Bridge steps and source scripts serve requests in order; test data only, `https://bridge.example`. Delete fixtures no flow uses any more (`allEmpty.json`, `invalidTwice.json`, `isError.json`, `kebabPortionsFail.json`, `noFood.json`, `photoIsBarcode.json`, `sourceFailed.json`, `unauthorized.json` unless a remaining flow reads them; check with `grep -rn`).
- [X] T044 [US1] Rewrite `apps/svotao-ios/SvotaoUITests/ClaudeAssistantUITests.swift` as four one-launch flows (one UI flow test per user story of the area; stories may share one flow when they share a launch): `testTextFlow` (sentence to proposal to log, two foods, reject and pick alternative), `testPortionAndEstimateFlow` (kebab decided portion, estimate badge lifecycle), `testPhotoFlow` (plate photo to proposal), `testFailureFlow` (`timeout`: note, retry, manual, composer kept). Update the guard ledger first. Run `scripts/test-full.sh -only-testing:SvotaoUITests/ClaudeAssistantUITests/testTextFlow`, then each other flow one at a time. Only if two scenarios in one flow cannot share a script, do T045; otherwise mark T045 as skipped.
- [X] T045 [US1] Done (needed): edit `apps/svotao-ios/Svotao/App/AssistantUITestSupport.swift` so it accepts a comma-separated scenario list and an `-uiTesting`-only `uiTest.nextScenario` control; production behavior unchanged (FR-021). Re-run the flow that needed it with `scripts/test-full.sh -only-testing:SvotaoUITests/ClaudeAssistantUITests/<test>`. Outcome: not the scenario list. Shared launches need source candidates that answer only some queries, so `CandidateFixture` got an optional `matches` list and `ScriptedSearchProvider` returns only the candidates whose list matches the query (candidates without `matches` answer every query, as before). Production code unchanged; `-uiTesting` only.
- [X] T046 [US1] Run `scripts/test-inventory.sh` and compare each row with plan.md Per-area targets: TOTAL ≤ 270 (hard gate; plan target 249), non-opt-in launches ≤ 10 (plan target 9), Kit lines ≤ 0.7 × the "before" value (data-model.md validation). If an area is above its target, return to its task and prune further. Run `grep -rnE '^\s*(//|/\*)' apps/svotao-ios/SvotaoKit/Tests apps/svotao-ios/SvotaoTests apps/svotao-ios/SvotaoUITests` and delete any remaining comment lines. Sweep for helpers and fixtures that no test uses any more in `apps/svotao-ios/SvotaoTests` and `apps/svotao-ios/SvotaoUITests` (`grep -rn` each helper and fixture name) and delete them (FR-019).

**Checkpoint**: counts at or below target; every area passed its targeted run.

---

## Phase 5: User Story 5 - Prove the safety net holds (Priority: P1)

**Goal**: evidence that the slimmed suite still catches real faults.

**Independent Test**: `scripts/fault-check.sh` prints `FAULT CHECK PASS 10/10` and coverage is within 10 points.

- [X] T047 [US5] Run `scripts/fault-check.sh` for all faults on the slimmed suite. Every fault must be `CAUGHT`; for a `MISSED`, restore a test row in the area (not the whole test) and rerun. Confirm `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources` holds. Record the lines in the "after" block of `specs/006-lean-test-suite/baseline.md`.
- [X] T048 [US5] Run `scripts/kit-coverage.sh` and check that kitLinePct and kitBranchPct (or kitRegionPct where the baseline used the fallback) are each at most 10 points below the "before" values (data-model.md Coverage baseline validation). If more, restore the table rows that cover the lost code in the affected area and rerun its targeted command.
- [X] T049 [US5] Record the "after" inventory and coverage in `specs/006-lean-test-suite/baseline.md` (inventory TSV, Kit lines, kitLinePct, kitRegionPct, kitBranchPct, commit). T057 reuses this record unless test files changed after T049; the inventory is the only part rerun there.
- [X] T050 [US5] Complete `specs/006-lean-test-suite/regression-guards.md`: every row's `after` filled (data-model.md Regression guard.after, never empty), each named test exists (`grep`), and each guard marked `verified` by a fault patch or by a hand-made temporary break that is reverted (research R9). Report any guard that cannot be verified.

**Checkpoint**: the cut is proven; nothing is pushed before this point.

---

## Phase 6: User Story 3 - Targeted runs during development (Priority: P2)

**Goal**: for every test area there is a documented way to run only its tests, and generated task lists use it between steps.

**Independent Test**: each documented command runs only its area; the template mentions targeted runs and one full-tier run at the end.

- [X] T051 [US3] Create `docs/testing-policy.md` containing only the title and section 3 "Targeted runs" per contracts/testing-policy-outline.md: the area to command table of research R6 (nutrition, food-lookup, label-parser, habits, portability, meal-assistant, app-logic, ui-add, ui-diary, ui-assistant, web-client, web-api), the nutrition-dependency rule from data-model.md Test area (whole Kit via `npx nx run svotao-ios:test-kit`), and the mixed-change rule (logic area between steps, full tier once at the end).
- [X] T052 [P] [US3] Edit `.specify/templates/tasks-template.md` per research R8: add a "Test runs" note in the header and in "Within Each User Story" telling agents to run only the affected area's targeted command at the end of each phase, run the full tier once at the final gate, and keep to one UI flow per user story; reference `docs/testing-policy.md`. Add no HTML comments; delete none of the existing structure. Do not edit the speckit skill files.
- [X] T053 [US3] Check one targeted command per area, all 12 areas of the table in `docs/testing-policy.md` (nutrition, food-lookup, label-parser, habits, portability, meal-assistant, app-logic, ui-add, ui-diary, ui-assistant, web-client, web-api): each runs only that area's tests (for the UI areas run one flow, for example `scripts/test-full.sh -only-testing:SvotaoUITests/AddFlowUITests`). Fix the table if a command is wrong.

**Checkpoint**: targeted runs documented and verified.

---

## Phase 7: User Story 4 - Keeping the suite lean over time (Priority: P3)

**Goal**: a written policy with a budget, referenced from CLAUDE.md.

**Independent Test**: `grep -n "testing-policy" CLAUDE.md .specify/templates/tasks-template.md` hits both; the budget is checkable with `scripts/test-inventory.sh`.

- [X] T054 [US4] Complete `docs/testing-policy.md` after T051 (same file, sequential): add the other sections of contracts/testing-policy-outline.md in order (1 Purpose, 2 Tiers with the fast/full/opt-in table of data-model.md Test tier, 4 What deserves a test, 5 One layer per behavior, 6 Table-driven first, 7 UI tests, 8 Opt-in tests, 9 Budget, 10 Regression guards, 11 Fixtures and helpers, 12 Proving safety). Budget exactly per data-model.md Testing policy.budget (at most 1 UI flow test per user story, stories may share one flow when they share a launch; at most 10 non-gated launches, and the cap wins: a new flow that would exceed it replaces or merges an existing flow in the same change; launch only inside the test body) and 270 tests as counted by `scripts/test-inventory.sh`. No code comments in snippets.
- [X] T055 [US4] Edit `CLAUDE.md`: add a short "Testing" section linking `docs/testing-policy.md`; in "Svotao iOS" list `bun run test:fast` and `bun run test:full`; in "publishing the build" replace "Run `npx nx run svotao-ios:test-kit`" with "Run `bun run test:fast` (and `svotao-ios:build` if app code changed)"; keep the release steps and the standing rule about version bump and `scripts/ios-release.sh` intact, changing only the test command. In the same Testing section add an explicit rule (FR-014): between implementation steps run only the affected area's targeted run; run the full tier once, at a feature's final gate; with a pointer to the area to command table in `docs/testing-policy.md`. Add no comments of any kind.
- [X] T056 [US4] Check consistency: `grep -n "test-kit" CLAUDE.md docs/testing-policy.md` shows `test-kit` only as the whole-Kit targeted run, and the budget numbers in `docs/testing-policy.md` match `specs/006-lean-test-suite/spec.md` and data-model.md Test tier.budget.

**Checkpoint**: policy written, referenced and consistent.

---

## Final Phase: Polish and final gate

**Purpose**: quickstart Q2 to Q11 once, on the finished tree. The full tier runs here (run 1 of the flake check is also the Q4 run).

- [X] T057 Q2: run `scripts/test-inventory.sh`; TOTAL ≤ 270 and ≤ 0.4 × the "before" total, Kit lines ≤ 0.7 × "before", launches ≤ 10. Record in the "after" block of `specs/006-lean-test-suite/baseline.md`.
- [X] T058 Q3: run `bun run test:fast` once, `touch apps/svotao-ios/SvotaoKit/Sources/NutritionCore/Nutrients.swift`, then time `/usr/bin/time -p bun run test:fast` three times; record the median as fastSeconds in the "after" block of `specs/006-lean-test-suite/baseline.md`; it must be under 60 s (data-model.md Test tier.budget).
- [X] T059 Q4 and Q8 (full tier, three runs): run `bun run test:full` three times in a row. Tee each run to its own log file in the scratchpad or a temporary folder (T063 reuses these logs). The first run is the single Q4 run: record fullSeconds and `launches=` in the "after" block and check fullSeconds ≤ 0.5 × the "before" fullSeconds (measured in T011) and launches ≤ 10. No run may fail.
- [X] T060 Q8 (fast tier flake check): run `bun run test:fast` three consecutive times with no failing test.
- [X] T061 Q5: confirm `scripts/test-full.sh` prints `FULL TIER NOT RUN` with exit 2 when `xcrun simctl list devices available` shows no iPhone Air (repeat the stubbed check of T021 if the simulator is present), and that `bun run test:fast` still passes.
- [X] T062 Q6 and Q7: if no Kit test or source file changed after Phase 5, reuse the Phase 5 results (T047, T048) and say so in `baseline.md`; otherwise run `scripts/fault-check.sh` (expect `FAULT CHECK PASS 10/10`) and `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources && echo clean`; run `scripts/kit-coverage.sh` and confirm the drop is at most 10 points against "before". (`scripts/fault-check.sh` expects `FAULT CHECK PASS 10/10`; the drop is checked on `scripts/kit-coverage.sh`.)
- [X] T063 Q9: reuse the logs of T059 (no fourth full run): `grep -E "Live|skipped"` on the fast tier output of T060 and `grep -E "LibrarySearchPerformance|ReviewTools|ScreenshotTour"` on a T059 log; the opt-in tests appear as skipped, never executed. Only the single-test run stays: run `TEST_RUNNER_PERF_TESTS=1 scripts/test-full.sh -only-testing:SvotaoTests/LibrarySearchPerformanceTests` and confirm it runs the test.
- [X] T064 Q10 and Q11: run `grep -n "testing-policy" CLAUDE.md .specify/templates/tasks-template.md` (both reference it) and confirm every row in `specs/006-lean-test-suite/regression-guards.md` has an `after` location that exists in the tree. Reuse the Phase 5 result of T050 for the guard verification unless Kit test or source files changed after Phase 5.
- [X] T065 Verify FR-021, FR-022 and the no-comments rule: `git diff --stat HEAD -- apps/svotao-ios/SvotaoKit/Sources apps/svotao-ios/Svotao` shows only files under `apps/svotao-ios/Svotao/Resources/UITestFixtures/` and `apps/svotao-ios/Svotao/App/AssistantUITestSupport.swift` (the only allowed paths; nothing under `SvotaoKit/Sources`, unless a minimal move-a-check change was reported); `git diff --quiet HEAD -- apps/svotao-p2p-share-client apps/svotao-share-api && echo clean` prints `clean` (FR-022); `grep -rnE '^\s*(//|/\*|#[^!])' scripts/test-fast.sh scripts/test-full.sh scripts/test-inventory.sh scripts/kit-coverage.sh scripts/fault-check.sh` and the same for the Swift test folders; a second grep for trailing comments, `grep -rnE ' // | /\*'` in `apps/svotao-ios/SvotaoKit/Tests apps/svotao-ios/SvotaoTests apps/svotao-ios/SvotaoUITests` and in `scripts/`, ignoring `#!` shebangs, `swift-tools-version` and URLs (`https://`), returns nothing; and a grep for the HTML comment opener in `docs/testing-policy.md` and `specs/006-lean-test-suite/tasks.md` return nothing; `git status --short apps/svotao-ios/build-ipa` is empty.
- [X] T066 Update `specs/006-lean-test-suite/checklists/requirements.md` and tick the success criteria of `specs/006-lean-test-suite/spec.md` that `baseline.md` now proves; report any criterion that is not met instead of ticking it. SC-005 may be ticked only against the measured baseline fullSeconds of T011; without it, report SC-005 as unproven (T059). The notes in the checklist must match the final numbers (60% fewer, at most 270, coverage drop at most 10 points, at most 10 launches, fast tier under 60 s).
- [ ] T067 Only if the user approves pushing: delegate to a dedicated Haiku subagent per CLAUDE.md: run `bun run test:fast` first (and `npx nx run svotao-ios:build` if app code changed), bump `MARKETING_VERSION` in `apps/svotao-ios/project.yml`, commit before the release, push, run `scripts/ios-release.sh`, then verify a new successful run with `gh run list --workflow svotao-ios-source.yml`. Otherwise skip and report that nothing was pushed. — not run: waiting for the user's approval

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies. T001 (prerequisite check) is blocking: if spec 005 is not committed, stop.
- **Foundational (Phase 2)**: depends on Setup. Blocks everything: the guard ledger must be complete before any test file is edited.
- **US2 (Phase 3)**: depends on Foundational. Done before US1 so `test:fast` and `test-full.sh` exist as the check tools.
- **US1 (Phase 4)**: depends on Foundational and US2.
- **US5 (Phase 5)**: depends on US1.
- **US3 (Phase 6)** and **US4 (Phase 7)**: run strictly after Phase 5 (US5), as in plan.md and the Implementation Strategy. Both write `docs/testing-policy.md`, so the file-creating task T051 comes first and the US4 policy task T054 follows it.
- **Final Phase**: depends on all stories.

### Within a story

- Update the guard ledger for an area before its test files are edited.
- Within one Kit target, tasks run in order; across targets they also run in order because of the shared guard ledger, `Fixtures/` and `TestSupport.swift`.
- A pruning task ends with its targeted run; never run `bun run test:fast`, `bun run test:full` or the whole Kit between pruning tasks.

---

## Parallel Opportunities

- **Foundational**: `scripts/kit-coverage.sh` (T005) beside `scripts/test-inventory.sh` (T004). T007 and T008 are NOT parallel: both temporarily edit `apps/svotao-ios/SvotaoKit/Sources` to produce patches, so T008 starts only after T007 has reverted its edits.
- **US2**: `scripts/test-full.sh`, `package.json` and `apps/svotao-ios/project.json` edits run together once `scripts/test-fast.sh` exists.
- **US1**: sequential by design (shared ledger and fixtures). Different areas could be split across worktrees only with a merge of `regression-guards.md`; not planned.
- **US5**: sequential (each step reads the previous result).
- **US3**: the template edit (`.specify/templates/tasks-template.md`, T052) runs beside the policy file creation (T051).
- **US4**: sequential (one file, then CLAUDE.md).

---

## Implementation Strategy

### MVP First (Setup + Foundational + US2 + US1)

1. Setup and Foundational: baseline, fault patches, guard ledger.
2. US2: tiers and gating, so every later check is cheap.
3. US1: prune area by area, each with its targeted run and fault ids. This gives the biggest gain (682 to about 249 tests, 26+ launches to 9).
4. **Stop and validate**: inventory, targeted runs.

### Then prove safety, then document

1. US5: fault check and coverage comparison before anything is pushed.
2. US3 and US4: targeted-run docs, template, policy, CLAUDE.md, strictly after US5.
3. Final gate: quickstart Q2 to Q11, three runs of each tier, one full tier run counted as Q4.

### Delivery

- Nothing is pushed or released unless the user approves; then a Haiku subagent bumps the version and runs `scripts/ios-release.sh` per CLAUDE.md.

---

## Notes

- Tasks that name a "Q" refer to `specs/006-lean-test-suite/quickstart.md`.
- Commit only when the user asks.
- If a targeted run fails, fix the test in that same area before moving on; do not widen to the full tier.
