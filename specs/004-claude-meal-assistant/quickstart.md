# Quickstart and validation: Claude meal assistant and one camera button (004)

**Plan**: [plan.md](./plan.md) | **Contracts**: [bridge](./contracts/bridge-contract.md), [UI](./contracts/ui-contract.md), [backup](./contracts/backup-contract.md)

This guide covers how to build, test and validate 004. Run every command from the repository root unless stated. Record each result (pass/fail, date, notes) at the bottom of this file. The scenarios reference the contracts instead of repeating them.

## Prerequisites

- macOS with Xcode 27 and the **iOS 27 simulator runtime**; the reference device is the **iPhone Air** simulator. A physical iPhone is needed only for V3 and Q9 (live camera).
- XcodeGen (`brew install xcodegen`), Bun/Node for the Nx wrapper (`bun install`).
- For opt-in live checks only: a reachable bridge of your own, its address and its password. They are never committed (see "Live bridge tests").
- Optional: an HTTP proxy (Proxyman or Charles) for Q7 on device.

## Build and test commands (from CLAUDE.md)

```sh
npx nx run svotao-ios:generate
npx nx run svotao-ios:test-kit
npx nx run svotao-ios:build
npx nx run svotao-ios:test
```

- `generate` is needed after `project.yml` changes (the new `MealAssistant` product) and after adding files.
- `test-kit` runs all SvotaoKit suites on the macOS host, including the new `MealAssistantTests`, `OneShotSearchTests`, `NutritionTableDetectorTests` and the backup v2 tests.
- `test` runs `SvotaoTests` and `SvotaoUITests` on the iPhone Air.

**Lean UI tests** (project memory): between steps run only the targeted suite; run the full `test` once at the end.

```sh
cd apps/svotao-ios
xcodebuild test -project Svotao.xcodeproj -scheme Svotao \
  -destination 'platform=iOS Simulator,name=iPhone Air' CODE_SIGNING_ALLOWED=NO \
  -only-testing:SvotaoUITests/ClaudeAssistantUITests
```

Targeted SvotaoKit run: `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests`.

## Live bridge tests (opt-in, never in default runs)

`BridgeLiveTests` run only when `BRIDGE_LIVE_TESTS=1`. They read `BRIDGE_URL` and `BRIDGE_PASSWORD` from the environment. Keep both in your local `.env` at the repository root, which is gitignored, and export them without printing:

```sh
set -a; . ./.env; set +a
BRIDGE_LIVE_TESTS=1 npx nx run svotao-ios:test-kit
```

Never paste the values into a command line that is logged, a file under `specs/` or `apps/`, a test fixture, or a launch argument. The tests assert shapes and status codes only and never print the password or the address.

## Launch arguments (DEBUG only)

| Argument | Effect |
|---|---|
| `-uiTesting` | existing in-memory seed (002) |
| `-uiTestingAssistant <scenario>` | assistant available with the fake address `https://bridge.example` and a fake in-memory password; bridge answers and search results come from `Svotao/Resources/UITestFixtures/assistant/<scenario>.json`; calls are recorded (research R25) |
| `-uiTestCameraImage <name>` | the camera uses a bundled image (`plate-sample`, `label-sample`) instead of the live view |
| `-uiTestLabelImage label-sample` | existing label route (002), must keep working |

Scenarios: `oneFood`, `twoFoods`, `noFood`, `allEmpty`, `sourceFailed`, `unauthorized`, `timeout`, `isError`, `invalidTwice`, `plate`, `photoIsBarcode`, `alternatives`.

## Verify first (at the start of implementation)

| # | Check | Pass | Fallback (research) |
|---|---|---|---|
| V1 | A 0.1.9 store opens with the new schema (`StoreMigrationTests` with the `store-0.1.9` fixture) | opens; entries and values intact; `nutritionEstimated` false; `AssistantSettings` gone | versioned schema with a custom stage (R19) |
| V2 | In Claude mode the search field's return key reads "Invia"/"Send", and the message action is reachable with the keyboard up (keyboard toolbar) | both true on the iPhone Air simulator | custom bottom-bar `TextField` in Claude mode (R17) |
| V3 | One `DataScannerViewController` with barcode and text types delivers live barcodes and `capturePhoto` on a device | barcode recognised without shutter; shutter returns a photo | two scanner configurations swapped on shutter (R10) |

## Validation scenarios

### Q1. Logic (SvotaoKit)

`npx nx run svotao-ios:test-kit` is green, including: bridge response mapping and timeouts (bridge contract § 7), answer validation fixtures, prompt payload privacy, `AssistantEngine` flows (one food, two foods, no food, estimate only when all sources answered empty, no estimate on failure, rejected never return, 60 s budget, cancellation, one retry), `DayResolver`, `PortionResolver`, `CandidateSelector`, `EstimateNaming`, `PhotoEncoder` (SC-010), `AssistantCorpusTests` (20 stubbed requests: values equal and no estimate, SC-004), `KcalLeftTests`, `CameraRouteDeciderTests`, `NutritionTableDetector` on positive and negative OCR fixtures (SC-015), `OneShotSearch`, and backup v2 (backup contract § Tests). All existing suites unchanged.

### Q2. US1: a sentence to Claude (SC-001, SC-004)

Run `ClaudeAssistantUITests.testSentenceToProposalToRecap` (`oneFood`, then `twoFoods`).
- Add bubble → message → type → Invia → OK: 4 taps; the card's values equal the scripted candidate's values; the recap shows name, meal, portion, kcal, macros, source and kcal left (UI contract § 4).
- Two foods: the multi-food recap appears with nothing logged; one OK logs both.
- Logged recap: Annulla removes the entries and returns to Claude mode with the original request text; Aggiungi altro returns to Claude mode with an empty field; Fatto closes and the Diary shows the entries.
- Normal search with the send key: the recorded call count stays 0.

### Q3. US2: off by default, failures (SC-007, SC-008, SC-011)

Run `ClaudeAssistantUITests.testAssistantOffAndFailures`.
- Without `-uiTestingAssistant`: `addFood.message` does not exist; search, camera barcode and label flows run; 0 bridge calls.
- With `unauthorized`, `timeout`, `isError`, `invalidTwice`: each shows its note (UI contract § 5) within the limit; Claude mode and the text stay; Riprova and Cerca a mano exist; Chiudi dismisses the note and returns to Claude mode with the typed text.
- Offline device with the assistant on: sending in Claude mode shows "Assistente non raggiungibile" immediately (engine test; manual check with airplane mode).
- Manual: settings rejects `http://bridge.example` with the field message; Verifica against a stub reports success and wrong password. `BackupPrivacyTests` (app tests) is green.

### Q4. US3: one camera button (SC-002, SC-014, SC-015)

Run `ClaudeAssistantUITests.testCameraRoutes` with `-uiTestCameraImage plate-sample` (`plate` scenario) and `label-sample`.
- The bottom bar shows exactly meal, message and camera (meal and camera when off).
- Plate: shutter → cards → OK: 4 taps. Label: the existing review opens, also with the assistant off.
- Plate with the assistant off: "Non riconosciuto…" and Cerca a mano; 0 calls.
- `photoIsBarcode`: the app switches to the barcode route.
- The existing `LabelScanFlowTests` stays green.
- Manual, on a physical iPhone (T149): a live barcode with no shutter tap shows the proposal card, and OK logs it in 3 taps from the Diary (add bubble, camera, OK, SC-002).

### Q5. US4: say no (SC-003)

Run `ClaudeAssistantUITests.testRejectAndPickAlternative` (`alternatives`).
- No → at least 3 alternatives with sources → tap one logs it (+2 taps).
- Cerca ancora with "lindt" → new set without rejected products.
- Two foods: an alternative on row 1 leaves row 2 unchanged; Rimuovi on row 2 then OK logs only row 1.

### Q6. US5: estimates (SC-005, SC-012)

Run `ClaudeAssistantUITests.testEstimateBadgeLifecycle` (`allEmpty`, `sourceFailed`).
- All empty → estimate card with Stima and the "Non trovato…" line; OK → the diary row shows the badge; library search shows the food with the badge.
- Source failed → error card with Riprova and Stima comunque; no automatic estimate.
- Stima comunque followed by OK adds at most 2 taps to the happy path (SC-003).
- Edit quantity, meal and day of the entry: the badge stays. "Modifica valori" or "Sostituisci alimento" with a database food: the badge goes.
- A second estimate with the same name updates the library food; the first entry's kcal is unchanged.
- App tests: `EstimateMarkTests` (repository rules, data model § 1) and V1.

### Q7. Privacy on a device (SC-001, SC-007, SC-010, FR-031)

With a proxy, a test build and your own bridge: with the assistant off, search, scan and log for 2 minutes: no request to the bridge host. With it on, normal search: none. One text request and one photo request: inspect bodies; only the fields in bridge contract § 6 appear; the photo is ≤ 1 MB, ≤ 1280 px and has no EXIF/GPS (save the base64 and run `mdls` or `exiftool`). After the request, the app container has no new image file.

### Q8. Performance (SC-006)

On a device with a reachable bridge: 20 text requests and 10 photo requests; record time from Invia or shutter to the first card. Pass: ≥ 90% under 10 s (text) and 15 s (photo).

### Q9. Look and accessibility (FR-042 – FR-044)

On the iPhone Air simulator: AX5 text size (no clipped numbers on any card), Reduce Motion, light and dark, English (`-AppleLanguages (en)`), VoiceOver labels and identifiers of UI contract § 10.

### Q10. Removal and code rules (SC-014, FR-040)

- `grep -rn "import FoundationModels" apps/svotao-ios` → nothing.
- `apps/svotao-ios/Svotao/Features/Assistant/` and `SvotaoTests/AssistantEvalTests.swift` do not exist; `AssistantSettings` appears nowhere in `apps/svotao-ios`.
- No comments in changed files: `git diff -U0 -- apps/svotao-ios | grep -E '^\+.*(//|/\*|<!--)'` returns only tool-required lines (`// swift-tools-version`).
- No bridge secret or real address in the app or specs: after `set -a; . ./.env; set +a`, both `git grep -n -F "$BRIDGE_URL" -- apps specs` and `git grep -n -F "$BRIDGE_PASSWORD" -- apps specs` return nothing (the commands never print the values themselves).

### Q11. Release (CLAUDE.md)

After `test-kit` and `build` are green and the change is pushed: bump `MARKETING_VERSION` in `apps/svotao-ios/project.yml`, run `scripts/ios-release.sh`, and check `gh run list --workflow svotao-ios-source.yml` shows a new successful run. Delegated to a Haiku subagent per CLAUDE.md.

## Results

| Check | Result | Date | Notes |
|---|---|---|---|
| V1 | pass | 2026-12-19 | Lightweight migration from 0.1.9. StoreMigrationTests 5 of 5 pass. |
| V2 | pass (fallback used) | 2026-12-19 | The system key does not read Invia and the keyboard toolbar item is absent, so the custom bottom-bar TextField with a send label is used. See verify-first.md. |
| V3 | skipped | 2026-12-19 | Owner decision: no physical-device checks for 004. |
| Q1 | pass | 2026-12-19 | `svotao-ios:test-kit` green: 103 tests in 11 suites (plus the targeted MealAssistant, FoodLookup, LabelParser and other filters run earlier). Full app suite: 76 unit tests pass; UI 25 run, 4 skipped, 1 failure outside 004 (`DiaryRedesignUITests/testUS6BreakdownFlow`, breakdown → Obiettivi, from uncommitted diary-breakdown work predating 004); `testAssistantOffAndFailures` crashed once and passed on rerun. |
| Q2 | pass | 2026-12-19 | ClaudeAssistantUITests/testSentenceToProposalToRecap passes (oneFood, twoFoods). MealAssistantTests 224, OneShotSearchTests 9 and AssistantLoggerTests pass. |
| Q3 | pass | 2026-12-19 | testAssistantOffAndFailures passes. BackupPrivacyTests and BridgeCredentialStoreTests pass; 20 app unit tests including the logger tests pass. |
| Q4 | pass | 2026-12-19 | testCameraRoutes passes on the simulator with a scripted test image. NutritionTableDetectorTests 6, LabelParserTests 23, PhotoEncoderTests 9, LabelScanFlowTests and AddFlowUITests (5) pass. When Claude recognises a nutrition table in a photo, the label scan opens without that photo, because LabelScanFlow has no photo input. |
| Q5 | pass | 2026-12-19 | testRejectAndPickAlternative passes. |
| Q6 | pass | 2026-12-19 | testEstimateBadgeLifecycle passes. EstimateMarkTests and EstimateFoodSaverTests 22 and FoodLookupTests 103 pass. |
| Q7 | skipped | 2026-12-19 | Owner decision: device and proxy checks not run. |
| Q8 | skipped | 2026-12-19 | Owner decision: needs a device and the live bridge. Live bridge tests are opt-in (BRIDGE_LIVE_TESTS=1) and were not run. |
| Q9 | skipped | 2026-12-19 | Owner decision: no accessibility pass for 004. A first XXXL screenshot run found truncation on the camera, bottom bar, proposal card and settings; those layouts were fixed but not re-verified. Dark mode not checked. |
| Q10 | pass | 2026-12-19 | No FoundationModels import; old Assistant folder and eval tests are gone; isEstimate appears only in the migration test and fixtures; no comments. The bridge address appears only in the untracked brief, and the password in no file under apps, specs or docs. |
| Q11 | skipped | 2026-12-19 | Owner decision: no version bump, commit, push or release for 004. |
