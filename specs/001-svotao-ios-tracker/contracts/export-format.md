# Contract: Svotao backup file (`.svotao`)

FR-028, FR-029, SC-006. A UTF-8 JSON document with the UTType `com.svotao.backup` (conforms to `public.json`) and the extension `.svotao`. The user exports it with the share sheet or saves it to Files, and imports it with the document picker or by opening the file.

## Top level

```json
{
  "format": "svotao-backup",
  "schemaVersion": 1,
  "exportedAt": "2026-12-16T10:00:00Z",
  "appVersion": "1.0",
  "profile": { },
  "targetSets": [ ],
  "foods": [ ],
  "recipes": [ ],
  "diaryEntries": [ ],
  "waterLogs": [ ],
  "weightLogs": [ ],
  "recurringMeals": [ ],
  "reminderSettings": { },
  "assistantSettings": { }
}
```

- Every object carries the `id` (UUID string), `createdAt` and `updatedAt` from the [data model](../data-model.md). The fields match the data model one to one, in camelCase.
- Dates are ISO 8601. A `day` is `YYYY-MM-DD` (local calendar day, no time zone).
- References use ids (`diaryEntries[].foodId`, `recipeId`; `recipes[].ingredients[].foodId`).
- These are **excluded**:
  - `HabitPattern`, which is derived and rebuilt;
  - `ImportRecord`;
  - HealthKit weights (`source = healthKit`), which stay in Health;
  - any permission state.

## Import rules

1. Reject files whose `format` is not `svotao-backup` or whose `schemaVersion` is greater than the app supports. The user gets a clear message.
2. Validate everything before writing anything. The import is one transaction: all or nothing (spec edge case: storage full).
3. Merge by `id`. If an id already exists, keep the existing record (FR-031: no overwrite) and count it as skipped with the reason `alreadyPresent`.
4. A food with a duplicate `barcode` but a different `id` is skipped with the reason `barcodeConflict`. Entries that reference it are re-linked to the existing food.
5. After the import, HabitEngine rebuilds its patterns. HealthKit correlations are written for the imported entries if Health is enabled.
6. An `ImportRecord` is created, and its summary is shown.

## Versioning

`schemaVersion` is increased on any breaking change. The importer supports every version from 1 up to the current one, with migration functions. Adding optional fields is not a breaking change.

## Tests

- Round trip: seed 90 days → export → wipe → import → deep-equal on all exported entities (US6-1, SC-006).
- Import into a non-empty store: no record is overwritten, and the skipped count is correct.
- A corrupted or truncated file leaves the store unchanged.
