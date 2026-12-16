# Contract: Open Food Facts client (`SvotaoKit.FoodLookup`)

Svotao's only outbound network interface (FR-010, FR-027). Sources and the items still to verify are in [research.md R5](../research.md#r5-food-lookup-open-food-facts-fr-010-fr-010a-fr-013-sc-007-sc-009).

## Swift interface

```swift
protocol FoodLookupClient: Sendable {
    func product(barcode: String) async throws(LookupError) -> RemoteProduct?   // nil = not found
    func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage
}

enum LookupError: Error { case offline, timeout, rateLimited(retryAfter: Duration), server(Int), decoding }
```

`RemoteProduct` → `{ barcode, name, brand?, quantity?, servingSize?, servingGrams?, basis, nutrients: Nutrients (per 100 g/ml), missingFields: Set<NutrientKey> }`
`RemoteSearchPage` → `{ items: [RemoteProduct], page, pageCount, totalCount }`

## Environment

| Build | Product host | Search host | Auth |
|---|---|---|---|
| Debug / tests | `https://world.openfoodfacts.net` | `https://search.openfoodfacts.org` | HTTP basic `off`/`off` on `.net` |
| Release | `https://world.openfoodfacts.org` | `https://search.openfoodfacts.org` | none |

All requests carry the header `User-Agent: Svotao/<CFBundleShortVersionString> (<OFF_CONTACT>)`. `OFF_CONTACT` is a build setting and is never filled from user data (open item in research).

Requests carry no cookie, user identifier or diary data. Only the barcode or the search text is sent (SC-005).

## Barcode lookup

`GET {productHost}/api/v3.6/product/{barcode}?fields=code,product_name,product_name_it,brands,quantity,serving_size,serving_quantity,nutrition_data_per,nutrition`

**Observed (production, 2026-12-16; staging was unreachable from the developer machine):** v3.6 returns `nutriments: {}` for every product tested, including when `nutriments` is requested. The values are under `nutrition.aggregated_set.nutrients.<key>.value`, per 100 g or 100 ml. So the field list asks for `nutrition` instead of `nutriments`, and the mapping reads the aggregated set. The flat `<key>_100g` form is used when present (search hits).

- `barcode` is validated before sending: 8–14 digits, with a valid EAN/UPC check digit.
- Name: `product_name_it` if present, otherwise `product_name`.
- **Found**: a `product` object is present. Mapping:

| Nutrients | OFF key (per 100 g/ml) |
|---|---|
| kcal | `energy-kcal` (fallback `energy-kj` / 4.184) |
| kj | `energy-kj_100g` |
| fat | `fat_100g` |
| saturatedFat | `saturated-fat_100g` |
| carbs | `carbohydrates_100g` |
| sugars | `sugars_100g` |
| fiber | `fiber_100g` |
| protein | `proteins_100g` |
| salt | `salt_100g` |

- `basis` is `per100ml` when the quantity or `nutrition_data_per` indicates a liquid (ml, cl, l), otherwise `per100g`. Observed: Coca-Cola has `nutrition_data_per: "100g"` and `quantity: "330 ml"`, so the quantity decides.
- Missing required values (kcal, fat, carbs, protein) are listed in `missingFields`. The UI asks the user to complete them or scan the label (spec edge case).
- **Not found**: HTTP **404**, `status: "failure"`, `result.id: "product_not_found"`, no `product` object → `nil`. Any other 4xx (except 429) is also `nil`. The UI offers the label scan and links the barcode (FR-012).
- Observed: `serving_quantity` comes as a string (`"56"`) or a number (`330`). Brands are a comma-separated string on this endpoint, and an array of `xx:name` tags in search hits. The `xx:` prefix is removed.
- Observed: `0000000000017` passes the check digit, and OFF answers 404 with an `invalid_code` error on the normalised code `00000017`.

## Text search

`GET https://search.openfoodfacts.org/search?q={text}&langs=it,en&page_size=20&page={n}&fields=code,product_name,product_name_it,brands,quantity,serving_size,serving_quantity,nutriments`

**Observed:** the country filter `countries_tags:"en:italy"` is **rejected**: HTTP 400, "Search field 'countries_tags' not found in index config" (`countries_en` is rejected the same way). The client therefore sends the free text only, with `langs=it,en`. Results are not filtered by country.

- Called only when the user explicitly submits, never on each keystroke.
- Response `hits[]` is mapped like the barcode lookup. `count`, `page` and `page_count` go into the page.
- Results that are already in the personal library (same barcode) are removed. The library results are shown first (FR-013).
- Fallback: on a 5xx from search-a-licious, one request to `GET {productHost}/cgi/search.pl?search_terms={text}&json=1&page_size=20&page={n}&fields=...`. The response's `products` array is decoded like `hits`.

## Limits and errors

| Rule | Behaviour |
|---|---|
| 15 product reads per minute | client token bucket; when empty → `rateLimited(retryAfter:)` without a request |
| 10 searches per minute | same, separate bucket |
| Timeout | 5 s per request → `timeout` |
| HTTP 429 | `rateLimited` (`Retry-After` header, else 60 s); no automatic retry |
| HTTP 5xx | `server(code)`; search tries the legacy endpoint once first; a second failure is reported as `server(503)` |
| No connectivity | `offline` (checked with `NWPathMonitor` before sending) |

Every error shows a message and offers the label scan or manual entry. What the user typed is kept (spec edge case).

## Attribution

In About and in each product detail: "Dati prodotto: Open Food Facts, ODbL". Images are not requested and not stored.

## Tests

- Unit tests: decoding of recorded JSON fixtures (`Tests/Fixtures/off/*.json`) for found, not found, missing nutrients and kJ only; token bucket timing; barcode check-digit validation.
- Integration test (opt-in, `OFF_LIVE_TESTS=1`): 2 known barcodes and 1 unknown barcode against staging. It was not run in the session that wrote it, because staging timed out from there.
