# Contract: Test Commands

Developer-facing entry points. All run from the repo root. None writes outside `.build/`, `node_modules/.cache`, Xcode DerivedData and, for `fault-check.sh`, the patched source files it restores. Exit codes: `0` pass, `1` test failure, `2` cannot run (missing tool or simulator), `3` refused (dirty files or stale patch).

## `bun run test:fast` → `scripts/test-fast.sh`

- **Runs**: `swift test --package-path apps/svotao-ios/SvotaoKit`, `npx jest --config apps/svotao-p2p-share-client/jest.config.ts --runInBand`, `npx jest --config apps/svotao-share-api/jest.config.ts --runInBand`, in parallel.
- **Inputs**: none. Live env vars are ignored unless already exported by the caller.
- **Output**: per part `PASS <part> <seconds>s` or `FAIL <part> <seconds>s` followed by that part's failure log, then `FAST TIER PASS <seconds>s` or `FAST TIER FAIL`.
- **Exit**: 0 when all three pass, else 1; 2 if `swift` or `npx` is missing.
- **Budget**: < 60 s with a warm build.
- **Required**: before every push and every iOS release (with `npx nx run svotao-ios:build` when app code changed).

## `bun run test:full` → `scripts/test-full.sh [xcodebuild args...]`, also `npx nx run svotao-ios:test`

- **Runs**: simulator check, `xcodegen generate`, then `xcodebuild test -project Svotao.xcodeproj -scheme Svotao -destination 'platform=iOS Simulator,id=<id>' CODE_SIGNING_ALLOWED=NO` plus any extra args (for example `-only-testing:SvotaoUITests/DiaryRedesignUITests/testNavigationFlow`).
- **Inputs**: optional `TEST_RUNNER_PERF_TESTS=1`, `TEST_RUNNER_DIARY_TOOLS=1`, `TEST_RUNNER_SHOT_APPEARANCE=light|dark` to switch opt-in tests on.
- **Output**: xcodebuild output, then `FULL TIER PASS <seconds>s launches=<n>` (launches counted from the log) or `FULL TIER FAIL`.
- **Exit**: 0, 1, or 2 with `FULL TIER NOT RUN: no iOS 27 iPhone Air simulator available` on stderr.
- **Budget**: ≤ 50% of the baseline full run; ≤ 10 launches without opt-in vars.
- **Required**: once, at a feature's final gate.

## `npx nx run svotao-ios:test-kit`

Unchanged: `swift test --package-path SvotaoKit`. Whole-Kit targeted run.

## Targeted runs

`swift test --package-path apps/svotao-ios/SvotaoKit --filter <Target>[.<Suite>]`, `scripts/test-full.sh -only-testing:<Target>/<Class>[/<test>]`, `npx jest --config <config> --runInBand <path> [-t <name>]`. Area to command table: `research.md` R6.

## Opt-in switches

| Var | Scope | Effect |
|-----|-------|--------|
| `OFF_LIVE_TESTS=1` | SvotaoKit | Open Food Facts live tests |
| `YAZIO_LIVE_TESTS=1` | SvotaoKit | YAZIO live tests |
| `BRIDGE_LIVE_TESTS=1` with `BRIDGE_URL`, `BRIDGE_PASSWORD` in the environment only | SvotaoKit | bridge live tests |
| `TEST_RUNNER_PERF_TESTS=1` | SvotaoTests | library search performance |
| `TEST_RUNNER_DIARY_TOOLS=1` | SvotaoUITests | `ReviewToolsUITests` |
| `TEST_RUNNER_SHOT_APPEARANCE=light\|dark` | SvotaoUITests | `ScreenshotTourUITests` |

Every opt-in test still compiles in the fast or full tier run.

## `scripts/test-inventory.sh`

- **Read-only.** Output TSV: `target tier tests files lines launches`, one row per test target and Jest config, then `TOTAL`.
- **Exit**: 0. Rules: `research.md` R1.

## `scripts/kit-coverage.sh`

- **Runs**: `swift test --enable-code-coverage` on SvotaoKit, then `xcrun llvm-cov report` on Sources only.
- **Output**: `KIT COVERAGE line=<pct> region=<pct> branch=<pct|n/a>`.
- **Exit**: 0, 1 if tests fail, 2 if `llvm-cov` is missing.

## `scripts/fault-check.sh [NN...]`

- **Runs**: each patch in `scripts/faults/faults.tsv` (or the given ids): check clean, `git apply`, filtered `swift test`, `git apply -R`, check clean.
- **Output**: one line per fault `NN <area> CAUGHT|MISSED|STALE`, then `FAULT CHECK PASS n/n` or `FAULT CHECK FAIL`.
- **Exit**: 0 when all `CAUGHT`; 1 on any `MISSED`; 3 when a patched file is dirty before the run or a patch is stale.
- **Guarantee**: `git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources` holds after exit, including after Ctrl-C.
