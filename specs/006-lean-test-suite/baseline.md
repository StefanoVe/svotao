# Baseline: Lean Test Suite

## before

- commit: ce534c3 (clean tree; spec 006 folder untracked only)
- inventory (`scripts/test-inventory.sh`):

```
target	tier	tests	files	lines	launches
SvotaoKit	fast	556	42	8002	0
SvotaoKit-live	opt-in	8	3	140	0
SvotaoTests	full	75	11	1333	0
SvotaoTests-perf	opt-in	1	1	119	0
SvotaoUITests	full	25	5	1341	13
SvotaoUITests-opt-in	opt-in	1	1	148	0
web-client	fast	11	3	349	0
web-api	fast	5	1	111	0
TOTAL	-	682	67	11543	13
```

- Cross-check: `swift test --package-path apps/svotao-ios/SvotaoKit list` lists 564 Kit tests. Inventory Kit total is 556 + 8 live = 564, a match. Research R0 quoted 563 before this measurement; the difference is one test, not a counting error.
- Jest: `it.each` in `webrtc.service.spec.ts` counts as one declaration (4 reported rows). The Jest runner reports 12 client tests and 5 API tests; the inventory counts 11 + 5 declarations.
- Kit lines (`kitLines`): 8142 (Swift test code under `SvotaoKit/Tests`, fixtures excluded, live files included).
- kitLinePct: 96.01 (llvm-cov TOTAL, Sources only)
- kitRegionPct: 89.85
- kitBranchPct: n/a. llvm-cov reports 0/0 branches (`Branches` column `-`), so region (89.85) is the branch measure for this baseline.
- Coverage line: `KIT COVERAGE line=96.01% region=89.85% branch=n/a`
- fastSeconds: 15 (median of three warm runs: 15, 14, 15 seconds wall; warm-up run 17 seconds). Clock resolution is one second. Command: Kit `swift test` in parallel with both Jest configs (`--runInBand`), wall time of the slowest part.
- fullSeconds: 1195 (wall time of `xcodebuild test` on iPhone Air id 03A19B3E-897A-47F0-8427-F64472D16F62, after `nx run svotao-ios:generate`)
- launches: 33 (`grep -c 'Launch com\.'` on the full-run log). This counts every `Launch com.svotao.app` activity line, and some are nested sub-steps, so 33 is an upper bound on app launches, not an exact count.
- full run result: FAILED (xcodebuild exit 65)
  - `DiaryRedesignUITests.testUS6BreakdownFlow`: "Failed to get matching snapshots: Timed out while evaluating UI query" (204 s).
  - `BackupPrivacyTests` (4 issues) and `BridgeCredentialStoreTests`: `.keychain(-34018)` (errSecMissingEntitlement). This is an unsigned-simulator build artifact (`CODE_SIGNING_ALLOWED=NO`), not a logic failure.
  - 76 Swift Testing tests in 10 suites ran; 7 issues; the other suites passed.
  - Other XCTest suites passed: AddFlowUITests, ClaudeAssistantUITests, LabelScanFlowTests, ScreenshotTourUITests, SmokeUITests.
- `npx nx run svotao-ios:test` did not run tests: it failed in 5 s on destination resolution (log kept as `full-baseline-nx-attempt.log`).

### Fault check (baseline suite)

`scripts/fault-check.sh` on commit ce534c3, before any pruning:

```
01 nutrition totals CAUGHT
02 nutrition totals CAUGHT
03 portion resolution CAUGHT
04 portion resolution CAUGHT
05 barcode merge CAUGHT
06 search merge CAUGHT
07 backup import CAUGHT
08 backup export CAUGHT
09 answer parsing CAUGHT
10 answer parsing CAUGHT
FAULT CHECK PASS 10/10
```

Each CAUGHT run was checked for real test failures (`Test run with N tests ... failed`), not build errors. No patch was substituted.

Patch deviations from tasks.md (all in the same area, all in `apps/svotao-ios/SvotaoKit/Sources`):

- 04: the serving tolerance constant is `PortionLimits.servingTolerance` in `MealAssistant/PortionDecision.swift`, not in `AssistantAnswers.swift`. The patch edits that constant (0.10 to 1.00).
- 06: the same-barcode rule is in `FoodLookup/SearchRanking.swift` (`isSameProduct`), not `MergedSearch.swift`. The patch removes the barcode-equality line.
- 08: the decode guard alone cannot make a newer version pass (`migrate` would still throw), so the patch has two hunks in `SvotaoBackup.swift`: the guard accepts `currentSchemaVersion + 1`, and migration uses `min(version, currentSchemaVersion)`.
- 09: `AssistantAnswers.jsonObjectData` extracts the first `{` to the last `}` instead of requiring the whole text to be JSON.
- 10: removes the `grams <= PortionLimits.maxGrams` check in `AssistantAnswers.validate`.


### Note on the full tier (T021)

- The full tier now signs ad hoc for the simulator (`CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=NO GENERATE_INFOPLIST_FILE=YES`) instead of `CODE_SIGNING_ALLOWED=NO`. The `-34018` Keychain failures of the baseline (`BackupPrivacyTests`, `BridgeCredentialStoreTests`) were a build-setting issue. With the new settings both suites pass (`-only-testing:SvotaoTests/BridgeCredentialStoreTests -only-testing:SvotaoTests/BackupPrivacyTests`: 7 tests in 2 suites).
- Single run `scripts/test-full.sh -only-testing:SvotaoUITests/DiaryRedesignUITests/testUS6BreakdownFlow`: FAILED (`FULL TIER FAIL`, 198 s). It still shows "Failed to get matching snapshots: Timed out while evaluating UI query" at the `Obiettivi` navigation bar check after tapping `breakdown.editTargets`. It fails alone too, so it is not caused by the other tests in the run.

## after

Final gate (T057 to T066), on the working tree after the three compaction passes. The Kit test files changed after the Phase 5 run, so the inventory, Kit lines, fault check, coverage, fast and full tiers and guard check were all rerun here. The earlier after values (Kit lines 8083, coverage 95.90 and 89.60) were measured before the last compaction and are replaced below.

- commit: ce534c3 + uncommitted working tree (no commit made; T067 not run)
- inventory (`scripts/test-inventory.sh`, T057):

```
target	tier	tests	files	lines	launches
SvotaoKit	fast	182	49	5548	0
SvotaoKit-live	opt-in	8	3	140	0
SvotaoTests	full	34	10	1400	0
SvotaoTests-perf	opt-in	1	1	119	0
SvotaoUITests	full	9	4	1081	9
SvotaoUITests-opt-in	opt-in	3	2	330	0
web-client	fast	11	3	349	0
web-api	fast	5	1	111	0
TOTAL	-	253	73	9078	9
```

- Test count: 253 against 682 before (62.9% fewer). FR-001 and SC-001 gate ≤ 270 (and ≤ 40% of 682 = 272.8): MET.
- Kit lines (`find apps/svotao-ios/SvotaoKit/Tests -name '*.swift' -not -path '*/Fixtures/*' | xargs cat | wc -l`): 5688 against 8142 before, which is 30.15% fewer. Gate ≤ 5699 (0.7 x 8142): MET.
- kitLinePct: 95.90 (before 96.01, drop 0.11 points)
- kitRegionPct: 89.60 (before 89.85, drop 0.25 points)
- kitBranchPct: n/a (llvm-cov reports 0/0 branches; region is the branch measure, as before)
- Coverage line: `KIT COVERAGE line=95.90% region=89.60% branch=n/a` (`scripts/kit-coverage.sh`, T062). Drop 0.11 line and 0.25 region, both at most 10 points: MET.

### Timing and launches

- fastSeconds: 14 (median of three warm runs after `touch` of `apps/svotao-ios/SvotaoKit/Sources/NutritionCore/Nutrients.swift`: 14.16, 14.11 and 14.03 s wall by `/usr/bin/time -p`; the script reports 14 s each time; warm-up run 15 s). Before: 15. Gate under 60 s: MET.
- fullSeconds, run 1 (Q4): 633 s (`FULL TIER PASS 633s launches=9`). Runs 2 and 3: 613 s and 604 s. Before: 1195 s. Gate ≤ 0.5 x 1195 = 597.5 s: NOT MET. Run 1 is 47% less than the baseline, and every run is above the gate.
- launches: 9 in each full run (`grep -c 'Launch com\.'` on each log), matching the inventory count of 9. Before: 33 by the same log grep (an upper bound) and 13 by the inventory. Gate ≤ 10: MET.
- Comparison caveat for fullSeconds: the baseline run was not a clean run. It failed with xcodebuild exit 65: `DiaryRedesignUITests.testUS6BreakdownFlow` timed out after 204 s, and `BackupPrivacyTests` and `BridgeCredentialStoreTests` failed with keychain -34018 under `CODE_SIGNING_ALLOWED=NO`. The after runs use the ad hoc signing settings from the T021 note and all three passed. The baseline therefore includes a 204 s hung query and a different signing setup, so the two runs are not like-for-like. Removing the 204 s leaves about 991 s, and 633 s would still be about 36% less, not 50%. SC-005 is not ticked on either reading.

### Full tier runs (T059, flake check of SC-009)

Logs are kept in the scratchpad (`/private/tmp/claude-501/s/478090960725/scratchpad/final-full-1.log`, `final-full-2.log`, `final-full-3.log`).

| run | result | wall | launches |
|-----|--------|------|----------|
| 1 | PASS | 633 s | 9 |
| 2 | PASS | 613 s | 9 |
| 3 | PASS | 604 s | 9 |

No run failed. The skipped tests in each run are the opt-in ones: `ReviewToolsUITests.testCaptureReviewScreenshots`, `ScreenshotTourUITests.testScreenshotTour`, `searchStaysUnderMedianThresholdWithSeededLibrary()`, and the Kit live suites.

### Fast tier flake check (T060)

Three consecutive runs of `bun run test:fast`, all PASS: 29 s, 13 s and 14 s. The first run came straight after the full tier runs and was slower; the warm median is 14 s.

### Opt-in tests (T063)

- Fast tier: the Kit live suite `Bridge live` is reported skipped and its tests are skipped (the `OFF`, `YAZIO` and `BRIDGE` live switches are not set; none exported).
- Full tier logs (runs 1 to 3): each opt-in test is skipped as above, and no app launch comes from them.
- Single performance run: `TEST_RUNNER_PERF_TESTS=1 scripts/test-full.sh -only-testing:SvotaoTests/LibrarySearchPerformanceTests` ran `searchStaysUnderMedianThresholdWithSeededLibrary()`, which passed after 3.496 s (`FULL TIER PASS 24s`). Log: `/private/tmp/claude-501/s/478090960725/scratchpad/perf-opt-in.log`.

### No simulator (T061, FR-023)

With a stub `xcrun` on PATH that lists no devices, `scripts/test-full.sh` printed `FULL TIER NOT RUN: no iOS 27 iPhone Air simulator available` and exited 2. The real simulator is present on this Mac, so the check used the stub. `bun run test:fast` passed in T058 and T060.

### Fault check (T062)

`scripts/fault-check.sh` on the working tree, all 10 faults:

```
01 nutrition totals CAUGHT
02 nutrition totals CAUGHT
03 portion resolution CAUGHT
04 portion resolution CAUGHT
05 barcode merge CAUGHT
06 search merge CAUGHT
07 backup import CAUGHT
08 backup export CAUGHT
09 answer parsing CAUGHT
10 answer parsing CAUGHT
FAULT CHECK PASS 10/10
EXIT 0
```

No MISSED or STALE line. `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources` is clean after the run.

### Regression guards (T064)

Every `after` test name in `regression-guards.md` exists in the tree (flow names, table functions and the single-case tests). The row labels for the backup rows are prefixes of the actual case labels ("switch off, backup carries assistant settings" and "switch on, backup without assistant settings"). `CLAUDE.md` and `.specify/templates/tasks-template.md` both reference `docs/testing-policy.md`.

### Checks (T065)

- `git diff --stat HEAD -- apps/svotao-ios/SvotaoKit/Sources apps/svotao-ios/Svotao`: only `apps/svotao-ios/Svotao/App/AssistantUITestSupport.swift` (test-only support, `-uiTesting`) and the files under `apps/svotao-ios/Svotao/Resources/UITestFixtures/assistant/`. Nothing under `SvotaoKit/Sources`.
- FR-022: `apps/svotao-p2p-share-client` and `apps/svotao-share-api` have no changes (clean).
- No-comments check: the scripts have only shebang lines starting with `#`. The Swift `#` hits are macros (`#expect` and similar), not comments. Trailing `//` appears only inside `http://` string literals in test data. No `///` lines. No HTML comment opener in `docs/testing-policy.md` or `tasks.md`.
- `git status --short apps/svotao-ios/build-ipa` is empty.

### Summary: before and after

| measure | before | after | gate | result |
|---------|--------|-------|------|--------|
| tests | 682 | 253 | ≤ 270 | met |
| Kit test lines | 8142 | 5688 (30.15% fewer) | ≤ 5699 | met |
| launches | 33 (log grep upper bound), 13 (inventory) | 9 | ≤ 10 | met |
| fastSeconds | 15 | 14 | < 60 | met |
| fullSeconds | 1195 (failed run) | 633 / 613 / 604 | ≤ 597.5 | not met |
| coverage line / region | 96.01 / 89.85 | 95.90 / 89.60 | drop ≤ 10 | met |
| faults caught | 10/10 | 10/10 | 10/10 | met |
| flake check | n/a | fast 3/3 pass, full 3/3 pass | zero flakes | met for fast and full; opt-in tier run once only |
