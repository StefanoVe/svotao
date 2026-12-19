# Data Model: Lean Test Suite

These are documentation and tooling records, not app data. They live in `docs/testing-policy.md`, `scripts/`, and the feature folder.

## Test tier

| Field | Type | Rule |
|-------|------|------|
| name | `fast` \| `full` \| `opt-in` | unique |
| contents | list of test targets or gates | each test belongs to exactly one tier |
| command | string | one entry point per tier (`contracts/test-commands.md`) |
| budget | duration | fast < 60 s warm; full ≤ 50% of the baseline full run |
| whenRequired | text | see table |
| simulatorNeeded | bool | fast must be `false` |

| Tier | Contents | Command | Budget | When required |
|------|----------|---------|--------|---------------|
| fast | SvotaoKit tests (live gated off), client Jest, API Jest | `bun run test:fast` | < 60 s warm | before every push and release; plus `nx run svotao-ios:build` when app code changed |
| full | SvotaoTests, SvotaoUITests (gated off) | `bun run test:full` | ≤ 50% of baseline | once, at a feature's final gate; optional otherwise |
| opt-in | OFF/YAZIO/BRIDGE live, PERF_TESTS, DIARY_TOOLS, SHOT_APPEARANCE | env var plus the tier command | none | only when switched on; must compile in fast and full |

## Test area

| Field | Type | Rule |
|-------|------|------|
| id | string | unique |
| tier | fast \| full | |
| testTarget | string | SwiftPM test target, Xcode target or Jest config |
| targetedCommand | string | runs only this area (FR-013) |
| sourcePaths | list | code whose change makes this area "affected" |

| Area | Tier | Target | Source paths |
|------|------|--------|--------------|
| nutrition | fast | NutritionCoreTests | SvotaoKit/Sources/NutritionCore |
| food-lookup | fast | FoodLookupTests | SvotaoKit/Sources/FoodLookup |
| label-parser | fast | LabelParserTests | SvotaoKit/Sources/LabelParser |
| habits | fast | HabitsTests | SvotaoKit/Sources/Habits |
| portability | fast | PortabilityTests | SvotaoKit/Sources/Portability |
| meal-assistant | fast | MealAssistantTests | SvotaoKit/Sources/MealAssistant |
| app-logic | full | SvotaoTests | apps/svotao-ios/Svotao (non-view code) |
| ui-add | full | SvotaoUITests/AddFlowUITests, LabelScanFlowTests | Svotao/Features/FoodSearch, BarcodeScan, LabelScan |
| ui-diary | full | SvotaoUITests/DiaryRedesignUITests | Svotao/Features/Diary |
| ui-assistant | full | SvotaoUITests/ClaudeAssistantUITests | Svotao/Features/ClaudeAssistant, Camera |
| web-client | fast | client jest.config.ts | apps/svotao-p2p-share-client |
| web-api | fast | API jest.config.ts | apps/svotao-share-api, interfaces |

A change in `SvotaoKit/Sources/NutritionCore` also affects every Kit area that depends on it; the targeted run is then the whole Kit (`npx nx run svotao-ios:test-kit`).

## Testing policy

| Field | Rule |
|-------|------|
| path | `docs/testing-policy.md` |
| sections | as `contracts/testing-policy-outline.md` |
| referencedFrom | CLAUDE.md, `.specify/templates/tasks-template.md` |
| budget | ≤ 1 UI flow test per user story (stories may share one flow when they share a launch); the suite-wide cap of 10 launches wins, and a new flow that would exceed it replaces or merges an existing flow in the same change; ≤ 10 non-gated launches in total; a launch only inside the test body |

## Coverage baseline

Stored in `specs/006-lean-test-suite/baseline.md`, one block "before" (after 005 is committed) and one "after".

| Field | Type | Rule |
|-------|------|------|
| commit | sha | clean tree |
| inventory | TSV from `scripts/test-inventory.sh` | tests, files, lines, launches per target |
| kitLinePct, kitRegionPct, kitBranchPct | number | from `scripts/kit-coverage.sh`; branch falls back to region when llvm reports 0/0, and the fallback is noted |
| fastSeconds | number | median of 3 warm runs |
| fullSeconds | number | one full-tier run |
| launches | int | from the full-tier log |

Validation: after.total ≤ 270 and ≤ 0.4 × before.total; after.kitLines ≤ 0.7 × before.kitLines; before.kitLinePct − after.kitLinePct ≤ 10 and the same for branch; after.fastSeconds < 60; after.fullSeconds ≤ 0.5 × before.fullSeconds; after.launches ≤ 10.

## Regression guard

Ledger `specs/006-lean-test-suite/regression-guards.md`.

| Field | Rule |
|-------|------|
| testId | `<Target>/<Suite>/<test>` at baseline |
| protects | behavior or bug, one line |
| evidence | commit sha, spec task id, or test comment text |
| after | new `<Target>/<Suite>/<test>` plus table row label or flow step; never empty at the end |

State: `listed` → `moved` (after filled) → `verified` (the new test fails when the guarded behavior is broken, checked by hand or by a fault patch).

## Fault sample

| Field | Rule |
|-------|------|
| id | `NN`, matches `scripts/faults/NN-<area>.patch` |
| area | one of nutrition totals, portion resolution, barcode merge, search merge, backup import, backup export, answer parsing |
| file | a path under `SvotaoKit/Sources` |
| filter | `swift test --filter` value |
| result | `CAUGHT` \| `MISSED` \| `STALE` |

Validation: every area of FR-018 has at least one sample; every sample is `CAUGHT` on the baseline (else it is replaced) and on the slimmed suite; after the run `git diff --quiet HEAD -- SvotaoKit/Sources` holds.
