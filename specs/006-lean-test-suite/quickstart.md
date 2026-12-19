# Quickstart: Validate the Lean Test Suite

Run from the repo root on the development Mac. Live tests stay off: do not export `OFF_LIVE_TESTS`, `YAZIO_LIVE_TESTS` or `BRIDGE_LIVE_TESTS`.

## Q0. Preconditions

```sh
git status --short apps/svotao-ios
git log -1 --format=%h
```

Expected: no changes under `apps/svotao-ios` (spec 005 committed). The sha is the baseline commit.

## Q1. Baseline (before any pruning)

```sh
scripts/test-inventory.sh
scripts/kit-coverage.sh
bun run test:fast
bun run test:full
scripts/fault-check.sh
```

Expected: total about 680; Kit line, region and branch percentages printed; both tiers pass; every fault `CAUGHT`. Everything is copied into `specs/006-lean-test-suite/baseline.md` under "before", with the full-tier seconds and launch count.

## Q2. Inventory after pruning

```sh
scripts/test-inventory.sh
```

Expected: `TOTAL` tests ≤ 270 and ≤ 40% of the baseline; Kit lines ≤ 70% of the baseline; launches ≤ 10.

## Q3. Fast tier timing

```sh
bun run test:fast
touch apps/svotao-ios/SvotaoKit/Sources/NutritionCore/Nutrients.swift
/usr/bin/time -p bun run test:fast
```

Expected: `FAST TIER PASS`; `real` under 60 s. Repeat the last two lines three times and record the median.

## Q4. Full tier

```sh
bun run test:full
```

Expected: `FULL TIER PASS`, `launches=` at most 10, seconds at most half of the baseline full run.

## Q5. Simulator missing

```sh
xcrun simctl list devices available | grep "iPhone Air"
```

If none is listed, `bun run test:full` prints `FULL TIER NOT RUN` and exits 2, and `bun run test:fast` still passes.

## Q6. Fault check

```sh
scripts/fault-check.sh
git diff --quiet HEAD -- apps/svotao-ios/SvotaoKit/Sources && echo clean
```

Expected: `FAULT CHECK PASS 10/10` and `clean`.

## Q7. Coverage comparison

```sh
scripts/kit-coverage.sh
```

Expected: line and branch (or region, as noted in `baseline.md`) each at most 10 points below "before".

## Q8. Flake check

```sh
for run in 1 2 3; do bun run test:fast || break; done
for run in 1 2 3; do bun run test:full || break; done
```

Expected: six passes, no test failing in any run.

## Q9. Opt-in tests compile but do not run

```sh
bun run test:fast 2>&1 | grep -E "Live|skipped"
bun run test:full 2>&1 | grep -E "LibrarySearchPerformance|ReviewTools|ScreenshotTour"
```

Expected: the live suites and the three opt-in UI/perf tests appear as skipped, never as executed; the builds succeed. Then `TEST_RUNNER_PERF_TESTS=1 scripts/test-full.sh -only-testing:SvotaoTests/LibrarySearchPerformanceTests` runs the performance test.

## Q10. Targeted runs and docs

```sh
swift test --package-path apps/svotao-ios/SvotaoKit --filter PortabilityTests
grep -n "testing-policy" CLAUDE.md .specify/templates/tasks-template.md
```

Expected: only Portability tests run; both files reference `docs/testing-policy.md`; the template tells agents to run targeted tests between steps and the full tier once at the final gate.

## Q11. Regression guards

Open `specs/006-lean-test-suite/regression-guards.md`. Expected: every row has an "after" location, and each named test exists in the tree.
