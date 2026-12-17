# Contract: screens and flows after 002

The UI contract of the app: what each screen shows and how the flows connect. Symbols and labels come from `symbols.md`. Every change maps to an audit finding (A-nn) and a spec requirement.

## Navigation (FR-021, A-02)

```
TabView: Diario (book.fill) · Progressi (chart.xyaxis.line) · Impostazioni (gearshape.fill)
Add sheet ← "+" in a meal header (that meal) | "+" in the diary toolbar (meal for now)
Scanner sheet ← OpenScannerIntent (unchanged)
Backup preview sheet ← .svotao file (unchanged)
Onboarding full-screen cover (unchanged)
```

The tab bar uses the system Liquid Glass bar and filled symbols (`tab-bars.md › Best practices`).

## Diary (FR-027 … FR-030d, A-07, A-10, A-11, A-13, A-14, A-17, A-20)

```
┌ ‹  Oggi  ›                     [Oggi]  (+) ┐  toolbar: arrows around the title; the title opens the calendar
│ ┌ Day header ────────────────────────────┐ │  rings (see below)
│ │   ◯ 1.240        ◔ Proteine  80/140 g  │ │
│ │   rimanenti      ◔ Carbo    150/230 g  │ │
│ │                  ◔ Grassi    40/ 65 g  │ │
│ │ 💧 1.250 / 2.000 ml            (+250) ⋯ │ │  water row: one tap +default; menu with amounts; "Altro…" small sheet
│ └────────────────────────────────────────┘ │
│ Suggeriti · Da confermare (only if any)     │  one block; tap = log/confirm, swipe = skip
│ COLAZIONE                    320 kcal  (+) ⋯│  header: name, kcal, add, menu (Copia da un altro giorno)
│   Yogurt greco · 170 g            120 kcal  │  tap = edit quantity; swipe/long press = delete, duplicate, move
│ PRANZO                         0 kcal  (+) ⋯│
│ …                                           │
└ [↶ Voce eliminata · Annulla] (≥ 5 s)       ┘  undo banner in the bottom safe-area inset
```

- The title is "Oggi", "Ieri", "Domani" or a short date ("lun 14 dic"), under 15 characters (`toolbars.md › Titles`).
- "Oggi" appears only when another day is shown. There is no swipe between days.
- An empty day shows no action rows (SC-005).
- Entry edit (sheet, medium detent): quantity, unit and meal only, with "Salva" and "Annulla". Duplicate, move and delete live in the row's menu.
- Copy from another day (sheet): source day (default yesterday), all of the meal or the whole day, and a "Copia" button. The target is the meal and day of the header that opened it.

### Day header (FR-030d, R8)

- The calorie ring is about 120 pt, with the remaining kcal in its centre (`.largeTitle`, monospaced digits) and "rimanenti / left" below it. When over the budget, it shows "+N kcal" and `exclamationmark.circle.fill`, and the ring draws a second lap.
- The macro rings are about 44 pt, each with "valore / obiettivo g" as text. An overrun gets a second lap plus the status symbol.
- Ring colours: custom assets, none of them the Activity app's colours.

  | Ring | Light (on #FFFFFF) | Dark (on #1C1C1E) | Increased contrast light / dark |
  |---|---|---|---|
  | Energia | `#E06A2C` 3.35:1 | `#FF8A4C` 7.29:1 | `#B84F17` 5.04:1 / `#FFA673` 8.88:1 |
  | Proteine | `#7A4FD0` 5.45:1 | `#A788FF` 6.16:1 | `#5E35B8` 7.84:1 / `#C2AEFF` 8.74:1 |
  | Carboidrati | `#B07D0E` 3.63:1 | `#F0C24B` 10.15:1 | `#9C7612` 4.19:1 / `#FFD877` 12.43:1 |
  | Grassi | `#23907F` 3.91:1 | `#3FC1B0` 7.67:1 | `#16695C` 6.54:1 / `#6ADBCB` 10.22:1 |

  Ratios computed with the WCAG 2 formula on 2026-12-16; every ring is at least 3:1, the minimum for graphics. Carboidrati light was changed from `#C99A1E` (2.58:1).

  The ring tracks use the same colour at 20% opacity. The values beside each ring are text in `.primary`, so contrast does not depend on the ring colour.
- VoiceOver reads one element: "{n} kcal rimanenti su {budget}; proteine {p} su {P} grammi; carboidrati …; grassi …" (or "… oltre" when over).
- At `accessibility1` and larger, the rings stack above the values (`ViewThatFits`).
- Reduce Motion turns off the ring animation.

## Add sheet: search (FR-001 … FR-010, FR-022 … FR-024, A-03, A-04, A-05)

```
┌ (×)          Pranzo ▾                     ┐  title = target meal; tapping it changes the meal
│ [🔍 Cerca un alimento…                    ] │  focused on open, keyboard up
│ ★ Yogurt greco 0%          59 kcal · 100 g │  idle: favourites and recents
│   Pasta di semola          356 kcal · 100 g │
│   …                                        │
│   Nutella · Ferrero   OFF  539 kcal · 100 g │  results: one list; online rows carry a source tag, saved rows a small "saved" mark
│   Nutella biscuits    YAZIO 515 kcal · 100 g│
│   ⋯ (progress row while more load)         │
│ ─ toolbar: [barcode] [label] [describe] [⋯ Inserisci a mano · Ricette] ─ │
└────────────────────────────────────────────┘
```

- The empty state uses `ContentUnavailableView` with the manual-entry, recipes, barcode and label actions (FR-036).
- The offline note and the missing-sources note are compact lines (`merged-search.md › States and notes`).

## Logging screen (FR-025, FR-026, FR-009a, A-06)

```
┌ ‹               Registra                  ┐  "Registra" = prominent confirmation action
│ Nutella                                     │
│ Ferrero · YAZIO                             │
│ Quantità  [ 1 ] [ porzione (15 g) ▾ ]       │
│ Pasto     [ Colazione ▾ ]                   │
│ ── 81 kcal · P 1 g · C 9 g · G 5 g ──────── │  live summary, read-only
│ Modifica valori                             │  pushes the full NutrientFields form
│ (if values are missing: only those fields, with ⚠, inline)  │
│ (if the source has newer values: comparison + "Aggiorna valori") │
│ Dati: Open Food Facts (ODbL) / YAZIO (fonte non ufficiale) │  one footnote line
└─────────────────────────────────────────────┘
```

- The same screen serves library foods, OFF and YAZIO results, barcode results and recipes (for recipes the quantity is in servings or grams).
- An online food is saved to the library on "Registra", not before.
- Default quantity: the first serving × 1, else 100 g or 100 ml.

## Barcode (FR-012d)

- The scanner overlay keeps a glass bar (it is the functional layer) with a single line, "Inquadra il codice", and the label-scan icon.
- Found → logging screen. Not found → `ContentUnavailableView` with "Scansiona etichetta" (prominent) and "Inserisci a mano". The code is attached automatically, so there is no copy-code step.

## Progress (A-01, A-22)

- The calorie chart labels the target line directly ("Obiettivo 2.000") and uses a dashed neutral line. Bars use the Energia ring colour. Both charts get an `accessibilityChartDescriptor` with a summary.
- The empty weight state is a `ContentUnavailableView` with a "Registra peso" button.
- The target proposal is a plain list section with a prominent "Applica" and "Ignora" (no material card, A-18).

## Settings and about (FR-012a, FR-012e, A-09, A-21)

- New row under "Dati": "Cerca anche su YAZIO", a toggle, on by default, with a one-line footer "Fonte non ufficiale: riceve solo il testo cercato."
- The about screen's privacy text lists both sources and what each receives; YAZIO is named as an unofficial source next to the OFF attribution.
- "Collega a Salute" (copy fix).

## Long text moved behind an info button (FR-016, A-15)

The screens are listed in audit A-15. Each footer becomes at most one line, plus an `info.circle` that opens a popover or sheet with the full text. These stay in full: privacy, the Health permission text, erase-all, and the "not medical advice" notice.

## Errors and feedback (FR-032, A-12)

- Field errors: a footnote row under the field, with `exclamationmark.triangle` and the `warning` role.
- Save failures: an `InlineFeedback` banner in the bottom safe-area inset, announced to VoiceOver.
- No alerts for common actions; the remaining alerts are erase-all and the below-floor target.

## Audit map

| Finding | Where it is fixed |
|---|---|
| A-01 | Progress |
| A-02, A-04 | Navigation, Add sheet |
| A-03, A-05 | Add sheet, `merged-search.md` |
| A-06 | Logging screen |
| A-07, A-10, A-11, A-13, A-14, A-17, A-20 | Diary |
| A-08 | research R7 (localisation) |
| A-09, A-21 | Settings and about |
| A-12 | Errors and feedback |
| A-15 | Long text behind info |
| A-16, A-24 | `symbols.md › Colour roles` |
| A-18, A-22 | Progress |
| A-19 | `symbols.md` (close / cancel) |
| A-23 | Dynamic Type pass (scanner capture button: `.font(.largeTitle)` with `imageScale(.large)`; recipe grams field: flexible width) |
