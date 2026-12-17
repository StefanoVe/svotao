# Quickstart: validating feature 002

The steps that prove 002 works end to end. Details of each rule are in `contracts/`, and the success criteria are in `spec.md`.

## Prerequisites

- Xcode 27 with the iOS 27 simulator runtime and an "iPhone Air" device.
- `brew install xcodegen`.
- From the repository root: `npx nx run svotao-ios:generate`.

## Q1. Package tests (fast, macOS host)

```sh
npx nx run svotao-ios:test-kit
```

Expected: everything passes, including the new suites for `MergedSearch` (`contracts/merged-search.md › Tests`), `YazioClient` (`contracts/yazio-client.md › Tests`) and the backup round trip (`contracts/export-format-amendment.md › Tests`).

Optional live check against the real YAZIO and OFF services:

```sh
YAZIO_LIVE_TESTS=1 OFF_LIVE_TESTS=1 swift test --package-path apps/svotao-ios/SvotaoKit --filter Live
```

## Q2. Build, app tests and the localisation check

```sh
npx nx run svotao-ios:build
npx nx run svotao-ios:test
npx nx run svotao-ios:check-l10n      # fails if any catalogue key lacks English (research R7)
```

## Q3. Search and logging (SC-001, SC-002, SC-004, SC-007, SC-011)

1. Launch with the UI-test seed (30 foods, 2 weeks of entries).
2. From the diary, tap the "+" of Pranzo. Expected: the sheet opens with the keyboard up and the title "Pranzo" (1 tap).
3. Type "yog". Expected: the saved yogurt appears at once, with no Return.
4. Type "nutella" and wait. Expected: OFF and YAZIO rows join one list after about 1 s, each with a small source tag, and nothing appears twice.
5. Scroll to the end. Expected: more OFF rows load with a progress row and no button.
6. Tap a YAZIO row, then "Registra". Expected: the entry is in Pranzo, and the food is in the library with source YAZIO. Count: 3 taps from the diary (SC-002).
7. Run 20 queries from the list in `spec.md › User Story 1` and note the time to the first online row and whether a complete result is present (SC-004, SC-011).
8. Turn on airplane mode and search again. Expected: saved foods only, one offline line, no error screen.

## Q4. Library speed (research R4)

Seed 3,000 foods and 20,000 entries (debug menu). Type a 3-letter query. Expected: rows in under 0.5 s; Instruments' Time Profiler shows under 50 ms per library query.

**Risultato 2026-12-16 (simulatore iPhone Air, store in memoria)**

Non è un dispositivo: misurato con `LibrarySearchPerformanceTests` (3,000 Food, 20,000 DiaryEntry, 5 run dopo un warm-up, `FoodRepository.search(q, limit: 30)`).

| query | mediana ms | max ms |
|---|---|---|
| "" | 1.0 | 1.2 |
| y | 2.7 | 2.8 |
| yo | 2.7 | 3.0 |
| yog | 2.5 | 2.6 |
| pasta | 2.5 | 2.6 |
| pollo | 2.6 | 2.8 |
| zz | 2.5 | 2.8 |

Soglia 50 ms (mediana) rispettata per tutte le query.

## Q5. Barcode (SC-003, FR-012d)

Scan or paste `3017620422003` (simulator: debug menu "Simula codice"). Expected: one product, OFF values with any gaps filled from YAZIO, both sources shown. "Registra" counts as 3 taps from the diary. A code unknown to both opens the "Scansiona etichetta" state.

## Q6. Diary (SC-005, SC-009)

1. Open an empty future day. Expected: 0 action rows.
2. Over the budget: log enough to exceed kcal and protein. Expected: second-lap rings, "+N kcal" with a symbol, and a protein overrun as a number.
3. Swipe an entry, Elimina, then "Annulla" in the banner. Expected: the entry is back; with Health enabled, the Health sample is rewritten (Health app shows it again).
4. Previous-day arrow ×3, then "Oggi". Expected: back on today; horizontal swipes on rows never change the day.
5. Meal header menu → "Copia da un altro giorno" → yesterday → "Copia".
6. Water: one tap +250; menu → "Altro…" → 330 ml.

## Q7. Appearance, text size, language, VoiceOver (SC-006, SC-012, SC-013)

```sh
xcrun simctl ui booted appearance dark
xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
xcrun simctl launch booted com.svotao.Svotao -AppleLanguages "(en)" -AppleLocale en_US
```

Walk the screen inventory (`spec.md › FR-031`) in each combination. Expected: no clipped numbers in the day header, meal headers or logging screen; rings stacked above the values; no Italian text in English and no English text in Italian; every icon-only control has a spoken name (Accessibility Inspector audit with 0 missing-label warnings).

## Q8. Store migration (research R5)

Install the current `main` build, create data, then install the 002 build over it. Expected: every food, entry and target is still there, and `lastUsedAt` is backfilled (recents are ordered as before).

## Q9. Network traffic (SC-010)

Run the app with a proxy (Proxyman or Charles on the Mac, the simulator using the Mac's proxy) for one session covering Q3, Q5 and Q6. Expected:
- only `search.openfoodfacts.org`, `world.openfoodfacts.org` (or `.net` in debug) and `yzapi.yazio.com` appear;
- YAZIO requests carry only `query`, `sex=male`, `countries` and `locales`, with no `Authorization` and no `X-Yazio-*` header.

Then turn off "Cerca anche su YAZIO" and repeat Q3. Expected: no `yzapi.yazio.com` request.

## Q10. Re-audit (FR-019, FR-020, SC-008)

Run the `apple-design` skill review on the screen inventory with the Q7 screenshots, and append a "Re-audit" section to `audit.md` with a status per finding. Expected: 0 open Critical or High findings, and a reason for every deferred finding.
