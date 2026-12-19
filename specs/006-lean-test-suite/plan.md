# Implementation Plan: Lean Test Suite

**Branch**: `006-lean-test-suite` | **Date**: 2026-12-19 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/006-lean-test-suite/spec.md`

## Summary

Cut the suite from 682 tests to about 249 (63.5% fewer, table-driven tests counted once), app launches in UI tests from well over 26 to 9, and split runs into a fast tier (SvotaoKit plus both Jest configs, under 60 s warm), a full tier (simulator app and UI tests, once at a feature's final gate) and env-gated opt-in tests. Safety is proven by a scripted fault check (10 reversible source patches, all must be caught), a Kit coverage comparison (at most 10 points lost) and three clean runs. A testing policy with a budget, referenced from CLAUDE.md and the spec-kit tasks template, keeps the suite lean. Details: [research.md](./research.md).

## Technical Context

**Language/Version**: Swift 6.4 (Xcode 27.3, iOS 27 SDK); TypeScript for Jest; Bash for scripts.

**Primary Dependencies**: Swift Testing and XCTest/XCUITest; XcodeGen 2.49; Jest 30 with jest-preset-angular 14.6 and ts-jest 29; Nx (`nx:run-commands`); Bun as package runner; `xcrun llvm-cov` for coverage; `git apply` for faults.

**Storage**: N/A. Records are Markdown in the feature folder (`baseline.md`, `regression-guards.md`) and patch files under `scripts/faults/`.

**Testing**: SvotaoKit host tests (`swift test`, macOS); SvotaoTests and SvotaoUITests on the iPhone Air iOS 27 simulator (`xcodebuild test`); Jest for the web client and API.

**Target Platform**: Development Mac (macOS host and iOS 27 simulator). No CI.

**Project Type**: Nx monorepo: iOS app with a local Swift package, Angular client, Express/Socket.IO API.

**Performance Goals**: Fast tier < 60 s warm; full tier ≤ 50% of the baseline full run; ≤ 10 launches.

**Constraints**: Zero production behavior change (FR-021); the only allowed source edits are UI test fixtures under `Svotao/Resources/UITestFixtures/`, `-uiTesting`-only code in `Svotao/App/AssistantUITestSupport.swift`, and the minimal change needed to move a check from a UI test to the shared-logic tests. No code comments anywhere. Live tests never run during this work. Coverage drop ≤ 10 points.

**Scale/Scope**: About 8,000 lines in 62 Kit test files, 12 app test files, 6 UI test files, 3 client and 1 API spec files; 14 UI assistant fixtures; Kit fixtures about 356 KB.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is the unfilled template: no constitution is ratified. CLAUDE.md rules act as the gates.

| Gate (CLAUDE.md) | Pre-design | Post-design |
|------------------|-----------|-------------|
| No comments in code, in any file type | PASS: docs snippets carry none; existing test comments are deleted when files are touched, after guards are captured (R9) | PASS |
| Implementation delegated to Haiku subagents; research and specs to Sonnet or Opus | PASS: implementation tasks go to Haiku subagents, told the no-comments rule; the research tasks T012 to T014 go to Sonnet | PASS |
| `test-kit` (now `test:fast`) green before any iOS push; app build when app code changed | PASS: the rule is kept and restated with the new command (FR-012) | PASS |
| Never commit `apps/svotao-ios/build-ipa/` | PASS: no task touches it | PASS |
| Real bridge address never in repo, fixtures or docs; live credentials only from env | PASS: fixtures use `https://bridge.example`; live tests stay off | PASS |
| Every iOS push bumps `MARKETING_VERSION` and releases | PASS: applies only if the user agrees to push; test-only changes still follow the rule | PASS |

Result: PASS, no violations.

## Project Structure

### Documentation (this feature)

```text
specs/006-lean-test-suite/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── test-commands.md
│   └── testing-policy-outline.md
├── baseline.md
├── regression-guards.md
└── tasks.md
```

`baseline.md` and `regression-guards.md` are written during implementation; `tasks.md` by `/speckit-tasks`.

### Source Code (repository root)

```text
package.json
CLAUDE.md
docs/testing-policy.md
.specify/templates/tasks-template.md
scripts/
├── test-fast.sh
├── test-full.sh
├── test-inventory.sh
├── kit-coverage.sh
├── fault-check.sh
└── faults/
    ├── faults.tsv
    └── NN-<area>.patch
apps/svotao-ios/
├── project.json
├── Svotao/App/AssistantUITestSupport.swift
├── Svotao/Resources/UITestFixtures/assistant/
├── SvotaoKit/Tests/
│   ├── NutritionCoreTests/
│   ├── FoodLookupTests/
│   ├── LabelParserTests/
│   ├── HabitsTests/
│   ├── PortabilityTests/
│   ├── MealAssistantTests/
│   └── Fixtures/
├── SvotaoTests/
└── SvotaoUITests/
    ├── AddFlowUITests.swift
    ├── LabelScanFlowTests.swift
    ├── DiaryRedesignUITests.swift
    ├── ClaudeAssistantUITests.swift
    ├── ReviewToolsUITests.swift
    └── ScreenshotTourUITests.swift
```

**Structure Decision**: No new targets or packages. Scripts live in the existing `scripts/` folder beside `ios-release.sh`. `package.json` gains `test:fast` and `test:full`; `apps/svotao-ios/project.json` `test` calls `scripts/test-full.sh`. `ReviewToolsUITests.swift` is new (the 3 gated diary tools, merged to 2); deleted: `SvotaoUITests/SmokeUITests.swift` (T041), `SvotaoTests/SmokeTests.swift`, `MonogramTests.swift` and `FoodCategoryIconTests.swift`. `AssistantUITestSupport.swift` changes only if a combined fixture cannot serve two scenarios (R7). Web specs are unchanged (FR-022). Production sources under `SvotaoKit/Sources` and `Svotao/` are not edited, except the allowed paths of FR-021: `Svotao/Resources/UITestFixtures/`, `Svotao/App/AssistantUITestSupport.swift` (active only with `-uiTesting`) and the minimal change needed to move a check from a UI test to the shared-logic tests.

## Per-area targets

| Area | Before | After |
|------|-------:|------:|
| MealAssistantTests | 292 | 95 |
| FoodLookupTests | 109 | 41 |
| NutritionCoreTests | 103 | 28 |
| LabelParserTests | 23 | 8 |
| PortabilityTests | 21 | 8 |
| HabitsTests | 15 | 5 |
| SvotaoTests | 76 | 35 |
| SvotaoUITests (9 full-tier flows, 2 ReviewTools opt-in, 1 ScreenshotTour opt-in) | 26 | 12 |
| Jest client + API | 17 | 17 |
| **Total** | **682** | **249** |

Launches in the full tier: AddFlow 1, LabelScan 1, Diary 3, ClaudeAssistant 4 = 9. Kit total 185; overall 185 + 35 + 12 + 17 = 249 (about 63% fewer than 682). Per-area numbers are targets and guidance; the hard gate is a total of ≤ 270.

## Execution order

Implementation, including the documentation edits, is delegated to **Haiku** subagents (`model: "haiku"`), each told the no-comments rule; the guard-ledger research (T012 to T014) goes to a **Sonnet** subagent. Between steps only the affected area's targeted run is used (`research.md` R6); the full tier runs once, in the final gate.

1. **Prerequisite**: spec 005 committed by the user before `/speckit-implement`; tree clean under `apps/svotao-ios`.
2. **Baseline**: write `test-inventory.sh` and `kit-coverage.sh`; record inventory, coverage, fast and full durations and launches in `baseline.md`; write the fault patches and `fault-check.sh` and confirm every fault is caught on the baseline; build `regression-guards.md`.
3. **Tier infrastructure**: `test-fast.sh`, `test-full.sh` (simulator check), `package.json` scripts, `project.json` `test`; gate `LibrarySearchPerformanceTests` with `PERF_TESTS`; move diary tools to `ReviewToolsUITests`. Check: `bun run test:fast`; targeted `-only-testing:SvotaoUITests/ReviewToolsUITests` shows skips.
4. **Kit pruning, one target per step**: NutritionCore, LabelParser, Habits, Portability, FoodLookup, MealAssistant (split by suite: answers and payload, engine, the rest). Each step: update the guard ledger, consolidate, delete orphan fixtures and helpers, run `swift test --filter <Target>`, then `scripts/fault-check.sh` for that area's ids.
5. **App test consolidation**: SvotaoTests per file; check with `scripts/test-full.sh -only-testing:SvotaoTests/<Suite>`.
6. **UI consolidation**: AddFlow, Diary, ClaudeAssistant flows and combined fixtures; check each with `-only-testing:SvotaoUITests/<Class>/<test>`.
7. **Policy and docs**: `docs/testing-policy.md`, CLAUDE.md Testing section and command updates, tasks template test-run notes.
8. **Final gate**: quickstart Q2 to Q11: inventory, fast timing, one full tier, fault check, coverage, three runs of each tier, `baseline.md` "after" block. Any push and release follow the CLAUDE.md standing rule through a dedicated Haiku subagent, only with the user's agreement.

## Complexity Tracking

No violations to justify.
