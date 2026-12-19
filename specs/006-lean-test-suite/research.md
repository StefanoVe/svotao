# Research: Lean Test Suite

All figures come from the working tree on 2026-12-19 (spec 005 edits included, not yet committed). The baseline is measured again after 005 is committed (R0).

Baseline as surveyed: SvotaoKit 563 `@Test` (MealAssistant 292, FoodLookup 109, NutritionCore 103, LabelParser 23, Portability 21, Habits 15), SvotaoTests 76, SvotaoUITests 26 test methods, Jest 17 (client 12, API 5). Total 682. UI tests call `launch()` far more than 26 times: `DiaryRedesignUITests` launches in `setUp` (also for the 3 gated tools), `ClaudeAssistantUITests` launches 2 to 5 times per test (16 non-gated launches in 6 tests).

## R0. Prerequisite: spec 005 lands first

- **Decision**: No pruning starts until the 005 work (MealAssistant sources, `PortionDecision.swift`, `MealAssistantTests/*`, `ClaudeAssistantUITests`, `kebab*.json` fixtures) is committed. The baseline (R1, R2) is recorded on that commit.
- **Rationale**: Pruning rewrites the same test files. A baseline taken on a dirty tree cannot be reproduced, and fault patches (R3) would not apply cleanly.
- **Alternatives**: Prune around 005 files only. Rejected: MealAssistant is half of the suite.

## R1. Counting tests and recording the baseline

- **Decision**: Add `scripts/test-inventory.sh`, read-only, output one TSV row per test target: `target  tier  tests  files  lines  launches`, then a `TOTAL` row. Rules:
  - Swift Testing (SvotaoKit, SvotaoTests): count `@Test` declarations. A parameterized `@Test(arguments:)` is one declaration, so a table counts once (FR-001). Cross-check for SvotaoKit with `swift test --package-path apps/svotao-ios/SvotaoKit list`, which lists each function once.
  - XCTest (SvotaoUITests): count `func test` methods.
  - Jest: count `it(` and `test(` calls in `*.spec.ts` under the two apps.
  - Lines: `wc -l` of every `.swift` file in each test target, fixtures excluded.
  - Launches: count `.launch()` calls in UI test files whose class is not opt-in. This is exact because the policy (R8) forbids launching in `setUp` and in loops. The authoritative check is the full-tier log: `grep -c 'Launch com\.'` on the `xcodebuild test` output.
  - Opt-in tests (live, perf, tools) are counted in the total and flagged `opt-in` in the tier column.
- **Rationale**: Static counting is instant and needs no simulator. The `list` cross-check catches macros the grep misses.
- **Alternatives**: Parse `.xcresult` bundles. Rejected: needs a full simulator run for every count.
- The baseline is saved as `specs/006-lean-test-suite/baseline.md` (inventory output, coverage, durations).

## R2. Coverage of SvotaoKit

- **Decision**: `swift test --package-path apps/svotao-ios/SvotaoKit --enable-code-coverage`, then `xcrun llvm-cov report <.build/debug/SvotaoKitPackageTests.xctest/Contents/MacOS/SvotaoKitPackageTests> -instr-profile <.build/debug/codecov/default.profdata> -ignore-filename-regex='(Tests|\.build|checkouts)/' -show-branch-summary`. Paths come from `swift test --show-codecov-path` and `swift build --show-bin-path`. Wrapped in `scripts/kit-coverage.sh`, which prints the `TOTAL` line: line %, region %, branch %.
- Branch metric: Swift's instrumentation emits regions for each branch arm but often no llvm branch records, so the `Branches` column can read 0/0. When it does, region coverage is the branch measure, for both baseline and after, and `baseline.md` says so.
- Live tests stay off during measurement (no env vars), so baseline and after cover the same code paths.
- **Alternatives**: Xcode coverage through `xcodebuild -enableCodeCoverage`. Rejected: needs the simulator and mixes app code in.

## R3. Fault injection without a mutation framework

- **Decision**: `scripts/fault-check.sh` and `scripts/faults/`. Each fault is one unified diff `scripts/faults/NN-<area>.patch` against `SvotaoKit/Sources`. `scripts/faults/faults.tsv` maps each patch to the `swift test --filter` of its area. For each row the script:
  1. refuses (exit 3) if `git diff --quiet HEAD -- <files in patch>` fails, because the patched files must be clean;
  2. runs `git apply --check` and reports `STALE` (exit 3) if the patch no longer applies;
  3. `git apply`, sets `trap 'git apply -R <patch>' EXIT INT TERM`, runs the filtered tests;
  4. `git apply -R` and checks again that the files are clean;
  5. records `CAUGHT` if the run failed and `MISSED` if it passed.
  The script exits 0 only when every row is `CAUGHT`.
- Sample (covers FR-018, at least one per named area):

| # | Area | File | Fault | Filter |
|---|------|------|-------|--------|
| 01 | nutrition totals | NutritionCore/Nutrients.swift | `forAmount` divides by 1000 | NutritionCoreTests |
| 02 | nutrition totals | NutritionCore/DaySummary.swift | active energy not added to budget | NutritionCoreTests |
| 03 | portion resolution | MealAssistant/PortionResolver.swift | Claude grams used instead of record serving weight | MealAssistantTests |
| 04 | portion resolution | MealAssistant/AssistantAnswers.swift | portions serving tolerance widened 10% to 100% | MealAssistantTests |
| 05 | barcode merge | FoodLookup/BarcodeLookup.swift | kcal conflict threshold 5% to 50% | FoodLookupTests |
| 06 | search merge | FoodLookup/MergedSearch.swift | same barcode no longer deduplicates | FoodLookupTests |
| 07 | backup import | Portability/MergePlan.swift | barcode conflict no longer relinks references | PortabilityTests |
| 08 | backup export | Portability/SvotaoBackup.swift | newer schema version accepted | PortabilityTests |
| 09 | answer parsing | MealAssistant/AssistantAnswers.swift | prose around the JSON object accepted | MealAssistantTests |
| 10 | answer parsing | MealAssistant/AssistantAnswers.swift | grams upper bound removed | MealAssistantTests |

- The sample runs against the baseline too: a fault the baseline misses is replaced, so the check proves the slimmed suite, not a weak sample.
- **Rationale**: `git apply -R` is exact and the trap guarantees revert on failure or Ctrl-C. Refusing dirty files means a revert can never destroy user edits.
- **Alternatives**: `git stash` around each fault (rejected: touches unrelated work), muter/mutation tools (rejected: no maintained Swift 6 tool, minutes per run).

## R4. Tiers

- **Decision**:
  - **Fast**: `scripts/test-fast.sh`, exposed as `bun run test:fast`. Runs `swift test --package-path apps/svotao-ios/SvotaoKit` and both Jest configs (`--runInBand` each) in parallel, waits for all, prints one status line per part and exits non-zero if any failed.
  - **Full**: `scripts/test-full.sh`, exposed as `bun run test:full` and called by `nx run svotao-ios:test`. Runs `xcodegen generate` and `xcodebuild test` on iPhone Air for `SvotaoTests` and `SvotaoUITests`.
  - **Opt-in**: env gates only. Kit live tests keep `OFF_LIVE_TESTS`, `YAZIO_LIVE_TESTS`, `BRIDGE_LIVE_TESTS`. `LibrarySearchPerformanceTests` gets `.enabled(if: env PERF_TESTS == "1")`. The 3 diary tools move out of `DiaryRedesignUITests` into a new `SvotaoUITests/ReviewToolsUITests.swift` class with no `setUp` launch, gated by `DIARY_TOOLS`; `ScreenshotTourUITests` keeps `SHOT_APPEARANCE`. For xcodebuild the variables are passed as `TEST_RUNNER_<NAME>=1`.
- Why env gates and not an `.xctestplan`: gates already exist and work identically under `swift test` and `xcodebuild`; gated tests compile in every normal run (FR-010); XcodeGen 2.49 can reference test plans but the plan JSON must be hand-maintained beside `project.yml`, adding a second place to change. The one real defect, launching before the skip, is fixed by moving tools into a class without `setUp` launch.
- **Alternatives**: separate gated UI target (rejected: another target in `project.yml` for 3 tests), test plans (above).

## R5. Fast tier timing (< 60 s, warm)

- **Decision**: Warm = one full `bun run test:fast` first, then `touch` one file in `SvotaoKit/Sources/NutritionCore/` and time `bun run test:fast` with `/usr/bin/time -p`, three runs, median recorded in `baseline.md`. Swift and Jest run in parallel so the budget is the slowest part, not the sum. If Jest dominates, add `--cache` (default on) and never `--no-cache`.
- **Alternatives**: `hyperfine`. Rejected: extra dependency for three runs.

## R6. Targeted runs per area

| Area | Command |
|------|---------|
| Nutrition | `swift test --package-path apps/svotao-ios/SvotaoKit --filter NutritionCoreTests` |
| Food lookup | `... --filter FoodLookupTests` |
| Label parser | `... --filter LabelParserTests` |
| Habits | `... --filter HabitsTests` |
| Portability | `... --filter PortabilityTests` |
| Meal assistant | `... --filter MealAssistantTests` (one suite: `--filter MealAssistantTests.PortionResolverTests`) |
| App logic (simulator) | `scripts/test-full.sh -only-testing:SvotaoTests/<Suite>` |
| UI area | `scripts/test-full.sh -only-testing:SvotaoUITests/<Class>/<test>` |
| Web client | `npx jest --config apps/svotao-p2p-share-client/jest.config.ts --runInBand <path>` |
| Signaling API | `npx jest --config apps/svotao-share-api/jest.config.ts --runInBand <path>` |

Rule for mixed changes: logic and screens changed together run the logic area between steps and the full tier once at the final gate (spec US3-3).

## R7. Pruning per area

Method per file: list its `@Test`s, group rows that differ only by input and expectation into one `@Test(arguments:)` with a labelled row type (the row's label appears in the failure message, FR-003), delete trivial shape tests (FR-004), delete checks already asserted in another layer (FR-005), then confirm no regression guard (R9) was lost. Helpers and fixtures with no remaining reference are deleted (FR-019).

**SvotaoKit, 563 to 185**

| Target | Before | After | Main moves |
|--------|-------:|------:|------------|
| AssistantEngineTests | 72 | 34 | retry/invalid/timeout rows per round in 3 tables; photo route switches 1 table; payload-shape checks dropped (owned by PromptPayload); portion decisions 23 to 12 (serving vs grams, failure modes, alternative picks as tables) |
| AssistantAnswersTests | 58 | 15 | one valid-decode table over all answer fixtures; one invalid table per answer kind; portions tolerance table |
| PromptPayloadTests | 33 | 11 | task/model/image table per round; 4 "user text inside one JSON string" tests to 1; system-rules table; photo-descriptions table |
| DayResolverTests | 24 | 4 | relative days, weekdays, explicit dates, DST and year boundary tables |
| CandidateSelectorTests | 20 | 6 | decisive/ambiguous table, usability table, alternatives table |
| PortionResolverTests | 16 | 5 | stated, served, per-unit, edited tables |
| BridgeClientTests | 13 | 6 | status mapping table, timeout table |
| AssistantModelsTests | 13 | 2 | state transition table, needs-portion table |
| PhotoEncoder, CameraRoute, BridgeAddress, EstimateNaming, Availability, Corpus, BridgeLive | 43 | 12 | 4, 1, 2, 1, 1, 1, 2 (live opt-in) |
| **MealAssistantTests** | **292** | **95** | |
| BarcodeLookupTests | 22 | 5 | OFF×YAZIO outcome matrix table; merge, kJ, servings, timeout tables |
| MergedSearchTests | 22 | 12 | identity table; duplicate ranking tests merged; source availability table |
| YazioClientTests | 17 | 6 | decode tables; error mapping table |
| OFFClient, OFFDecoding, OneShotSearch, RateLimiter, SearchServings, live | 48 | 18 | 4, 3, 4, 3, 2, 2 (live opt-in) |
| **FoodLookupTests** | **109** | **41** | |
| **NutritionCoreTests** | **103** | **28** | Monogram (7) and FoodCategoryIcon (4) deleted; DaySummary 6, Validation 3, MealCard 4, Targets 4, WeekStrip 4, Nutrients 2, KcalLeft 2, RecipeMath 2, QuantityConverter 1 |
| **LabelParserTests** | **23** | **8** | line-format table, priority, kJ confidence, missing/empty/inconsistent table; detector 2; corpus 1 |
| **PortabilityTests** | **21** | **8** | round trip; import-plan tables; rejected-document table; legacy fixture table; v1 migration 3 |
| **HabitsTests** | **15** | **5** | suggestion table, window/weekday, usual minute, reminder plan, target proposal tables |

**SvotaoTests, 76 to 35**: SmokeTests deleted (any flow proves launch); LibrarySearchPerformanceTests 1 opt-in; AssistantLogger 13 to 6 (candidate sources table, no-save-before-log table, undo table); EstimateMark 14 to 5 (`assistantOriginRoundTripsThroughStoredRaw` deleted as plain round trip); HealthMapping 13 to 6; EstimateFoodSaver 8 to 4; DiaryQueries 6 to 3; LogFood 5 to 3; StoreMigration 5 to 2; BackupPrivacy 4 to 2; BridgeCredentialStore 3 to 2; AssistantSession 3 to 1. Overlap with Kit: none of these duplicate Kit assertions (they test SwiftData and Keychain glue), so the cut is consolidation only.

**SvotaoUITests, 26 tests to 12 (9 in the full tier, 9 launches; 2 ReviewTools and 1 ScreenshotTour opt-in)**

| Flow | Launch | Absorbs |
|------|-------:|---------|
| `AddFlowUITests.testAddAndLogSavedFood` | 1 | tab bar, toolbar add, partial search, two-tap log, per-meal add; assistant-off state (Claude mode hidden, 0 calls) moved here from `testAssistantOffAndFailures` |
| `LabelScanFlowTests.testScanLabelSavesAndLogsFood` | 1 | unchanged |
| `DiaryRedesignUITests.testSeededDayFlow` | 1 | US1 header/tiles, US3 seeded cards, US4 expand/edit/delete incl. the two-deletes crash guard (c7f2715), US6 breakdown |
| `DiaryRedesignUITests.testNavigationFlow` | 1 | US2 week strip, US3 empty day and lunch-hittable check (003 T064), US5 water |
| `DiaryRedesignUITests.testEnglishLargeTextFlow` | 1 | English locale and Sunday week start, XXXL stacked tiles, in one launch |
| `ClaudeAssistantUITests.testTextFlow` | 1 | sentence to proposal to log, two foods, reject and pick alternative |
| `ClaudeAssistantUITests.testPortionAndEstimateFlow` | 1 | kebab decided portion, estimate badge lifecycle |
| `ClaudeAssistantUITests.testPhotoFlow` | 1 | plate photo to proposal |
| `ClaudeAssistantUITests.testFailureFlow` | 1 | one failure (`timeout`): note, retry, manual, composer kept |
| `ReviewToolsUITests` (opt-in) | 0 | 3 diary tools merged to 2: performance, review screenshots |
| `ScreenshotTourUITests` (opt-in) | 0 | unchanged |

Deleted from UI as logic owned by Kit (FR-005): failure-kind mapping for `unauthorized`, `isError`, `invalidTwice` (`AssistantEngineTests` failure table), camera label and barcode routes (`CameraRouteDeciderTests`; label route also exercised by `LabelScanFlowTests`), `sourceFailed` and `kebabPortionsFail` states (engine failure tables), `SmokeUITests`.

Multi-scenario launches: a flow needing several assistant scenarios uses one combined fixture under `Svotao/Resources/UITestFixtures/assistant/` whose bridge steps and source scripts serve the requests in order (test data only). Only if two scenarios need incompatible source scripts, `AssistantUITestSupport.swift` (active only with `-uiTesting`) accepts a comma-separated scenario list and an `-uiTesting`-only `uiTest.nextScenario` control. Production behavior is unchanged (FR-021). Unused scenario fixtures are deleted.

**Arithmetic**: Kit 95 + 41 + 28 + 8 + 8 + 5 = 185 (MealAssistant rows 34 + 15 + 11 + 4 + 6 + 5 + 6 + 2 + 12 = 95); app 35; UI 12; Jest 17. Total 185 + 35 + 12 + 17 = **249** ≤ 270, a 63.5% cut from 682. The 21-test margin absorbs guards that must stay separate. Kit lines: target ≤ 5,600 from about 8,000 (≥ 30%, FR-002); tables and removed duplicate setup are expected to reach about 45%.

## R8. Testing policy location

- **Decision**: `docs/testing-policy.md` (outline in `contracts/testing-policy-outline.md`). CLAUDE.md gets a short "Testing" section linking it and replacing "run `test-kit` before push" with "run `bun run test:fast` (and `svotao-ios:build` if app code changed)". `.specify/templates/tasks-template.md` gets a "Test runs" note in the header and in "Within Each User Story": targeted run per phase, one full tier at the final gate, budget of one UI flow per story. The `speckit-tasks` skill text is generated by spec-kit and is not edited; it reads the template.
- No auto-memory edits.

## R9. Regression guards before deletion

- **Decision**: Before touching an area, build `specs/006-lean-test-suite/regression-guards.md` with one row per guard: test id, what it protects, evidence, where it lives after pruning. Sources:
  1. `git log --format='%h %s' -i -E --grep='fix|crash|bug|regress' -- apps/svotao-ios` and, per hit, `git show --stat` for test files it touched (c7f2715 added the two-deletes crash check to `testUS4ExpandEditDeleteFlow`; fc438be fixed stale search results, guarded by `slowAnswerForAnOlderQueryIsIgnored`).
  2. Comments in test files containing `Regression`, `bug`, `crash` (they are deleted when the file is touched, so they are captured first).
  3. `grep -n` of test names in `specs/*/tasks.md` and `specs/*/spec.md` (for example 003 T064 lunch hittable, 001 US4-4 target proposal floor).
- A guard may be folded into a table row or a flow step, never dropped. The ledger's "after" column is filled in the same task that moves it.

## R10. Simulator unavailable

- **Decision**: `scripts/test-full.sh` first runs `xcrun simctl list devices available` and looks for an `iPhone Air` on an `iOS 27` runtime. If missing it prints `FULL TIER NOT RUN: no iOS 27 iPhone Air simulator available` to stderr and exits 2, distinct from test failure (1). The fast tier never calls `simctl` or `xcodebuild`, so it is unaffected (FR-023). With two matching devices it uses the first id and prints it.
