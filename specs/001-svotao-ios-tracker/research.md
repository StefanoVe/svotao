# Research: Svotao iOS calorie tracker

**Feature**: [spec.md](./spec.md) | **Plan**: [plan.md](./plan.md) | **Date**: 2026-12-16

Each entry gives the decision, the reason and the alternatives considered. Items marked **verify** rely on APIs or values that were not confirmed from primary sources while planning. They must be checked against the iOS 27 SDK or a live response before or during implementation.

## R1. Language, UI and minimum OS

- **Decision**: Swift 6 (strict concurrency), SwiftUI, iOS 27 deployment target, iPhone only, built with Xcode 27.2 (the version installed on the development Mac).
- **Rationale**: The spec fixes one device, an iPhone Air on iOS 27 (Clarifications, Q5). Targeting only the latest OS removes availability checks and lets us use every framework below without fallbacks.
- **Alternatives**: UIKit. It would mean more code for the same screens, and SwiftUI covers everything needed. A cross-platform stack such as Flutter or React Native was also rejected: it would make it harder to reach Vision, Foundation Models, HealthKit and App Intents, which are the core of the app.
- **Verify**: Any API introduced in iOS 27 itself, which is past the planning knowledge. The plan relies only on APIs that existed in iOS 26.

## R2. Local persistence and backup (FR-027, FR-029a)

- **Decision**: SwiftData, with the store in the App Group container (`group.<bundle-prefix>.svotao`), so the widget and App Intents can read it. The store is not excluded from backup: no `isExcludedFromBackup` flag, and no Caches or tmp location.
- **Rationale**: SwiftData is the native local store and works with SwiftUI. FR-029a needs the data in the device backup, and files in Application Support and in App Group containers are backed up by default.
- **Alternatives**: Core Data, which is more boilerplate for the same result. GRDB/SQLite, which gives more control but is an extra dependency. CloudKit sync, which is excluded by the spec ("No sync").
- **Verify**: That App Group containers are included in iCloud and computer backups on iOS 27. Quickstart Q7 checks this with a real backup and restore.

## R3. Nutrition label reading (FR-006, FR-007, FR-008, SC-001)

- **Decision**: Two stages.
  1. **OCR on the device** with Vision: the document-recognition request (table-aware, iOS 26+), falling back to plain text recognition with line bounding boxes. Recognition languages are `it-IT` and `en-US`. Capture uses the camera (VisionKit live scanner) or a photo from the library.
  2. **A rule-based parser** written as a pure Swift module (`LabelParser`) that takes OCR lines and boxes and returns `ParsedLabel`. It:
     - matches nutrient names through an IT/EN synonym table (e.g. "grassi", "di cui acidi grassi saturi", "carboidrati", "di cui zuccheri", "fibre", "proteine", "sale");
     - detects the columns (per 100 g / per serving) from the header row;
     - normalises numbers (decimal commas, "<0,5 g", "tracce");
     - derives kcal from kJ (÷ 4.184) when kcal is missing;
     - checks consistency: computed energy = 4·carbs + 4·protein + 9·fat + 2·fibre, flagged when it deviates by more than 15% (US1 scenario 3).
- **Rationale**: FR-007 requires that label scanning works without network and without any AI model. A deterministic parser can be unit-tested against fixtures (SC-001), and EU labels follow a fixed format (Reg. 1169/2011).
- **Alternatives**: Asking the on-device LLM to read the OCR text. It is not deterministic, it is not available on every device, and it can invent numbers. The LLM may later be used only as an optional "fix the layout" helper on a parser failure, never to produce values on its own.
- **Verify**: The exact Swift API names of the document-recognition request and its table output on iOS 27.
- **Test corpus**: `Tests/Fixtures/labels/`, with at least 50 real label photos (Italian and European products), each paired with its OCR JSON dump and the expected values. Parser tests run on the OCR JSON, so `swift test` is fast. An on-device test pass runs on the photos.

## R4. Barcode scanning (FR-011)

- **Decision**: The VisionKit live scanner (`DataScannerViewController`) with EAN-13, EAN-8, UPC-A, UPC-E and ITF-14 symbologies, wrapped for SwiftUI. The same scanner handles text for the label flow.
- **Rationale**: It is built in, works without network, and needs no custom AVFoundation pipeline.
- **Alternatives**: An AVFoundation metadata output, which is more code and is only needed if VisionKit misbehaves.

## R5. Food lookup: Open Food Facts (FR-010, FR-010a, FR-013, SC-007, SC-009)

Sources: the OFF API docs and API cheatsheet (openfoodfacts.github.io/openfoodfacts-server/api/), and the search-a-licious OpenAPI document (search.openfoodfacts.org/openapi.json), read 2026-12-16.

- **Barcode lookup decision**: OFF **API v3** product endpoint, `GET https://world.openfoodfacts.org/api/v3.6/product/{barcode}`, asking only for the needed fields. v2 is documented as deprecated.
  - **Verify**: the not-found shape. Only the found shape (`status`, `status_verbose`) is documented. The client treats "no `product` object", or a status other than found, as not-found.
  - **Verify**: the nutriment keys other than `energy-kcal_100g`, `carbohydrates_100g` and `sugars_100g`, which are the only ones confirmed. The others expected are `proteins_100g`, `fat_100g`, `saturated-fat_100g`, `fiber_100g`, `salt_100g`, `energy-kj_100g`, `serving_quantity` and `serving_size`.
  - Both are checked against staging in quickstart Q3.
- **Observed on 2026-12-16** (T038, recorded fixtures):
  - v3.6 product responses carry an empty flat `nutriments`. The values are in `nutrition.aggregated_set.nutrients.<key>.value`, so the client requests `nutrition`.
  - Not found = HTTP 404 with `result.id: "product_not_found"` and no `product`.
  - Staging timed out from this network, so the fixtures come from production (read-only).
  - search-a-licious rejects the `countries_tags` filter (HTTP 400), so search sends the free text with `langs=it,en` only.
  - See [contracts/off-client.md](./contracts/off-client.md).
- **Text search decision**: **search-a-licious**, `GET https://search.openfoodfacts.org/search`.
  - Parameters: `q` (Lucene syntax; free words are full-text; filtered with `countries_tags:"en:italy"`), `langs=it,en`, `page_size=20`, `page`, `fields=...`.
  - The response has `hits[]`, `count`, `page`, `page_count`.
  - **Verify** the `countries_tags` filter, which the spec's example does not show.
  - The OFF API v2 has no full-text search. The legacy `cgi/search.pl` is kept only as a fallback.
- **Rate limits** (OFF docs): 15 product reads per minute and 10 searches per minute. From a mobile app they apply per user. Search must not be used as search-as-you-type. So:
  - Personal-library results update live as the user types. The online search runs only when the user submits.
  - A client-side token bucket enforces 15/min for products and 10/min for searches. Over the limit, the user sees "riprova tra N secondi".
  - HTTP 429 and 503 are reported, not retried in a loop. There is a 5 s timeout (spec edge case).
- **Identification**: OFF requires a `User-Agent: AppName/Version (ContactEmail)`. The decision is `Svotao/<version> (<project contact>)`, where the contact is a build setting (`OFF_CONTACT`) and never the user's data. This keeps FR-027's "no identifier of the user". **Open item**: which contact to use (a project URL or a dedicated address) is the developer's choice before release. No personal address is written in the repository.
- **Testing**: Use staging `https://world.openfoodfacts.net` (HTTP basic auth `off`/`off`) for all development and tests. Production is used only in release builds.
- **Licensing**:
  - Data is ODbL, and individual contents are DbCL. The app shows "Dati prodotti da Open Food Facts (ODbL)" in About and in each product detail.
  - Product images are CC-BY-SA, and the docs warn they may contain copyrighted elements. **Decision**: images are neither downloaded nor cached.
  - **Verify**: read world.openfoodfacts.org/terms-of-use and the ODbL wiki page before release. The support page with the conditions failed to load during research.
- **Accepted limitation**: Without CREA, generic foods ("mela", "pasta") come only from OFF, where they are weak. Mitigations: a small set of hand-made "base foods" the user can create in the personal library, and the personal library ranked first. A bundled CREA table could come back later if its licence allows it.

## R6. On-device assistant (FR-020, FR-021, FR-022)

- **Decision**: Apple's Foundation Models framework (the on-device system language model):
  - **Availability**: `SystemLanguageModel.default.availability` decides whether the AI entry points are shown (FR-022).
  - **Free-text meals**: guided generation into a `@Generable` type, `MealDraft { items: [ { name, quantity, unit, mealSlot? } ] }`. **The model never produces nutrition values.** Each item is matched against the personal library, then the user can confirm it or look it up in OFF (an explicit action). Vague items get a typical-portion default from the matched food's serving size, marked as an estimate.
  - **Questions about the diary**: a session with tools (Foundation Models tool calling): `DiaryTotalsTool(range, nutrient)`, `WeightTrendTool(range)`, `TopFoodsTool(range)`. The tools run local queries. The model only phrases the answer, and the numbers come from the tools.
- **Rationale**: It runs fully on the device, it is free, it supports structured output and tools, and it is available on the target device. Keeping numbers out of the model avoids invented nutrition values.
- **Alternatives**: A bundled open model (MLX or llama.cpp), which is large and duplicates the system model. Parsing free text with rules only, which is too brittle for natural Italian.
- **Verify**: API changes in iOS 27, Italian language support of the system model, and the context-window limits.

## R7. Health app (FR-032 – FR-035)

- **Decision**: HealthKit.
  - **Read**: `bodyMass` and `activeEnergyBurned` (day sums). Deduplication: a HealthKit weight on a day that already has a Svotao weight is shown once, and the Svotao entry wins.
  - **Write**: each diary entry as an `HKCorrelation` of type `.food`, containing `dietaryEnergyConsumed`, `dietaryProtein`, `dietaryCarbohydrates` and `dietaryFatTotal`. Metadata: `HKMetadataKeySyncIdentifier` = entry UUID, and `HKMetadataKeySyncVersion` incremented on each edit, so a save replaces the old sample. Deleting an entry deletes the correlation by sync identifier.
  - Svotao's own weight entries are also written as `bodyMass` with a sync identifier. Svotao ignores its own samples on read, filtered by source.
- **Rationale**: This follows the standard pattern for nutrition apps. Sync identifiers make edits idempotent (FR-034).
- **Alternatives**: Writing separate quantity samples without a correlation, which loses the grouping of one food.

## R8. Automations (FR-015 – FR-019)

- **Suggestions (FR-015)**: a pure `HabitEngine` in the package. It scores (food or meal-group, meal slot, weekday type, time window) from the last 28 days with exponential recency decay (half-life 7 days). It returns the top 5 for the current slot and is recomputed when the app opens and after each logged entry. Acceptance US4-1 is a unit test on seeded data.
- **Recurring meals and copy (FR-016)**: `RecurringMeal` rules (weekday mask, slot, items). They appear as "da confermare" cards and are never logged automatically.
- **Reminders (FR-017)**: local notifications (UserNotifications).
  - Usual time per slot = median logging time over 28 days, plus 30 minutes.
  - Reminders are scheduled for the next 7 days when the app opens and from a background refresh task.
  - A pending reminder is removed when its meal is logged.
  - At most one reminder per slot per day (US4-2).
- **Target adjustment (FR-018)**: a linear regression of weight over 21 days. If the slope differs from the goal rate by more than 0.15 kg/week for 3 weeks, a proposal card appears. The kcal delta is (slope difference × 7700 / 7), clamped to ±300 kcal and kept at or above the 1,200 kcal floor.
- **Logging from outside the app (FR-019)**: App Intents (`LogWaterIntent`, `LogFoodIntent` with a `FoodEntity` query over favourites and recents, `RepeatMealIntent`, `TodaySummaryIntent`). They are exposed to Shortcuts and Siri through `AppShortcutsProvider`, and interactive WidgetKit widgets (water +250 ml, the top suggestion) run the same intents.

## R9. Targets (FR-002)

- **Decision**:
  - BMR is Mifflin-St Jeor.
  - TDEE = BMR × activity factor (1.2 / 1.375 / 1.55 / 1.725 / 1.9).
  - Goal delta = weekly rate (kg) × 7700 / 7.
  - The result has a floor of 1,200 kcal unless the user overrides it explicitly.
  - Default macros: protein 1.6 g/kg (lose) or 1.2 g/kg (maintain or gain), fat 30% of kcal, and the rest carbs.
  - The user can override everything (FR-002).
- **Rationale**: These are published equations, and the spec names Mifflin-St Jeor.

## R10. Export, import and YAZIO import (FR-028, FR-031)

- **Svotao backup**: a single JSON document with extension `.svotao` (UTType `com.svotao.backup`, conforming to JSON) and a `schemaVersion`. Contract: [contracts/export-format.md](./contracts/export-format.md). Import into a non-empty store merges by UUID and never overwrites (FR-031 logic is reused).
- **YAZIO GDPR import**: **deferred**. The format is unknown until the user receives the file. The contract is a placeholder ([contracts/yazio-import.md](./contracts/yazio-import.md)). The importer is designed as a plugin (`Importer` protocol: `detect(file)`, `preview()`, `commit()`), so the YAZIO mapping can be added without touching anything else.

## R11. Project layout and tooling

- **Decision**: `apps/svotao-ios/` contains:
  - **`SvotaoKit`**, a local Swift package with all pure logic: models' value types, nutrition math, label parser, OFF client, habit engine, import and export. It is tested with `swift test` on macOS and needs no simulator.
  - **An Xcode project generated by XcodeGen** from a checked-in `project.yml`. The `.xcodeproj` is gitignored.
  - The targets are the app, the widget extension, unit tests and UI tests.
  - XcodeGen is installed with Homebrew (not installed yet).
- **Nx**: `apps/svotao-ios/project.json` with `nx:run-commands` targets `generate`, `build`, `test` and `test-kit`, so `npx nx test svotao-ios` works like the other projects. It is not part of `bun run release`.
- **Alternatives**: A hand-made, checked-in `.xcodeproj`, whose diffs cannot be reviewed and which is hard to create from the CLI. Tuist, which is heavier than XcodeGen for one app.
- **Dependencies**: no third-party packages. Everything uses Apple frameworks and Foundation's `URLSession`.

## R12. Localisation (FR-030)

- **Decision**: An Xcode String Catalog (`Localizable.xcstrings`) with `it` (development language) and `en`. Units and dates are formatted with `FormatStyle` and the user's locale.

## Open items (do not block planning)

1. The OFF `User-Agent` contact (R5): the developer must choose it before release.
2. The YAZIO export format (R10): wait for the GDPR file.
3. The **verify** items in R1, R2, R3, R5 and R6: checked in quickstart and in the first tasks.
