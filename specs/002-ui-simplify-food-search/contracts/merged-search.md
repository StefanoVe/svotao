# Contract: merged search (`SvotaoKit/FoodLookup/MergedSearch.swift`)

Covers spec FR-001 … FR-010 and FR-012d. Decisions: research R1 and R3.

## Interface

```swift
public protocol SearchProvider: Sendable {
    var id: ProviderID { get }            // .library, .openFoodFacts, .yazio
    var debounce: Duration { get }        // 0 ms, 1 s, 300 ms
    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage
}

@MainActor @Observable
public final class MergedSearch {
    public init(providers: [any SearchProvider], clock: any Clock<Duration>)
    public var state: MergedSearchState { get }
    public func update(query: String)     // called on every keystroke
    public func loadMore()                // called when the last row appears
    public func setEnabled(_ id: ProviderID, _ on: Bool)
}
```

## Timing per query

| Step | Library | YAZIO | OFF |
|---|---|---|---|
| Starts after a pause of | 0 ms | 300 ms | 1 s |
| Minimum characters | 0 (empty = recents) | 2 | 2 |
| Timeout | — | 5 s | 5 s |
| Paging | no | no (one page) | yes, on `loadMore()` |
| Client limit | — | 30 req/min | 10 searches/min (existing) |
| On an empty bucket | — | skipped silently | skipped silently |

A changed query cancels pending debounces and in-flight requests and bumps `generation`. Responses for an older generation are ignored.

Results per normalised query are cached for the life of the `MergedSearch` instance (one Add sheet).

## Merging

1. Library rows first, in repository order (favourites, then `lastUsedAt`).
2. Online candidates whose `dedupKey` matches a library row are dropped; if their values differ from the saved food, they are kept as a "newer values" hint for FR-009a.
3. Online candidates are deduplicated against each other: OFF wins.
4. Online order: exact name match, prefix, contains, others; within each band complete before incomplete; ties: OFF before YAZIO, then YAZIO `score` descending.
5. **Stability (FR-003)**: until the user scrolls or touches the list in the current generation, the list is fully re-ranked whenever a provider answers, so a later OFF row can sit above an earlier YAZIO row and an OFF duplicate replaces the YAZIO row (FR-008). After the first scroll or touch, rows on screen are frozen and new rows are only appended below them. YAZIO (300 ms) usually answers about 0.7 s before OFF (1 s), so the re-ranking happens before a typical user starts scrolling.

**Same product** (FR-004, SC-007): two rows are the same product when
- both have a barcode and the barcodes are equal; or
- `fold(name)` is equal, the basis is equal, and kcal per 100 differ by at most 3%. The brand/producer is **not** part of the key: YAZIO producers for one product vary ("Ferrero", "Nutella", "").

`fold` lowercases, removes diacritics, trims and collapses whitespace. Within a group the survivor is: library, then OFF, then a YAZIO row with `is_verified`, then the highest YAZIO `score`. Measured on `yazio-fixtures/search-text-nutella.json`: 46 hits become 38 rows ("Nutella" ×6 → 1, "Nutella biscuits" ×4 → 1).

**Barcode on YAZIO foods**: when a YAZIO food is saved and its detail has exactly one code in `eans` that no other library food uses, it is stored as the food's `barcode`, so later scans hit the library offline.

## States and notes

| State | Shown |
|---|---|
| `idle(recents)` | favourites and recent foods; no note |
| `searching` | current rows + a small inline progress indicator at the bottom |
| `results` | rows; a progress row while `loadMore` runs |
| `empty` | empty state with manual entry, recipes, barcode and label actions (FR-036) |
| note `offline` | one compact line at the top: "Offline: solo alimenti salvati" |
| note `sourcesMissing` | one compact line at the bottom: "Alcuni risultati online non sono disponibili" |

A provider in cooldown or disabled is not queried and adds no note by itself; the note appears only when an online provider that should have answered for this query did not.

## Barcode (FR-012d)

`BarcodeLookup.lookup(code)`: library first; if absent, OFF `product(barcode:)` and YAZIO `product(barcode:)` run in parallel with 5 s each.

| OFF | YAZIO | Result |
|---|---|---|
| found | found | merged: OFF values; missing OFF fields and servings filled from YAZIO; `source = openFoodFacts`, `secondarySource = yazio`; differing values listed as a conflict for the logging screen |
| found | not found / failed | OFF product |
| not found / failed | found | YAZIO product, `source = yazio` |
| not found | not found | label-scan offer (001 FR-012) |
| failed | failed | failure note + label-scan offer |

## Tests (Swift Testing, test clock, stub providers)

- Typing "y", "yo", "yog" within 300 ms → one YAZIO call and one OFF call for "yog", none for "y".
- A slow OFF response for "pa" arriving after the query changed to "pasta" is ignored.
- Library "Yogurt greco 0%" with barcode X + OFF hit with barcode X → one row (library).
- OFF and YAZIO hits with the same folded name and kcal within 3% → one row (OFF), even with different brands.
- `search-text-nutella.json` alone → 38 rows, one "Nutella" (the verified one).
- Both timings: YAZIO answers at 300 ms, OFF at 1 s, user does not touch the list → final order is by rank, not by arrival, and an OFF duplicate has replaced the YAZIO row. Same run with a scroll at 500 ms → YAZIO rows stay put and OFF rows are appended below.
- Ranking: exact before prefix before contains; complete before incomplete.
- OFF timeout → YAZIO and library rows remain, note `sourcesMissing`, OFF in cooldown for 60 s.
- YAZIO disabled → no YAZIO call at all.
- Barcode table: one test per row.
- An empty search bucket → no OFF call and no error state.
