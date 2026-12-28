# Implementation Plan: Lock Screen Rings Widget

**Branch**: `007-lockscreen-rings-widget` (no git branch is created; work happens on `main`, as for earlier features) | **Date**: 2026-12-27 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/007-lockscreen-rings-widget/spec.md`

## Summary

Add a third Svotao widget, one lock screen slot with four concentric rings (calories, protein, carbohydrates, fat), and make all Svotao widgets follow the diary promptly and use its calorie budget.

**Technical approach** (see [research.md](./research.md)):

- `DaySnapshot` is built on `DaySummary`, the diary's own calculation (R1).
- The app stores the last measured active energy with its day in the App Group; the widget never queries HealthKit (R2).
- One hook on `ModelContext.didSave`, coalesced and flushed when the app leaves the foreground, reloads the widgets (R3).
- The timeline holds the current entry and one for the next midnight; the periodic reload becomes hourly (R4).
- Ring fractions, geometry, midnight and the day stamp are pure code in NutritionCore (R5).
- 270° arcs with round ends and the calories left in the opening; the excess over target is a rounded groove cut into the arc (R6, R7).
- The placeholder covers unreadable data, no profile and hidden content; empty tracks mean a true zero or no target (R9).
- Tapping opens `svotao://today`, handled in `RootView`, which resets the tabs unless a sheet is open (R10).

## Technical Context

**Language/Version**: Swift 6.0, `SWIFT_STRICT_CONCURRENCY: complete`, Xcode 27.

**Primary Dependencies**: WidgetKit, SwiftUI, AppIntents, SwiftData, HealthKit (app only), local package `SvotaoKit` (NutritionCore, Habits). No new dependency.

**Storage**: Existing SwiftData store in the App Group, unchanged. One new App Group defaults key, `health.activeEnergyReading`.

**Testing**: Swift Testing. Kit tests in the fast tier, two app suites for glue, no new UI test. Visual states are checked by hand ([quickstart.md](./quickstart.md)).

**Target Platform**: iOS 27.0+, iPhone. Installed through SideStore; LiveContainer is not supported for widgets.

**Project Type**: Mobile app with a widget extension and a local Swift package.

**Performance Goals**: Rings current within 5 s of returning to the lock screen (SC-003, SC-004); new day within 15 minutes of midnight (SC-005).

**Constraints**: No comments in code. No data leaves the device. Existing widgets keep their look. At most 270 tests and 10 launches in total.

**Scale/Scope**: 3 user stories, 21 requirements, 9 new source files, about 12 changed files, 5 new tests.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is an unfilled template, so there is no ratified constitution. The rules in `CLAUDE.md` and `docs/testing-policy.md` are used as gates:

| Gate | Status |
|---|---|
| No comments in code | Pass: stated in the contract; must be in every subagent prompt |
| Pure logic in `SvotaoKit` | Pass: `WidgetRings.swift`, `DayTimeline.swift` |
| One layer per behaviour, table-driven tests | Pass: 3 parameterised Kit tests, 2 app tests for glue |
| Budget: 270 tests, 10 launches | Pass: 258 + 5 = 263 tests, 9 launches |
| Privacy: no user data leaves the device | Pass: one local defaults value |
| Code written by Haiku subagents | Applies to implementation |
| Every pushed iOS change bumps `MARKETING_VERSION` and runs `scripts/ios-release.sh` | Applies after the final gate |

Re-check after design: no violations. The App Group risk of research R12 is a release risk, not a rule violation.

## Project Structure

### Documentation (this feature)

```text
specs/007-lockscreen-rings-widget/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── checklists/requirements.md
├── contracts/widget-contract.md
└── tasks.md             (created later by /speckit-tasks)
```

### Source Code (repository root)

```text
apps/svotao-ios/
├── project.yml                                  SvotaoWidgets has no asset catalog
├── SvotaoKit/
│   ├── Sources/NutritionCore/
│   │   ├── WidgetRings.swift                    new: RingFill, RingSlot, WidgetRings
│   │   └── DayTimeline.swift                    new: DayTimeline, ActiveEnergyReading
│   └── Tests/NutritionCoreTests/
│       ├── WidgetRingsTests.swift               new
│       └── DayTimelineTests.swift               new
├── Svotao/
│   ├── Resources/Localizable.xcstrings          new keys: legend of the rings (it, en)
│   ├── App/WidgetRefresher.swift                new: save hook, coalescing, flush
│   ├── App/SvotaoApp.swift                      starts the refresher
│   ├── Persistence/ActiveEnergyStore.swift      new: App Group read and write
│   ├── Persistence/Models/Models.swift          receives TargetSet.targetValues
│   ├── Intents/DaySnapshot.swift                built on DaySummary, hasProfile, active energy
│   ├── Intents/SvotaoLink.swift                 new: svotao://today
│   └── Features/
│       ├── Diary/RootView.swift                 openToday, scene phase, energy refresh
│       ├── Diary/DiaryDayView.swift             re-measures on activation and setting change
│       ├── Diary/DiaryDayContent.swift          loses TargetSet.targetValues
│       ├── Health/ActiveEnergyProvider.swift    unknown versus zero, writes the reading
│       ├── Settings/SettingsView.swift          adds the link to the legend after "Salute"
│       ├── Settings/RingsLegendView.swift       new: legend of the rings (FR-021)
│       └── Settings/EraseAllView.swift          clears the reading, requests a reload
├── SvotaoWidgets/
│   ├── RingsWidget.swift                        new
│   ├── RingsWidgetView.swift                    new: rings, placeholder, spoken label
│   ├── RingArc.swift                            new
│   ├── Localizable.xcstrings                    new: it and en, new widget only
│   ├── SvotaoWidgetsBundle.swift                adds RingsWidget
│   └── WidgetData.swift                         two entries, hourly reload, preview flag
└── SvotaoTests/
    ├── DaySnapshotTests.swift                   new
    └── WidgetRefresherTests.swift               new
```

**Structure Decision**: Decisions live in NutritionCore, data access in the folders both targets already compile (`Persistence`, `Intents`), drawing in the extension, and the reload hook in the app. No new target.

### Order of work

1. NutritionCore types and their tests.
2. `ActiveEnergyStore`, `DaySnapshot`, `targetValues` move, `DaySnapshotTests`. Existing widgets now use the diary's budget.
3. `WidgetData` timeline, `project.yml`, strings, `RingArc`, `RingsWidgetView`, `RingsWidget`, `SvotaoLink` (User Story 1, together with `openToday` in `RootView`).
4. `WidgetRefresher` with its test, `SvotaoApp`, `RootView` scene phase, `ActiveEnergyProvider`, `DiaryDayView`, `EraseAllView` (User Story 2).
5. States, privacy, always-on and VoiceOver checks (User Story 3).
6. Final gate, then version bump and release. Device check D0 can run at any time and should run first; it decides whether research R12's conditional work is needed.

### Test plan

| Test | Where | Rows |
|---|---|---|
| `ringFillFollowsProgress` | `WidgetRingsTests` | zero eaten, no target, 0.1%, 50%, 99.6% that still has 1 left, rounded equal, 100%, 1 over, 130%, 200%, 900% |
| `timelineDatesFollowTheDay` | `DayTimelineTests` | midday, 23:30, 23:59:30, both Rome DST days: next midnight and reload date |
| `activeEnergyCountsOnlyOnItsDay` | `DayTimelineTests` | same day, next day, same instant in another time zone, negative value |
| `snapshotUsesTheDiaryBudget` | `DaySnapshotTests` (in-memory store) | setting on, setting off, Health off, yesterday's reading, no profile, next midnight with a new target |
| `refresherCoalescesAndFlushes` | `WidgetRefresherTests` (injected `reload`) | one test: three requests then resign gives one reload; resign with nothing pending gives none; a request while not active gives one |

## Complexity Tracking

No violations to justify.
