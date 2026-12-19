# Contract: backup format v2 (amends 001 `contracts/export-format.md` and 002 `export-format-amendment.md`)

**Feature**: 004 | **Spec**: FR-026, FR-039, FR-041, SC-013 | **Research**: R19, R22 | **Data model**: section 5

## Version

`schemaVersion` goes from **1** to **2**. The change is breaking under 001's rule ("increased on any breaking change") because the diary entry's estimate flag changes meaning and the assistant settings object is removed.

| File | Imported by 004 | Imported by 0.1.9 and earlier |
|---|---|---|
| v1 | yes, through `migrate(from: 1)` | yes |
| v2 | yes | no: rejected as a newer version (existing behaviour) |
| v3 or later | no: `unsupportedSchemaVersion` | no |

## Changes

### Top level

| Key | v1 | v2 |
|---|---|---|
| `assistantSettings` | optional object `{ id, createdAt, updatedAt, freeTextEnabled, diaryQuestionsEnabled }` | **absent**. Never written. |

No key for the Claude assistant (switch, address, password) exists in any version. Import never changes the assistant configuration (FR-026).

### Diary entry object

| Key | v1 | v2 |
|---|---|---|
| `isEstimate` | required boolean ("quantity defaulted") | **absent** |
| `nutritionEstimated` | absent | **required** boolean: values come from Claude |
| `origin` | string | string; may also be `assistant`. An unknown value still maps to `manual` on import. |

### Food object

Unchanged. `source` may be `aiEstimate` (it was already a valid value, never written before 004).

## Migration v1 → v2 (`SvotaoBackupCodec.migrate(from: 1, data:)`)

Performed on the JSON before decoding:

1. Build the set of food ids whose `source` is `aiEstimate`.
2. For every object in `diaryEntries`: set `nutritionEstimated` to whether its `foodId` is in that set (false for recipe entries and missing food ids); remove `isEstimate`.
3. Remove the top-level `assistantSettings` key, whatever its content.
4. Set `schemaVersion` to 2 and decode with the v2 decoder.

Result: every v1 entry that carried `isEstimate: true` imports **without** the Stima badge (FR-038, FR-039, SC-012).

## Import plan and mapping changes

- `MergePlan`: the `assistantSettings` record kind, `planAssistantSettings` and the count are removed.
- `Importer`: `hasAssistantSettings` is removed from the `ImportStore` protocol and `ImportStoreSnapshot`.
- `BackupMapper`: export writes `nutritionEstimated` from the entry and no assistant object; import sets `DiaryEntry.nutritionEstimated` from the DTO and no longer creates `AssistantSettings`. The `assistantSettingsId` constant and the "Assistente" record label are removed.

## Tests (`SvotaoKit/Tests/PortabilityTests`)

| Test | Checks |
|---|---|
| Round trip v2 | export → decode → deep equal, including entries with `nutritionEstimated` true and false and `origin: assistant` (SC-013) |
| Decode `sample-v1.svotao` | still imports, every record present, `nutritionEstimated` false everywhere |
| New fixture `legacy-assistant-v1.svotao` | v1 with `assistantSettings`, an entry with `isEstimate: true` on a manual food, and an entry on an `aiEstimate` food → imports without error; first entry not estimated, second estimated; no assistant record in the plan |
| `migrate(from: 1)` | the JSON transform alone, on a minimal document |
| Newer version rejected | `schemaVersion: 3` → `unsupportedSchemaVersion(3)` (the existing test moves from 2 to 3) |
| No secrets | an export produced in an app test with a password saved in the Keychain does not contain the password, the bridge address or the `assistant.` keys (SC-011, app test `BackupPrivacyTests`) |
