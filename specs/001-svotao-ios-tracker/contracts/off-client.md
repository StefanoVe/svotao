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

`GET {productHost}/api/v3.6/product/{barcode}?fields=code,product_name,product_name_it,brands,quantity,serving_size,serving_quantity,nutrition_data_per,nutriments`

- `barcode` is validated before sending: 8–14 digits, with a valid EAN/UPC check digit.
- Name: `product_name_it` if present, otherwise `product_name`.
- **Found**: a `product` object is present. Mapping:

| Nutrients | OFF key (per 100 g/ml) |
|---|---|
| kcal | `energy-kcal_100g` (fallback `energy-kj_100g` / 4.184) |
| kj | `energy-kj_100g` |
| fat | `fat_100g` |
| saturatedFat | `saturated-fat_100g` |
| carbs | `carbohydrates_100g` |
| sugars | `sugars_100g` |
| fiber | `fiber_100g` |
| protein | `proteins_100g` |
| salt | `salt_100g` |

- `basis` is `per100ml` when the quantity or `nutrition_data_per` indicates a liquid, otherwise `per100g`.
- Missing required values (kcal, fat, carbs, protein) are listed in `missingFields`. The UI asks the user to complete them or scan the label (spec edge case).
- **Not found**: no `product` object, or a status other than found → `nil`. The UI offers the label scan and links the barcode (FR-012).
- **Verify** the key names and the not-found shape against staging (quickstart Q3).

## Text search

`GET https://search.openfoodfacts.org/search?q={text} countries_tags:"en:italy"&langs=it,en&page_size=20&page={n}&fields=code,product_name,product_name_it,brands,quantity,serving_size,serving_quantity,nutriments`

- Called only when the user explicitly submits, never on each keystroke.
- Response `hits[]` is mapped like the barcode lookup. `count`, `page` and `page_count` go into the page.
- Results that are already in the personal library (same barcode) are removed. The library results are shown first (FR-013).
- Fallback if search-a-licious is unavailable: `GET {productHost}/cgi/search.pl?search_terms={text}&json=1&page_size=20&fields=...` (legacy v1).

## Limits and errors

| Rule | Behaviour |
|---|---|
| 15 product reads per minute | client token bucket; when empty → `rateLimited(retryAfter:)` without a request |
| 10 searches per minute | same, separate bucket |
| Timeout | 5 s per request → `timeout` |
| HTTP 429 or 503 | `rateLimited` / `server(503)`; no automatic retry |
| No connectivity | `offline` (checked with `NWPathMonitor` before sending) |

Every error shows a message and offers the label scan or manual entry. What the user typed is kept (spec edge case).

## Attribution

In About and in each product detail: "Dati prodotto: Open Food Facts, ODbL". Images are not requested and not stored.

## Tests

- Unit tests: decoding of recorded JSON fixtures (`Tests/Fixtures/off/*.json`) for found, not found, missing nutrients and kJ only; token bucket timing; barcode check-digit validation.
- Integration test (opt-in, `OFF_LIVE_TESTS=1`): 3 known barcodes and 1 unknown barcode against staging.
