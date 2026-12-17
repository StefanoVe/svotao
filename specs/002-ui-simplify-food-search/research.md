# Research: A simpler, search-first Svotao

**Feature**: `specs/002-ui-simplify-food-search/spec.md` · **Date**: 2026-12-16

Each item: Decision, Rationale, Alternatives. Items marked **verify** are checks done on the simulator or against a live service during implementation (quickstart Q-steps).

---

## R1. Open Food Facts: automatic search without "search as you type"

- **Context**: 001 research records the OFF rules: 10 searches per minute per user, and search "must not be used as search-as-you-type". 001 FR-010 requires following OFF's terms. Spec FR-003 asks for online search with no submit.
- **Decision** (confirmed by the user, 2026-12-16): **pause-triggered**.
  - The library follows every keystroke (no debounce); YAZIO follows typing with a short debounce (300 ms).
  - OFF is queried once per query, automatically, only after typing has paused for **1 s**, from 2 characters, never per keystroke.
  - The in-flight OFF request is cancelled when the query changes.
  - Results are cached per normalised query for the session, so going back to an earlier query costs no request.
  - The existing search `TokenBucket` (10/min) stays. When it is empty, OFF is skipped silently for that query; the user sees only the generic "some online results are missing" note if nothing else arrives.
  - Automatic paging (FR-007) asks OFF for the next page only when the user reaches the end of the list, and counts against the same bucket.
- **Rationale**: one request per settled query is what a submit would cost, without the button. It keeps 001 FR-010 within reach and meets FR-003.
- **Alternatives**: OFF only on Return (strict, but an extra tap, rejected by the user); OFF with the same short debounce as YAZIO (against OFF's stated rule).

## R2. YAZIO client: what to call, what to send

Verified with live requests on 2026-12-16, using public product barcodes and a product name only. Captured responses are in `contracts/yazio-fixtures/`.

- **Search**: `GET https://yzapi.yazio.com/v22/products/search?query=…&sex=…&countries=…&locales=…` returns 200 without a token.
  - `sex` is **required**: without it the API returns 400 "This value should not be blank" (`error-400-missing-sex.json`).
  - `countries` is required (swagger note). `locales` is accepted.
  - There is no page parameter. One call returned 14 to 46 results.
- **Detail**: `GET /products/{product_id}` returns 200 without a token, with `eans`, `servings`, `base_unit` and the full nutrient set.
- **Barcode** (FR-012d): there is no barcode endpoint, but **search accepts an EAN as the query**. For `3017620422003` and `8000500310427`, the top hit (score 110) had a detail whose `eans` contained exactly that code. Procedure:
  1. search with the EAN as `query`;
  2. fetch the detail of the top hits, at most 3, in score order;
  3. accept the first whose `eans` contains the scanned code; otherwise "not found in YAZIO".
- **Decision: what is sent**
  - `query`: the search text, or the EAN.
  - `sex`: a **fixed constant `male`**, never taken from the profile. YAZIO needs a value, and a constant carries no information about the user (FR-010).
  - `countries` and `locales`: from the device region and language (e.g. `IT`, `it_IT`). Fallback `IT` / `it_IT`.
  - No `Authorization`, no `X-Yazio-*` headers, no cookies. User-Agent: `Svotao/<version> (iOS)`, with no contact or device data. The live probes worked without any YAZIO header, so the client does not imitate the YAZIO app.
- **Units**: nutrients are per 1 `base_unit` (per gram or per ml). Values × 100 give per 100 g / 100 ml. `base_unit` `ml` maps to `Basis.per100ml`, `g` to `per100g`; any other value is treated as incomplete.
- **Nutrient keys** (confirmed in `detail-*.json`):

  | Svotao | YAZIO key | Conversion |
  |---|---|---|
  | kcal | `energy.energy` | × 100 (kcal per unit) |
  | kj | — | computed from kcal × 4.184 |
  | fat | `nutrient.fat` | × 100 |
  | saturatedFat | `nutrient.saturated` | × 100 |
  | carbs | `nutrient.carb` | × 100 |
  | sugars | `nutrient.sugar` | × 100 |
  | fiber | `nutrient.dietaryfiber` | × 100 |
  | protein | `nutrient.protein` | × 100 |
  | salt | `nutrient.salt` | × 100 |

  Search hits carry only energy, carbs, fat and protein. That is enough for the list and for logging (the required fields). The detail is fetched when the user opens the result, to fill sugars, saturated fat, fiber and salt before saving.
- **Servings**: `servings[].serving` (e.g. `portion`, `piece`, `teaspoon`) with `amount` in base units. Mapped to `Serving(label:grams:)`, with labels translated from a small table (portion → porzione/portion, piece → pezzo/piece, teaspoon → cucchiaino/teaspoon, tablespoon → cucchiaio/tablespoon, …; unknown keys shown as-is).
- **Errors**: 400 → `decoding` (a contract change); 429 → `rateLimited`; 5xx and timeouts → as OFF. A decoding failure starts the cooldown of R3, so a changed API costs one failed request per cooldown, not one per keystroke (FR-012c).
- **Limits**: YAZIO publishes no limits. The client uses its own `TokenBucket` of 30 requests/min plus the cooldown, so it never floods the service.
- **Alternatives**: copying the YAZIO app's headers (rejected: impersonation, and not needed); sending the user's real sex (rejected: user data, FR-010).

## R3. Merged search engine

- **Decision**: a pure, testable `MergedSearch` in `SvotaoKit/FoodLookup`, with an injectable clock and injectable providers (`SearchProvider` protocol: library, OFF, YAZIO). The view model feeds it the query text and renders its state.
  - **Generations**: every query change bumps a generation counter. Results from older generations are dropped (FR-007).
  - **Timing**: library at once (no network); YAZIO after a 300 ms pause; OFF after a 1 s pause (R1). Each provider has a 5 s timeout.
  - **Dedup** (FR-004): same barcode, or same folded name + same basis + kcal within 3%; the brand is not part of the key because YAZIO producers vary for one product. Survivor: library, OFF, verified YAZIO, best YAZIO score. On the captured "nutella" response this turns 46 hits into 38 rows (`contracts/merged-search.md`).
  - **Ranking** (FR-008): library first (favourites, then last used). Online: exact name match, then prefix match, then contains, then the rest; within each band, complete nutrition first; ties go to OFF, then YAZIO score, then OFF order.
  - **Stability** (FR-003): the list is re-ranked freely until the user scrolls or touches it; after that, rows on screen are frozen and new rows are appended. This keeps FR-008 (one ranking, OFF wins ties) although YAZIO usually answers first.
  - **Cooldown**: a provider that fails (timeout, 5xx, 429, decoding) is skipped for 60 s, or for `Retry-After` when the server sends it.
  - **States**: `idle` (recents), `searching(partial results)`, `results`, `empty`, plus a single `note`: offline, or some sources missing.
- **Rationale**: the behaviour is mostly timing and merging rules, which are easy to get wrong in a view and easy to test in a package.
- **Alternatives**: keeping the logic in `FoodSearchView` (as today), which can't be tested on the macOS host.

## R4. Library search speed (SC-004, 0.5 s)

- **Finding**: `FoodRepository.search` (`Repositories.swift:161-173`) loads every non-archived food, filters in memory, and sorts with `f.entries.map(\.loggedAt).max()` inside the comparator. With 3k foods and 20k entries that is O(n log n × entries) on every keystroke.
- **Decision**:
  - Add a stored `Food.lastUsedAt: Date?`, set by `DiaryRepository.log`/`copy` and backfilled once on first launch after the update.
  - Filter with a `#Predicate` on `name`/`brand` (`localizedStandardContains`), sort by `isFavorite` then `lastUsedAt`, with `fetchLimit` 30.
  - Debounce the library query by 0 ms (direct) but run it off the main actor through a model actor if a measurement over 50 ms per call shows up (**verify** with 3k seeded foods, quickstart Q4).
- **Alternatives**: an in-memory index, which is more code for no proven need.

## R5. Data model change and store migration

- **Finding**: 001 uses no `VersionedSchema`. The store relies on SwiftData's automatic lightweight migration.
- **Decision**: only additive changes, all optional or with defaults, so lightweight migration applies:
  - `FoodSource.yazio` (new case; the raw value is a string, so old rows keep decoding);
  - `Food.secondarySourceRaw: String?`, `Food.sourceProductId: String?`, `Food.sourceFetchedAt: Date?`, `Food.lastUsedAt: Date?`.
  - `offLastFetched` stays as it is, for compatibility with existing stores and backups. New code writes `sourceFetchedAt` and, for OFF, also `offLastFetched`.
  - **verify**: install the 001 build, add data, install the new build over it, and check that every food survives (quickstart Q8).
- **Backup format**: `schemaVersion` stays 1. Per `export-format.md › Versioning`, adding optional fields is not a breaking change. The four new fields are added as optional to the food DTO; older backups import with them empty, and an older app ignores them (and reads an unknown `source` as `manual`). `BackupMapper` and `contracts/export-format.md` are updated (`contracts/export-format-amendment.md`), so 001 SC-006 keeps its full round trip.
- **Alternatives**: a `VersionedSchema` with a migration plan, which is not needed for additive changes.

## R6. Undo, and Health

- **Finding**: `DiaryRepository.delete` deletes and saves at once, then `DiaryEvents.didDelete` removes the Health correlation by sync identifier (001 FR-034).
- **Decision**:
  - Delete at once, as today, and keep an `UndoableAction` snapshot: every field of the entry, including its `id` and `healthKitSyncVersion`.
  - Undo re-inserts the entry with the **same id** and `healthKitSyncVersion + 1`. The normal "entry saved" path rewrites the Health sample.
  - The undo control is visible for at least 5 s. The scene `UndoManager` also registers the action, so shake to undo works while the diary is shown (FR-029).
  - The same applies to recurring meals and recipes; neither has a Health sample.
- **Rationale**: if the app is killed during the undo window, the state is already consistent (deleted in both places). Delaying the Health deletion would leave a window where the two disagree.
- **Alternatives**: a soft delete with a timer, which needs cleanup on launch and touches every query.

## R7. English localisation under XcodeGen

- **Finding**: `project.yml` has `developmentLanguage: it` and no `knownRegions`; `Resources/Localizable.xcstrings` has 1 key and no English (audit A-08). Several strings are built as plain `String`s.
- **Decision**:
  - Add `knownRegions: [it, en]` (and `Base`) in `project.yml`. Turn on `SWIFT_EMIT_LOC_STRINGS` and `LOCALIZATION_PREFERS_STRING_CATALOGS` for the app and widget targets.
  - Populate the catalogues with `xcodebuild -exportLocalizations -exportLanguage en`, which builds and extracts every `LocalizedStringKey`, `String(localized:)` and `LocalizedStringResource`. Translate the generated `en.xcloc`, then `xcodebuild -importLocalizations`, and commit the resulting `.xcstrings`.
  - Catalogues: `Svotao/Resources/Localizable.xcstrings`, a new `SvotaoWidgets/Localizable.xcstrings`, and `Svotao/Resources/AppShortcuts.xcstrings` for the Siri phrases.
  - Replace hand-built strings: weekday names from `Calendar.current.weekdaySymbols` (FR-037), row details with localised interpolation, errors via `String(localized:)`.
  - Add a check script, `apps/svotao-ios/scripts/check-localizations.sh`, that fails when a catalogue key has no `en` value. Wire it as an Nx target `svotao-ios:check-l10n`.
- **Alternatives**: hand-editing the `.xcstrings` JSON (error-prone); `genstrings` (it doesn't read SwiftUI keys).

## R8. Day header rings (FR-030d)

- **Decision**:
  - A custom `DayRings` view made of `Circle().trim` strokes with round caps. One calorie ring, about 120 pt, with the remaining kcal in its centre; three macro rings, about 44 pt, each beside a text value.
  - **Overrun**: when the fraction is over 1, a second stroke draws the extra lap (fraction − 1) with a slightly darker shade and a small shadow at its end. The centre switches to "+N kcal" with `exclamationmark.circle`.
  - **Colours**: four new colour assets with light, dark and increased-contrast variants, none of them the Activity app's red, green or blue. Values are in `contracts/ui-flows.md`.
  - **Large text**: at `dynamicTypeSize >= .accessibility1` the layout switches from `HStack` to `VStack`, so the rings sit above the values (`ViewThatFits` with both layouts).
  - **Motion**: the rings animate only on change, and not at all with Reduce Motion.
  - **VoiceOver**: one combined element with a summary label.
- **Alternatives**: Swift Charts `SectorMark` (no second lap); Gauge with `.accessoryCircularCapacity` (too small, no overrun).

## R9. Icons, labels and "reveal the name on long press" (FR-013, FR-014)

- **Decision**:
  - Symbol-only actions use `Label(title, systemImage:)` with `.labelStyle(.iconOnly)`, so the title is the VoiceOver label.
  - At `dynamicTypeSize >= .accessibility1`, a shared `AdaptiveLabelStyle` shows title and icon.
  - Long press shows the name through the system Large Content Viewer (`accessibilityShowsLargeContentViewer`), which iOS presents on long press for bar items and for views that opt in. Toolbar items get it from the system.
  - One table of action, symbol, Italian and English label lives in `contracts/symbols.md`, and a `SvotaoAction` enum in the app holds it, so FR-017 is enforced by code, not by review.
- **Alternatives**: `.help()` (no effect on iPhone); context menus on every icon (heavy).

## R10. Add flow and navigation (FR-021 … FR-024)

- **Decision**:
  - Remove the `Tab.add` placeholder from `RootView`. Three tabs remain.
  - `AddFoodSheet(day:slot:)` is presented as a sheet from the meal header "+" and from the diary toolbar "+". It holds a `NavigationStack` whose root is the merged search.
  - The field is focused on appear (`searchFocused` binding).
  - Beside the field, in the bottom toolbar: barcode, label and describe icons, and a `…` menu with "Inserisci a mano" and "Ricette".
  - Selecting a result pushes `LogFoodScreen`. "Registra" dismisses the sheet (FR-024).
  - The intent path (`PendingScanStore`) keeps opening the scanners directly.
- **Alternatives**: a full-screen cover (heavier; the sheet keeps the diary visible behind it).

## R11. Errors next to fields (FR-032)

- **Decision**:
  - Validation errors are shown as a footnote row directly under the field, with the warning symbol and a secondary style, plus an accessibility hint.
  - Save failures use a shared `InlineFeedback` banner in the safe-area inset at the bottom of the screen, which is dismissible and announced to VoiceOver (`AccessibilityNotification.Announcement`).
  - No alert except erase-all and the below-floor target confirmation, which stay as they are.
- **Alternatives**: alerts for every failure (`alerts.md` advises against).

## R12. Re-audit method (FR-020)

- **Decision**: the same `apple-design` skill, Review and Code audit modes. On the iPhone Air simulator:
  - screenshots of every screen in the inventory, in light and dark mode, at default and `accessibility-extra-extra-extra-large` text, with `xcrun simctl ui`;
  - an Accessibility Inspector audit per screen;
  - a VoiceOver pass over the 6 tasks of SC-009.
  
  The results are appended to `audit.md` as "Re-audit" with a status column per finding.
- **Alternatives**: a code-only re-audit, which can't confirm A-01, A-23 or SC-013.
