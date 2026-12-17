# Amendment to 001 `contracts/export-format.md` (Svotao backup file)

Applies from feature 002. `schemaVersion` stays **1**, because only optional fields are added (`export-format.md › Versioning`).

## Food object: new optional fields

| Field | Type | Meaning |
|---|---|---|
| `secondarySource` | string? | `yazio` when a merged barcode lookup used both sources |
| `sourceProductId` | string? | YAZIO `product_id` or the OFF barcode |
| `sourceFetchedAt` | ISO 8601 date? | when the values were last taken from the source |
| `lastUsedAt` | ISO 8601 date? | when the food was last logged |

`source` may now also be `yazio`.

## Import rules (additions)

- Missing new fields → empty. `lastUsedAt` is then backfilled from the imported entries.
- An unknown `source` value → `manual` (existing behaviour of `FoodSource(rawValue:) ?? .manual`).

## Tests (additions to `ExportRoundTripTests`)

- Round trip of a food with all four fields and `source = yazio`.
- Import of a backup produced before 002 (no new fields): every record is imported and `lastUsedAt` is backfilled.

The app side, `Svotao/Features/Settings/BackupMapper.swift`, maps the four fields in both directions.
