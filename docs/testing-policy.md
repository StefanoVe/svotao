# Testing policy

## 1. Purpose

This suite exists to catch real faults. Every test costs run time and upkeep, so a test must earn its place. The suite must stay small enough that the fast tier runs before every push.

## 2. Tiers

The suite has three tiers. Each test belongs to exactly one tier.

| Tier | What it contains | Command | Time budget | When it is required |
|------|------------------|---------|-------------|---------------------|
| Fast | SvotaoKit tests (live tests off), client Jest tests, API Jest tests. No simulator. | `bun run test:fast` | Under 60 s with a warm build (about 15 s measured) | Before every push and every release. Also `npx nx run svotao-ios:build` when app code changed. |
| Full | SvotaoTests (app logic) and SvotaoUITests (UI flows), with opt-in tests off. Needs an iOS 27 iPhone Air simulator. | `bun run test:full` | At most 50% of the baseline full run | Once, at a feature's final gate. Optional otherwise. |
| Opt-in | Live network tests, performance, diary review tools and the screenshot tour. | The env var, plus the tier command | None | Only when switched on. They must compile in the fast and full tiers. |

A push or a release needs only the fast tier. Add the app build when app code changed (FR-012).

`bun run test:full` runs `scripts/test-full.sh`. The script picks the first iOS 27 iPhone Air simulator by id and signs ad hoc for the simulator. If no such simulator exists, it exits with code 2 and prints `FULL TIER NOT RUN`. `npx nx run svotao-ios:test` runs the same script.

## 3. Targeted runs

Run only the command for the area you changed. Each command runs only that area's tests.

| Area | Targeted command | Covers |
|------|------------------|--------|
| Nutrition | `swift test --package-path apps/svotao-ios/SvotaoKit --filter NutritionCoreTests` | NutritionCoreTests |
| Food lookup | `swift test --package-path apps/svotao-ios/SvotaoKit --filter FoodLookupTests` | FoodLookupTests |
| Label parser | `swift test --package-path apps/svotao-ios/SvotaoKit --filter LabelParserTests` | LabelParserTests |
| Habits | `swift test --package-path apps/svotao-ios/SvotaoKit --filter HabitsTests` | HabitsTests |
| Portability | `swift test --package-path apps/svotao-ios/SvotaoKit --filter PortabilityTests` | PortabilityTests |
| Meal assistant | `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests` | MealAssistantTests |
| App logic | `scripts/test-full.sh -only-testing:SvotaoTests/DiaryQueriesTests` | One SvotaoTests suite, named in the command |
| UI add | `scripts/test-full.sh -only-testing:SvotaoUITests/AddFlowUITests` | AddFlowUITests (for the label scan flow, use `SvotaoUITests/LabelScanFlowTests`) |
| UI diary | `scripts/test-full.sh -only-testing:SvotaoUITests/DiaryRedesignUITests/testNavigationFlow` | One diary flow (for every diary flow, use `SvotaoUITests/DiaryRedesignUITests`) |
| UI assistant | `scripts/test-full.sh -only-testing:SvotaoUITests/ClaudeAssistantUITests/testPhotoFlow` | One assistant flow (for every assistant flow, use `SvotaoUITests/ClaudeAssistantUITests`) |
| Web client | `npx jest --config apps/svotao-p2p-share-client/jest.config.ts --runInBand apps/svotao-p2p-share-client` | Client Jest tests |
| Web API | `npx jest --config apps/svotao-share-api/jest.config.ts --runInBand apps/svotao-share-api` | API Jest tests |

Rules for targeted runs:

- Between implementation steps, run only the targeted command of each affected area.
- Run the full tier (`bun run test:full`) once, at the final gate of a feature.
- A change to logic and screens together runs the logic area between steps. Run the full tier once at the end.
- A change to `SvotaoKit/Sources/NutritionCore` affects every Kit area that uses it. Then run the whole Kit with `npx nx run svotao-ios:test-kit`.

## 4. What deserves a test

A test is worth its cost when it protects one of these:

- User-facing behavior.
- A decision with branches.
- Parsing and validation of data from outside the app.
- A privacy guarantee.
- A fixed bug.

These do not deserve a test:

- Static data shapes.
- Icons and monograms.
- Plain Codable round trips.
- Getters.
- Constants.

## 5. One layer per behavior

Each behavior is tested in one layer only.

- Logic lives in the SvotaoKit tests.
- App tests cover the glue to SwiftData, Keychain and HealthKit.
- UI tests check the flow only. They never check calculations.

If a check appears in two layers, keep it in the lower layer and delete it from the higher one.

## 6. Table-driven first

Cases that differ only by input and expected result form one parameterized test, `@Test(arguments:)`. Give the row type a readable label, so a failing row names its input. A parameterized test counts as one test for the budget.

## 7. UI tests

- Write one UI flow test per user story of a UI area.
- Stories may share one flow when they share one launch.
- Launch the app only inside the test body. Never launch it in `setUp` or in a loop.
- When a flow needs several assistant scenarios, use one launch with a combined fixture. Put the fixture under `apps/svotao-ios/Svotao/Resources/UITestFixtures/`.
- UI tests check that the flow works. Calculations and failure mapping belong in the SvotaoKit tests.

## 8. Opt-in tests

Live network, performance, screenshot and review tests are gated by environment variables. Each gate must run before any app launch. Each opt-in test must still compile in normal runs.

| Variable | Scope | Effect |
|----------|-------|--------|
| `OFF_LIVE_TESTS=1` | SvotaoKit | Open Food Facts live tests |
| `YAZIO_LIVE_TESTS=1` | SvotaoKit | YAZIO live tests |
| `BRIDGE_LIVE_TESTS=1` with `BRIDGE_URL` and `BRIDGE_PASSWORD` | SvotaoKit | Bridge live tests |
| `PERF_TESTS=1` (through `TEST_RUNNER_PERF_TESTS=1`) | SvotaoTests | Library search performance |
| `DIARY_TOOLS=1` (through `TEST_RUNNER_DIARY_TOOLS=1`) | SvotaoUITests | `ReviewToolsUITests` |
| `SHOT_APPEARANCE=light` or `dark` (through `TEST_RUNNER_SHOT_APPEARANCE`) | SvotaoUITests | `ScreenshotTourUITests` |

Set these variables on one command line, for example `TEST_RUNNER_PERF_TESTS=1 scripts/test-full.sh`. Do not export them in a shell profile. For the bridge tests, put the address and password only in the environment. Never write them into a file, a fixture or a logged command. In docs and examples, use `https://bridge.example`.

## 9. Budget

Budget for each feature and for the whole suite:

- Each feature adds at most one UI flow test per user story (FR-016). Stories may share one flow when they share a launch.
- The whole suite has at most 10 non-gated app launches. This cap wins. A new flow that would exceed it replaces or merges an existing flow in the same change.
- The whole suite has at most 270 tests, counted by `scripts/test-inventory.sh`. A parameterized test counts as one.
- A feature that would exceed any budget removes or merges tests in the same change.

Check the budget with `scripts/test-inventory.sh`. Run it before and after a feature. The output lists tests, files, lines and launches per target, so the change per target is visible. At the last inventory run the suite had 253 tests and 9 launches.

## 10. Regression guards

A test that protects a fixed bug may be merged into another test, but it must not be removed. Record each regression guard in the feature's guard ledger, `specs/006-lean-test-suite/regression-guards.md` for this feature.

## 11. Fixtures and helpers

Delete a fixture or helper in the same change that removes its last user. Do not leave unused fixtures behind.

## 12. Proving safety

Two scripts show that the tests still catch faults after a change that removes tests.

- `scripts/fault-check.sh [NN...]` applies each fault patch from `scripts/faults/faults.tsv`, runs the filtered Kit tests and reverts the patch. Every fault must show `CAUGHT`. It exits with code 3 when a patched file is dirty or a patch is stale.
- `scripts/kit-coverage.sh` prints line, region and branch coverage of the SvotaoKit sources.

Run both when a change removes or merges tests. Coverage of the shared logic may drop by at most 10 percentage points against the baseline (FR-017). The fault check is the main proof.
