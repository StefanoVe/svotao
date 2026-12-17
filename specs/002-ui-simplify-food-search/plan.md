# Implementation Plan: A simpler, search-first Svotao — whole-app UI overhaul and seamless food search

**Branch**: `001-svotao-ios-tracker` (no branch hook ran; no branch was created) | **Date**: 2026-12-16 | **Spec**: [spec.md](./spec.md) | **Audit**: [audit.md](./audit.md)

**Input**: Feature specification from `specs/002-ui-simplify-food-search/spec.md`

## Summary

Rework the Svotao iOS app around its main task, logging food, and fix every finding of the whole-app HIG audit (A-01 … A-24):

- **Search**: one merged search that queries the personal library as you type, YAZIO after a short pause and Open Food Facts after a 1 s pause. Results come back as one deduplicated, ranked list with automatic paging.
- **Logging**: one logging screen for every source.
- **Navigation**: three tabs, and Add opened from "+" buttons.
- **Diary**: a calm diary with a day header of activity-style rings, menus and undo instead of action rows and alerts.
- **Copy and symbols**: icon-first actions and short copy across every screen.
- **Language**: a complete English localisation.

The technical approach:
- the search engine and the YAZIO client are pure SvotaoKit code with fixture tests;
- the stored model changes are additive, so migration is lightweight;
- the UI is rebuilt screen by screen on shared building blocks: `SvotaoAction`, `AdaptiveLabelStyle`, `InlineFeedback`, `UndoBanner` and `DayRings`.

## Technical Context

**Language/Version**: Swift 6 (strict concurrency), Xcode 27

**Primary Dependencies**: Apple frameworks only, as in 001: SwiftUI, SwiftData, Swift Charts, Observation, URLSession, Network, HealthKit, App Intents, WidgetKit. No third-party packages.

**Storage**: the SwiftData store from 001, with additive fields on `Food` (data-model.md); the YAZIO toggle in App Group `UserDefaults`.

**Testing**:
- Swift Testing in `SvotaoKit`: merged search with a test clock, the YAZIO client against captured fixtures, and the backup round trip.
- Swift Testing and XCUITest in the app: the Add flow, the diary, and an English-language launch.
- Live tests opt-in with `YAZIO_LIVE_TESTS=1` / `OFF_LIVE_TESTS=1`.

**Target Platform**: iOS 27+, iPhone only; the reference device is an iPhone Air.

**Project Type**: mobile app (`apps/svotao-ios`), with the logic in the local package `SvotaoKit`.

**Performance Goals**:
- Library results in under 0.5 s with 3k foods and 20k entries (SC-004, research R4).
- Online results in under 3 s at p90.
- The diary scrolls at 60 fps with rings animating only on change.

**Constraints**:
- OFF: at most 10 searches/min and no per-keystroke search, so OFF is triggered by a 1 s pause (R1).
- YAZIO:
  - only `query`, a constant `sex`, `countries` and `locales` are sent;
  - no headers that imitate the YAZIO app;
  - a client limit of 30 requests/min (R2).
- Local-first and no analytics (001).
- Lightweight store migration only (R5).
- Backup `schemaVersion` stays 1.

**Scale/Scope**:
- 27 screens in the inventory (FR-031) and 24 audit findings.
- 6 user stories.
- 2 new SvotaoKit components (`MergedSearch`, `YazioClient`) and 4 shared UI components.

All unknowns are resolved in [research.md](./research.md). The YAZIO endpoints, the barcode procedure, the required `sex` parameter and the nutrient keys were verified with live requests on 2026-12-16 (`contracts/yazio-fixtures/`). The remaining **verify** items run on the simulator: Q4 (library speed), Q7 (Dynamic Type and VoiceOver) and Q8 (migration).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is still the unfilled template, so there are no ratified principles and no gates. **Result: PASS (not applicable)**, both before Phase 0 and after Phase 1.

The design keeps the spec's own constraints:
- local-first;
- only the search text, a product id or a barcode, the locale and one fixed constant leave the device (FR-010, SC-010);
- OFF's terms are respected through pause-triggered search (R1);
- the YAZIO source is on by default but can be turned off (FR-012a);
- every audit finding is tracked to a fix (ui-flows.md › Audit map).

**Post-design re-check**: PASS. The new behaviours that depart from 001 are listed below.

| Departure from 001 | Where it is decided |
|---|---|
| OFF queried automatically after a pause instead of on submit | research R1, confirmed by the user |
| A second online source (YAZIO) | spec clarifications |
| A fixed `sex=male` value sent to YAZIO | research R2: it is required by the API and is not user data. Spec FR-010 is updated to allow fixed constants |

## Project Structure

### Documentation (this feature)

```text
specs/002-ui-simplify-food-search/
├── spec.md
├── audit.md                 # whole-app HIG audit (input) + re-audit (output of the last phase)
├── plan.md                  # this file
├── research.md              # R1–R12
├── data-model.md
├── quickstart.md            # Q1–Q10
├── contracts/
│   ├── merged-search.md
│   ├── yazio-client.md
│   ├── yazio-fixtures/      # live responses captured 2026-12-16
│   ├── symbols.md
│   ├── ui-flows.md
│   └── export-format-amendment.md
├── checklists/requirements.md
└── tasks.md                 # /speckit-tasks
```

### Source Code (repository root)

```text
apps/svotao-ios/
├── project.yml                              # knownRegions [it, en]; string-catalogue build settings (R7)
├── project.json                             # + check-l10n target
├── scripts/check-localizations.sh           # new (R7)
├── SvotaoKit/
│   ├── Sources/FoodLookup/
│   │   ├── OFFClient.swift / OFFModels.swift  # RemoteProduct gains source + sourceProductId
│   │   ├── YazioClient.swift                  # new (contracts/yazio-client.md)
│   │   ├── YazioModels.swift                  # new
│   │   ├── MergedSearch.swift                 # new (contracts/merged-search.md)
│   │   ├── SearchRanking.swift                # new: dedup keys, folding, ranking
│   │   └── BarcodeLookup.swift                # new: OFF + YAZIO merge (FR-012d)
│   ├── Sources/Portability/SvotaoBackup.swift # food DTO: 4 optional fields
│   └── Tests/
│       ├── FoodLookupTests/{MergedSearchTests,YazioClientTests,BarcodeLookupTests,YazioLiveTests}.swift
│       ├── Fixtures/yazio-api/              # copied from contracts/yazio-fixtures
│       └── PortabilityTests/ExportRoundTripTests.swift  # + 002 cases
├── Svotao/
│   ├── App/Dependencies.swift               # providers, YAZIO toggle, MergedSearch factory
│   ├── Persistence/Models/Models.swift      # FoodSource.yazio, Food fields
│   ├── Persistence/Repositories/Repositories.swift    # predicate search, lastUsedAt, undo re-insert
│   ├── DesignSystem/                        # new folder
│   │   ├── SvotaoAction.swift               # contracts/symbols.md
│   │   ├── AdaptiveLabelStyle.swift
│   │   ├── InlineFeedback.swift
│   │   ├── UndoBanner.swift
│   │   ├── DayRings.swift
│   │   └── Colors.xcassets                  # ring colours, warning role
│   ├── Features/Diary/                      # RootView (3 tabs), DiaryDayView, DiaryComponents, CopyMealView rebuilt
│   ├── Features/FoodSearch/                 # AddFoodSheet, SearchResultsList, LogFoodScreen (replace AddEntrySheet, FoodSearchView, RemoteProductView, LogFoodView)
│   ├── Features/…                           # copy, icon and feedback pass on every other screen
│   ├── Features/Settings/                   # YAZIO toggle, about text, BackupMapper fields
│   └── Resources/{Localizable,AppShortcuts}.xcstrings
├── SvotaoWidgets/Localizable.xcstrings       # new
├── SvotaoTests/                              # MergedSearch wiring, undo + Health
└── SvotaoUITests/                            # AddFlowUITests, DiaryUITests, EnglishLaunchUITests
```

**Structure Decision**: keep 001's layout. All network and merging logic goes into SvotaoKit `FoodLookup`, so it is tested on the macOS host. A new `Svotao/DesignSystem/` folder holds the shared UI components that make FR-013 … FR-018 and FR-032 … FR-035 consistent by construction. The old Add and search views are replaced, not patched.

## Phasing (input for /speckit-tasks)

Each phase leaves the app buildable and testable.

1. **Foundation**:
   - YAZIO client with fixtures;
   - `RemoteProduct.source`;
   - `MergedSearch`, ranking and dedup;
   - `BarcodeLookup`;
   - their tests. All in SvotaoKit; no UI change. → Q1
2. **Model and data**:
   - `FoodSource.yazio` and the new `Food` fields;
   - `lastUsedAt` backfill;
   - predicate-based library search;
   - backup DTO and `BackupMapper`;
   - the YAZIO setting. → Q1, Q4, Q8
3. **Design system**: `SvotaoAction` (symbols.md), `AdaptiveLabelStyle`, `InlineFeedback`, `UndoBanner`, `DayRings`, colour assets. → previews
4. **User Stories 1 and 2: Add and log**:
   - three tabs;
   - `AddFoodSheet` with focused merged search and toolbar actions;
   - `LogFoodScreen` for every source;
   - barcode flow on `BarcodeLookup`;
   - remove the old views;
   - debug "Simula codice". → Q3, Q5
5. **User Story 3: Diary**:
   - meal headers with "+" and menus;
   - entry menus and swipe actions;
   - undo with the Health rewrite;
   - title, arrows and calendar;
   - suggestions and recurring block;
   - water row;
   - rings header. → Q6
6. **User Story 4: whole-app pass** over the remaining screens in the inventory:
   - symbols;
   - one-line helper text plus info buttons;
   - close vs cancel;
   - inline errors;
   - empty states;
   - charts (A-01, A-18, A-22);
   - about and privacy text;
   - Dynamic Type fixes (A-23). → Q7
7. **User Story 6: English**:
   - `knownRegions`;
   - catalogue extraction and translation for the app, widgets and App Shortcuts;
   - weekday names;
   - interpolated strings;
   - the `check-l10n` target. → Q2, Q7
8. **User Story 5: re-audit and close-out**:
   - simulator screenshots;
   - the `apple-design` re-audit appended to `audit.md`;
   - fix any remaining Critical or High findings;
   - the network check. → Q9, Q10

Phases 1–3 can be done in parallel; 4 needs 1–3; 5 needs 3; 6 and 7 can run alongside 4–5 on different files; 8 is last.

## Complexity Tracking

No constitution violations to justify. One deliberate added complexity:

| Addition | Why needed | Simpler alternative rejected because |
|---|---|---|
| `MergedSearch` engine with per-provider debounce, generations and cooldown | FR-001 … FR-007, and OFF's terms (R1) | keeping the logic in the view: it can't be unit-tested on the host, and the timing rules are exactly what breaks silently |
