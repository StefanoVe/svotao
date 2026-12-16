# Contract: YAZIO GDPR import (deferred)

FR-031. **Status: deferred until the user has received their GDPR data export from YAZIO.** The file format is unknown and is not guessed here.

## What is fixed already

- The source is only the export of the user's own data, which they request from YAZIO under Article 15/20 GDPR. Svotao does not use YAZIO's app, private API or food catalogue.
- It is implemented as an `Importer` (research R10):

```swift
protocol Importer {
    static func canImport(_ file: URL) -> Bool
    func preview(_ file: URL) throws -> ImportPreview   // counts + unmapped records, no writes
    func commit(_ preview: ImportPreview) throws -> ImportRecord
}
```

- Target mapping:
  - diary rows → `DiaryEntry` (origin `import`), creating a `Food` with source `yazioImport` for each distinct food with its nutrition;
  - custom foods → `Food`;
  - weight history → `WeightLog`.
- The merge rules are the same as for the [Svotao backup](./export-format.md): nothing is overwritten, everything is validated before writing, and every unmapped row is reported with a reason and an excerpt.

## To do when the file arrives

1. Put an anonymised sample in `Tests/Fixtures/yazio/`.
2. Document here the files and columns and their mapping (units, meal names, date format and time zone).
3. Write the importer and its tests on that fixture.
