# Implementation Plan: Svotao, a local-first calorie tracker for iPhone

**Branch**: `001-svotao-ios-tracker` (working on `main`) | **Date**: 2026-12-16 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/001-svotao-ios-tracker/spec.md`

## Summary

Svotao is a native iPhone calorie tracker with no Svotao account and no backend.

- **Diary and data**: diary, goals and every user record live on the device in a local store that is included in the device backup.
- **Label scanning**: on-device OCR feeds a deterministic EU-label parser, so it works offline and without AI.
- **Product lookup**: barcode and text search go to the public Open Food Facts service, and every logged product is kept in a personal library that works offline.
- **Automations**: suggestions from habits, recurring meals, adaptive reminders, target adjustment from the weight trend, and Siri, Shortcuts and widgets.
- **On-device assistant**: the system model turns free text into editable meal proposals and answers questions about the diary through local tools. It never produces nutrition values.
- **Health app**: weight and active energy are read from Health, and meal nutrition is written to it.
- **Out of v1**: Claude linking and meal-photo recognition.

## Technical Context

**Language/Version**: Swift 6 (strict concurrency), Xcode 27.2

**Primary Dependencies** (Apple frameworks only, no third-party packages):
- SwiftUI
- SwiftData
- Vision, for OCR and documents
- VisionKit, for the live scanner
- Foundation Models
- HealthKit
- App Intents
- WidgetKit
- UserNotifications
- BackgroundTasks
- Network, for the connectivity check
- URLSession

**Storage**: SwiftData store in the App Group container. It is included in iCloud and computer backups (research R2).

**Testing**:
- Swift Testing for `SvotaoKit` (`swift test`, macOS host).
- Swift Testing and XCUITest for the app on the iPhone Air simulator.
- Fixture corpora for labels and OFF responses.

**Target Platform**: iOS 27+, iPhone only. The reference device is an iPhone Air with Apple Intelligence.

**Project Type**: mobile app (single iOS app plus a widget extension, inside the existing Nx monorepo)

**Performance Goals**:
- Label scan to pre-filled form in under 2 s after capture.
- Personal-library lookup in under 1 s; OFF lookup in under 3 s (SC-007).
- Scrolling the diary at 60 fps or better.
- Cold start to the diary in under 1.5 s.

**Constraints**:
- Fully functional offline, except new product lookups (SC-004).
- Outbound traffic only to OFF, carrying only a barcode or a search text (SC-005).
- OFF limits: 15 product reads/min and 10 searches/min, no search as you type.
- No AI-generated nutrition values (FR-021).

**Scale/Scope**:
- One user.
- Up to about 5 years of diary: roughly 20k entries and 3k foods.
- About 20 screens.
- 6 user stories.
- 1 widget extension.

All unknowns are resolved in [research.md](./research.md). The remaining **verify** items are checks against the SDK or a live API, and they are covered by quickstart Q3 and Q7.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` is still the unfilled template, so there are no ratified principles and no gates. **Result: PASS (not applicable)**, both before Phase 0 and after Phase 1.

The design still follows the spec's own constraints: local-first (FR-027), user confirmation for anything the AI proposes (FR-021), and no third-party data scraping.

## Project Structure

### Documentation (this feature)

```text
specs/001-svotao-ios-tracker/
├── spec.md
├── plan.md              # this file
├── research.md          # Phase 0
├── data-model.md        # Phase 1
├── quickstart.md        # Phase 1
├── contracts/
│   ├── off-client.md
│   ├── export-format.md
│   ├── app-intents.md
│   └── yazio-import.md  # deferred until the GDPR file arrives
├── checklists/requirements.md
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
apps/svotao-ios/
├── project.yml                     # XcodeGen spec (Svotao.xcodeproj is generated and gitignored)
├── project.json                    # Nx run-commands: generate, build, test, test-kit
├── SvotaoKit/                      # local Swift package: pure, platform-light logic
│   ├── Package.swift
│   ├── Sources/
│   │   ├── NutritionCore/          # Nutrients, units, scaling, targets (Mifflin-St Jeor), validation
│   │   ├── LabelParser/            # OCR lines → ParsedLabel (IT/EN synonyms, columns, consistency)
│   │   ├── FoodLookup/             # OFF client, DTOs, token bucket, barcode check digit
│   │   ├── Habits/                 # HabitEngine, reminder-time model, adaptive target proposal
│   │   └── Portability/            # .svotao export/import, Importer protocol (YAZIO later)
│   └── Tests/                      # Swift Testing + Fixtures/{labels,off,backup,yazio}
├── Svotao/                         # app target
│   ├── App/                        # SvotaoApp, ModelContainer (App Group), dependency wiring
│   ├── Persistence/                # SwiftData @Model types mapping to the data model
│   ├── Features/
│   │   ├── Onboarding/  Diary/  Progress/  FoodSearch/
│   │   ├── LabelScan/              # VisionKit scanner + Vision OCR → LabelParser
│   │   ├── BarcodeScan/
│   │   ├── Recipes/  Recurring/  Suggestions/
│   │   ├── Assistant/              # Foundation Models: MealDraft, diary tools
│   │   ├── Health/                 # HealthKit read/write with sync identifiers
│   │   ├── Reminders/              # UserNotifications + BGAppRefreshTask
│   │   └── Settings/               # export/import, erase all, attributions
│   ├── Intents/                    # App Intents, FoodEntity, AppShortcutsProvider
│   └── Resources/                  # Localizable.xcstrings (it, en), assets
├── SvotaoWidgets/                  # WidgetKit extension (Today, Quick log)
├── SvotaoTests/                    # app-level tests (persistence, HealthKit mapping)
└── SvotaoUITests/                  # XCUITest flows for US1–US6
```

**Structure Decision**:
- **Where the app lives**: one iOS app in `apps/svotao-ios/`, next to the existing Nx projects, which are untouched.
- **Why a separate package**: the testable logic goes in the `SvotaoKit` package so `swift test` runs it in seconds without a simulator. The app target keeps only UI and Apple-framework glue.
- **Xcode project**: XcodeGen keeps the project reviewable as text.
- **Nx integration**: an Nx `project.json` with run-commands gives the usual `nx test` and `nx build` entry points. It is not part of `bun run release`.
- **Old client**: `apps/svotao-client` is removed; its deletion is already staged.

## Phasing (input for /speckit-tasks)

1. **Setup**:
   - commit the `svotao-client` removal;
   - create `apps/svotao-ios` (XcodeGen, package, App Group and HealthKit entitlements, Nx project, `.gitignore`);
   - resolve the `OFF_CONTACT` build setting.
2. **Foundation**:
   - data model and SwiftData store;
   - NutritionCore;
   - diary shell.
3. **US1 + US2 (P1)**: label scan and diary with goals and progress. This is the MVP.
4. **US3 (P2)**: OFF client, barcode, search, personal library.
5. **US4 (P2)**: HabitEngine, suggestions, recurring meals, recipes, reminders, adaptive targets, intents and widgets.
6. **US5 (P2)**: on-device assistant.
7. **FR-032–035**: Health integration. It can run in parallel with US4 or US5.
8. **US6 (P3)**: export and import, erase all, backup check. The YAZIO importer stays blocked until the GDPR file arrives.
9. **Polish**: localisation, accessibility, the SC measurements in the quickstart.

## Complexity Tracking

No constitution violations to justify. The extra parts and why they exist:

| Addition | Why it is needed | Simpler alternative rejected because |
|---|---|---|
| Separate `SvotaoKit` package | Tests of the parser, OFF client and habits run without a simulator, and the label corpus is used for SC-001 | One app target: every test would need the simulator, which is slow |
| Widget extension and App Group | FR-019 asks for logging from outside the app | Only Shortcuts without widgets: covers less of the requirement |
| XcodeGen | Lets the project be reviewed as text and generated from the CLI | A hand-made `.xcodeproj`: its diffs can't be reviewed |
