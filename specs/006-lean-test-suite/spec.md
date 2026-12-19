# Feature Specification: Lean Test Suite

**Feature Branch**: `006-lean-test-suite`
**Created**: 2026-12-19
**Status**: Draft
**Input**: User description: "snellimento della test suite per avere meno tests e meno frequentemente il bisogno di lanciarli ma mantenendo un livello significativo di testing"

## Baseline Context

The repository holds about 680 automated test cases (682 measured). The shared-logic package has 563 tests in about 62 files (about 8,000 lines); roughly half (292 tests, 4,083 lines) sit in the meal-assistant area alone. Food lookup has 109 tests, nutrition core 103, portability 21, label parser 23, habits 15. The app unit tests that need the simulator are 76 tests in 12 files, including one ungated performance test and a 4-line smoke test. The UI flow tests are 26 tests in 6 files; the number of app launches today is higher than 26 because several tests launch the app more than once (the exact count is recorded in baseline.md by the baseline task), and a previous diary suite of 38 UI tests took about 10 minutes and was rerun after every implementation step. The web P2P app has only 17 tests (client 12, API 5). Live network tests are already opt-in.

Many tests are one-case-per-function tests that are really tables of inputs, some are trivial (icons, monograms, plain data round trips), some UI tests re-check logic already covered by shared-logic tests, and several food lookup and assistant tests overlap. Today the full shared-logic run is required before every iOS push, and every iOS push also triggers a release. Spec task lists schedule full runs between steps, and the simulator app and UI run, meant for the polish phase only, is also run often in practice. No CI runs tests, and there are no tiers or affected-only guidance.

## Clarifications

### Session 2026-12-19

- Q: How many fewer tests should the slimmed suite have (a table-driven test counts as one)? → A: 60% fewer, at most about 270 (≤ 270).
- Q: How many times may the UI tests launch the app in total? → A: At most 10, about one flow test per main user story per UI area.
- Q: How long may the fast tier take on the development Mac? → A: Under 60 seconds with a warm build (already compiled, only changed files rebuilt).
- Q: How much may line and branch coverage of the shared logic drop after the cut? → A: At most 10 percentage points; the fault-injection check is the main safety proof.
- Q: When must the full tier (simulator app tests plus UI flows) run? → A: Only at a feature's final gate; ordinary pushes and releases need only the fast tier plus an app build.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Prune and consolidate redundant tests (Priority: P1)

As the maintainer, I want a suite with far fewer tests that still guards every user-facing behavior, so that running it is quick and its failures are meaningful rather than noise.

**Why this priority**: The test count is the root cause of slow runs and frequent complaints. Cutting it is the largest and most direct gain, and all other stories depend on a smaller suite.

**Independent Test**: Compare the test inventory before and after: counts, files, lines and app launches meet the targets, every user-facing behavior and every fixed bug that has a regression test still has at least one test, and the whole suite passes.

**Acceptance Scenarios**:

1. **Given** several single-case tests that differ only by input and expected output, **When** the suite is consolidated, **Then** they become one table-driven test that reports which input failed when a row fails.
2. **Given** trivial tests that only check static data shapes, icons, monograms or plain round trips, **When** the suite is consolidated, **Then** they are removed and no user-facing behavior loses its only guard.
3. **Given** a UI flow test that re-checks calculations already covered by shared-logic tests, **When** the suite is consolidated, **Then** the calculation check lives only in the shared-logic tests and the UI test checks only the flow.
4. **Given** overlapping tests in food lookup and in the assistant area (engine, answers, payload, corpus), **When** the suite is consolidated, **Then** each behavior is asserted in one place only.
5. **Given** the diary, Claude assistant, add flow and label scan UI areas, **When** the consolidation is done, **Then** each area has at most one flow test per user story (stories may share one flow when they share a launch) and the total number of app launches is 10 or fewer.

---

### User Story 2 - Tiered test runs (Priority: P1)

As the maintainer, I want tests split into a fast tier, a full tier and opt-in tiers, so that a routine push only needs a quick run and slow runs happen only when they add value.

**Why this priority**: Even a smaller suite wastes time if everything is run every time. Tiers cut run frequency, which is the second half of the request.

**Independent Test**: Run each tier on its own on the development machine, measure its duration, and check that the opt-in tiers do nothing unless explicitly switched on while still building in the normal run.

**Acceptance Scenarios**:

1. **Given** a routine push of iOS changes, **When** the maintainer runs the fast tier (shared-logic tests plus web app tests), **Then** it completes in under 60 seconds with a warm build and, together with an app build when app code changed, is the only check required before the push and its release.
2. **Given** the final gate of a feature, **When** the full tier (simulator app tests plus UI flows) is run, **Then** it passes and takes at least 50% less time than the current full run.
3. **Given** live network tests, the performance test and the screenshot and review tools, **When** the fast or full tier runs, **Then** none of them executes unless explicitly switched on.
4. **Given** the previously ungated performance test, **When** the tiers are defined, **Then** it belongs to the opt-in tier.

---

### User Story 3 - Targeted runs during development (Priority: P2)

As the maintainer or an AI agent implementing a feature, I want a documented way to run only the tests for the area I am changing, so that I get quick feedback between steps without running everything.

**Why this priority**: Between-step full runs were the main source of wasted time. It builds on the tier definition in Story 2.

**Independent Test**: For each test area, follow the documented instructions and confirm that only that area's tests run and finish quickly; check that the project instructions and the task template tell agents to run affected tests between steps and the full tier only at the end.

**Acceptance Scenarios**:

1. **Given** a change confined to one test area, **When** the documented targeted run is used, **Then** only that area's tests execute.
2. **Given** a feature task list produced from the template, **When** it schedules test runs, **Then** it schedules targeted runs between steps and one full-tier run at the final gate.
3. **Given** a change that touches both shared logic and screens, **When** the targeted runs are used, **Then** the fast tier is run for the logic and the full tier is run once at the end.

---

### User Story 4 - Keeping the suite lean over time (Priority: P3)

As the maintainer, I want a written testing policy and a measurable budget, so that future features do not regrow the suite.

**Why this priority**: It protects the gains but delivers nothing until the first three stories are done.

**Independent Test**: Read the policy and the project instructions; check that the policy is referenced from them and that a new feature's test additions can be compared against the budget.

**Acceptance Scenarios**:

1. **Given** a new feature, **When** its tests are planned, **Then** the policy tells what deserves a test, requires at most one UI flow test per user story (stories may share one flow when they share a launch), prefers table-driven tests, forbids tests of trivial data shapes and requires live and tool tests to be opt-in.
2. **Given** the project instructions, **When** an agent starts work on tests, **Then** they point to the policy and to the tier and targeted-run guidance.

---

### User Story 5 - Prove the safety net holds (Priority: P1)

As the maintainer, I want evidence that the slimmed suite still catches real faults, so that I can trust it despite being smaller.

**Why this priority**: Without proof, fewer tests could silently mean less safety, which would defeat the "meaningful level of testing" requirement.

**Independent Test**: Introduce deliberate faults in key logic and check the slimmed suite fails for each; compare shared-logic coverage with the baseline; run the suite three times.

**Acceptance Scenarios**:

1. **Given** a sample of deliberately introduced faults in nutrition totals, portion resolution, barcode and search merge, backup import and export, and assistant answer parsing, **When** the slimmed suite is run against each, **Then** every fault makes at least one test fail.
2. **Given** coverage measured before the pruning, **When** coverage is measured after it, **Then** line and branch coverage of the shared logic dropped by no more than 10 percentage points.
3. **Given** the slimmed suite, **When** it is run three times in a row, **Then** every run passes with no flaky test.

### Edge Cases

- A test slated for removal is the only guard for a past bug: it must be kept or its check folded into another test.
- In a table-driven test one row fails: the report must still identify the failing input.
- Opt-in tests rot silently: they must still compile or build in the normal run even though they do not execute.
- A fixture is no longer used by any test: it must be removed.
- A small app fix outside any feature changes screens or flows: it ships after the fast tier and an app build only, and the maintainer may still run the full tier by choice.
- The simulator runtime is unavailable: the fast tier must still be fully usable and the full tier must report clearly that it could not run.
- A change touches both shared logic and screens: the targeted guidance must say which runs apply.
- A check moved from a UI test to the shared logic needs a small production change: production behavior must not change.
- UI test fixtures and the code that runs only under the `-uiTesting` launch argument may be edited to support the consolidated flows: they are test support, not production behavior (FR-021).
- A new UI flow would push the suite past the cap of 10 launches: the cap wins, and the new flow must replace or merge an existing flow in the same change (FR-016).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The suite MUST reduce the total number of test cases by at least 60% compared with the baseline (about 680 down to ≤ 270). A table-driven test counts as one test case, whatever its number of rows.
- **FR-002**: The suite MUST reduce shared-logic test code by at least 30% in lines.
- **FR-003**: Tests that differ only by input and expected output MUST be merged into table-driven tests that identify the failing input on failure.
- **FR-004**: Trivial tests of static data shapes, icons, monograms and plain data round trips MUST be removed.
- **FR-005**: Behavior MUST be asserted in one test layer only; checks of logic MUST live in the shared-logic tests and not be repeated in UI tests.
- **FR-006**: Each user-facing behavior and each previously fixed bug with a regression test MUST keep at least one test.
- **FR-007**: UI tests MUST have one UI flow test per user story of a UI area (stories may share one flow when they share a launch) and cause at most 10 app launches in total (see FR-016 for the precedence of this cap).
- **FR-008**: The suite MUST define a fast tier made of the shared-logic tests and the web app tests, which MUST complete in under 60 seconds on the development machine with a warm build (already compiled, only changed files rebuilt).
- **FR-009**: The suite MUST define a full tier made of the simulator app tests and the UI flow tests, required only at the final gate of a feature; ordinary pushes and releases MUST NOT require it (see FR-012).
- **FR-010**: The suite MUST define opt-in tiers for live network tests, performance tests and screenshot or review tools; they MUST NOT run unless explicitly switched on and MUST still build in the normal run.
- **FR-011**: The previously ungated performance test MUST be moved to the opt-in tier.
- **FR-012**: A push and its release MUST require only the fast tier, plus an app build when app code changed (see FR-009).
- **FR-013**: For each test area there MUST be a documented way to run only that area's tests.
- **FR-014**: The project instructions and the spec task template MUST direct agents to run only affected tests between steps and the full tier once at the end.
- **FR-015**: A written testing policy MUST state what deserves a test, one flow test per story, preference for table-driven tests, no tests of trivial data shapes, and opt-in live and tool tests, and the project instructions MUST reference it.
- **FR-016**: The policy MUST include a budget that limits a new feature to at most one UI flow test per user story (one canonical unit as in FR-007: stories may share one flow when they share a launch). The suite-wide cap of 10 launches takes precedence: a new flow that would exceed it MUST replace or merge an existing flow in the same change.
- **FR-017**: Before removal, a coverage baseline MUST be recorded, and after pruning, line and branch (or region, when branch data is unavailable) coverage of the shared logic MUST NOT drop by more than 10 percentage points.
- **FR-018**: A fault-injection check MUST be run on a sample covering nutrition totals, portion resolution, barcode and search merge, backup import and export, and assistant answer parsing, and the slimmed suite MUST fail on every injected fault.
- **FR-019**: Fixtures and helpers no longer used by any test MUST be removed.
- **FR-020**: All remaining tests MUST pass, with no flaky test across 3 consecutive runs.
- **FR-021**: Production behavior MUST NOT change. Production sources MUST NOT be edited, except (a) the minimal change needed to move a check from a UI test to the shared-logic tests and (b) UI-test-only support: UI test fixtures under `Svotao/Resources/UITestFixtures/` and code that runs only under the `-uiTesting` launch argument (`AssistantUITestSupport.swift`).
- **FR-022**: The web P2P app tests MUST be kept unchanged and included in the fast tier.
- **FR-023**: When the simulator runtime is unavailable, the full tier MUST report that clearly without affecting the fast tier.

### Key Entities

- **Test tier**: A named group of tests (fast, full, opt-in) with a purpose, a time budget and a rule for when it must be run.
- **Test area**: A functional slice of the product (for example nutrition, food lookup, assistant, diary UI) with its own targeted run.
- **Testing policy**: The written rules and budget that decide what gets a test and how many.
- **Coverage baseline**: The recorded pre-pruning measurements (test counts, lines, coverage, durations, launches) used for comparison.
- **Regression guard**: A test that protects a user-facing behavior or a past bug and must survive pruning.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- [X] **SC-001**: Total test cases are at most 40% of the baseline (≤ 270), counting each table-driven test once.
- [X] **SC-002**: Shared-logic test code is at least 30% shorter in lines than the baseline.
- [X] **SC-003**: Total app launches by UI tests are 10 or fewer, down from the baseline launch count recorded in baseline.md.
- [X] **SC-004**: The fast tier completes in under 60 seconds with a warm build.
- [ ] **SC-005**: The full tier takes at least 50% less time than the current full run.
- [ ] **SC-006**: During development a feature runs the full tier only at its final gate (the final-gate flake check of SC-009 and the baseline measurement excluded), instead of after every implementation step.
- [X] **SC-007**: 100% of the sampled injected faults are caught by the slimmed suite.
- [X] **SC-008**: Shared-logic line and branch (or region, when branch data is unavailable) coverage drop by at most 10 percentage points.
- [ ] **SC-009**: Three consecutive runs of every tier pass with zero flaky tests.
- [X] **SC-010**: Zero production behavior changes.
- [X] **SC-011**: Every test area has a documented targeted run, and the testing policy is referenced from the project instructions.

## Assumptions

- The user is the single maintainer, working together with AI agents that implement features.
- The web P2P app is small (17 tests) and is kept as is.
- Live network tests keep their current behavior and opt-in switches.
- Out of scope: adding continuous integration, rewriting production code beyond the minimal change needed to move a check from UI to logic tests, and changing what the live tests do.
- The measurements are taken on the maintainer's development Mac, with the baseline counts and durations as of 2026-12-19.
- When the coverage tool reports no branch data for Swift, region coverage is used as the branch measure and this is recorded in baseline.md.
- A test is a regression guard if it covers a user-facing behavior or a bug that was fixed and recorded in specs or history.
