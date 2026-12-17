# Data model changes: A simpler, search-first Svotao

Base model: `specs/001-svotao-ios-tracker/data-model.md` and `apps/svotao-ios/Svotao/Persistence/Models/Models.swift`. Only the differences are listed here. All stored changes are additive, so SwiftData's automatic lightweight migration applies (research R5).

## Stored (SwiftData)

### `FoodSource` (enum, stored as `Food.sourceRaw`)

| Case | New? | Meaning |
|---|---|---|
| `openFoodFacts` | | picked from OFF |
| `yazio` | **new** | picked from the YAZIO catalogue (FR-012). Not the same as `yazioImport` |
| `labelScan`, `manual`, `aiEstimate`, `backupImport` | | unchanged |
| `yazioImport` | | unchanged: the user's GDPR export (001 FR-031) |

### `Food`

| Field | New? | Type | Rule |
|---|---|---|---|
| `sourceRaw` | | String | now also `yazio` |
| `secondarySourceRaw` | **new** | String? | set only after a merged barcode lookup in which both sources contributed (FR-012d); then `sourceRaw = openFoodFacts`, `secondarySourceRaw = yazio` |
| `sourceProductId` | **new** | String? | YAZIO `product_id` (UUID), or the OFF barcode. Used to fetch fresh values for FR-009a |
| `sourceFetchedAt` | **new** | Date? | when the values were last taken from the source |
| `offLastFetched` | | Date? | kept for compatibility with stores and backups; still written for OFF foods |
| `lastUsedAt` | **new** | Date? | set on every log or copy that uses the food; backfilled once from `max(entries.loggedAt)` (research R4). Library search sorts by it |
| `barcode` | | String? | unique, unchanged. A YAZIO food gets a barcode when it was found by barcode, or when its detail has exactly one code in `eans` that no other library food uses |

**Validation**: unchanged from 001 (name non-empty, nutrients per basis, servings with grams > 0).

**State for FR-009a**: there is no stored "pending update". When a lookup returns a product whose dedup key or `sourceProductId` matches a saved food and whose nutrients differ, the logging screen shows the comparison. "Aggiorna" overwrites the saved values and sets `sourceFetchedAt`. Diary entries keep their `nutrientsSnapshot`.

### `DiaryEntry`

No new fields. Undo re-inserts an entry with its original `id`, and sets `healthKitSyncVersion` to the old value + 1 (research R6).

## In memory (not stored)

### `SearchProvider` (protocol, SvotaoKit)

The search-side source. It is named differently from the `FoodSource` enum to avoid a clash.

| Member | Meaning |
|---|---|
| `id` | `library`, `openFoodFacts`, `yazio` |
| `debounce` | 0 ms / 1 s / 300 ms (research R1, R3) |
| `timeout` | 5 s for the online providers |
| `isEnabled` | YAZIO follows the setting (FR-012a); the others are always on |
| `search(query, page)` | returns `[SearchCandidate]` and whether more pages exist |

### `SearchCandidate` (SvotaoKit)

| Field | Notes |
|---|---|
| `provider` | the `SearchProvider.id` |
| `name`, `brand` | brand = OFF brand or YAZIO `producer` |
| `barcode` | OFF only; YAZIO search hits have none |
| `productId` | YAZIO `product_id`, OFF barcode, or the library `Food.id` |
| `basis` | per 100 g or per 100 ml |
| `nutrients` | per 100 base units; YAZIO search hits have only kcal, carbs, fat and protein |
| `missingFields` | the required fields that are absent |
| `rankScore` | the YAZIO `score`, used only for ties |
| `isVerified` | YAZIO `is_verified`; used to choose the survivor among duplicates |
| `dedupKey` | barcode, or folded name + basis, compared with a 3% kcal tolerance (`contracts/merged-search.md`) |

### `MergedSearchState` (SvotaoKit)

`idle(recents)` → `searching(results, pending: Set<provider>)` → `results(rows, canLoadMore)` or `empty`, plus `note: offline | sourcesMissing | none`. Each state carries the `generation` it belongs to; older generations are dropped.

### `ProviderHealth` (SvotaoKit)

Per provider: `cooldownUntil: Instant?`. It is set after a timeout, 5xx, 429 (with `Retry-After` when present) or a decoding failure, for 60 s by default.

### `UndoableAction` (app)

| Field | Notes |
|---|---|
| `kind` | `deleteEntry`, `deleteRecurringMeal`, `deleteRecipe` |
| `snapshot` | every stored field of the deleted object, relationships by id |
| `createdAt` | the undo control shows for at least 5 s after it |
| `screen` | the screen that performed it; the action is dropped when that screen goes away |

### `SvotaoAction` (app)

An enum of user actions (add, delete, duplicate, move, copy, scanBarcode, scanLabel, describeMeal, search, favourite, share, close, water, more, previousDay, nextDay, today, info). Each case has an SF Symbol and a localised title from `contracts/symbols.md`. Every icon button in the app is built from it (FR-017).

## Settings

| Key | Store | Default | Rule |
|---|---|---|---|
| `yazioSearchEnabled` | `UserDefaults` (App Group) | `true` | FR-012a; it is a device setting and is not included in the backup |

## Backup (`SvotaoBackup`)

`schemaVersion` stays 1, because optional fields are not a breaking change (001 `export-format.md › Versioning`). The food DTO gains `secondarySource`, `sourceProductId`, `sourceFetchedAt` and `lastUsedAt`, all optional. Importing an older backup leaves them empty, and `lastUsedAt` is then backfilled from the imported entries. See `contracts/export-format-amendment.md`.
