# Contract: YAZIO catalogue client (`SvotaoKit/FoodLookup/YazioClient.swift`)

Source: `swagger/yazio-openapi.yaml` (unofficial, reconstructed) and live responses captured on 2026-12-16 in `yazio-fixtures/`. Decisions: research R2.

## Interface

```swift
public protocol YazioLookup: Sendable {
    /// Text search. One page only: the API has no paging.
    func search(text: String) async throws(LookupError) -> [SearchCandidate]
    /// Full product, with eans, servings and all nutrients.
    func product(id: String) async throws(LookupError) -> RemoteProduct
    /// Barcode: search by EAN, then confirm through the detail's `eans` (at most 3 detail calls).
    func product(barcode: String) async throws(LookupError) -> RemoteProduct?
}
```

`RemoteProduct` (existing type) gains `source` (`openFoodFacts` | `yazio`) and `sourceProductId`.

## Requests

| Call | Request |
|---|---|
| search | `GET https://yzapi.yazio.com/v22/products/search?query={text}&sex=male&countries={CC}&locales={ll_CC}` |
| detail | `GET https://yzapi.yazio.com/v22/products/{product_id}` |

- `sex=male` is a fixed constant. It is required by the API (`yazio-fixtures/error-400-missing-sex.json`) and never comes from the profile.
- `countries` / `locales`: `Locale.current.region` / `language_region`, falling back to `IT` / `it_IT`.
- Headers: `Accept: application/json`, `User-Agent: Svotao/<version> (iOS)`. No `Authorization`, no `X-Yazio-*`, no cookies (an ephemeral `URLSession` with no cookie storage).
- Timeout: 5 s per request.
- Client limit: a `TokenBucket` of 30 requests/min, shared by search and detail. When it is empty → `rateLimited(retryAfter:)` without a request.

## Response mapping

Search hit (`ProductSearchResult`) → `SearchCandidate`:

| Field | From |
|---|---|
| `name` | `name` (trimmed; an empty name drops the hit) |
| `brand` | `producer`, nil if empty |
| `productId` | `product_id` |
| `basis` | `base_unit` `g` → per100g, `ml` → per100ml, otherwise the hit is marked incomplete |
| `nutrients` | key table in research R2, × 100 |
| `missingFields` | the required fields (kcal, fat, carbs, protein) that are absent |
| servings | `serving` + `amount` (only one, on hits) |
| `rankScore` | `score` |

Detail (`ProductDetail`) → `RemoteProduct`: the same mapping, plus every nutrient in the table, all `servings`, and `barcode` = the scanned code when it is in `eans`. If `is_deleted` is true the product counts as not found.

## Errors

| Response | Result |
|---|---|
| 200 with unexpected JSON | `decoding`; the provider cools down 60 s |
| 400 | `decoding` (the contract changed); cooldown 60 s |
| 404 on detail | not found (`nil` for barcode) |
| 429 | `rateLimited(Retry-After or 60 s)` |
| 5xx | `server(code)`; cooldown 60 s |
| timeout or no network | `timeout` / `offline` |

## Tests (SvotaoKit, no network)

- Decode `search-text-nutella.json` and `search-ean-3017620422003.json`: names, producer, × 100 conversion, basis, score.
- Decode `detail-*.json`: all 8 nutrients, servings, `eans`.
- Barcode procedure: with a stub that returns the search fixture and then the details, `product(barcode: "3017620422003")` returns Nutella; a code absent from every `eans` returns nil after at most 3 detail calls.
- The request URL never contains a profile value: `sex` is always `male`.
- 400 fixture → `decoding`.
- A live test, `YazioLiveTests`, runs only when `YAZIO_LIVE_TESTS=1` is set, like `OFFLiveTests` with `OFF_LIVE_TESTS=1`.
