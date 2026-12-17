# Contract: Diary day screen and Daily Breakdown (UI)

**Feature**: 003 | **Spec**: [../spec.md](../spec.md) | **Research**: [../research.md](../research.md) | **Data model**: [../data-model.md](../data-model.md)

This contract covers the screens, components, states, VoiceOver labels, accessibility identifiers and strings that 003 delivers. It is the reference for implementation, UI tests and the `apple-design` review.

Symbols and colour roles follow 002 [`contracts/symbols.md`](../../002-ui-simplify-food-search/contracts/symbols.md). 003 **uses** that contract and does not amend it (FR-036).

## 1. Diary day screen

### Layout (top to bottom, iPhone, default text size)

```text
┌ Nav bar (system Liquid Glass) ─────────────────────────┐
│ [Oggi]*                         [16 dic 2026 ▾] [ + ]  │  * only when another day is selected
│ Oggi                                    ← large title   │  "+" = 002 toolbar item (diary.addFood), untouched
│ 1140 kcal rimaste                      ← subtitle       │
├─ light accent tint fades to background behind ↑ and ↓ ─┤
│  lun  mar  mer  gio  ven  sab  dom                      │  week strip (pages by week)
│  14   15   16   17   18   19   20                       │  selected = filled; today = outlined
│   •         •                                           │  marker dot = has entries
├ goal card (NavigationLink ›) ──────────────────────────┤
│ ◔  460 / 1600 kcal                                  ›  │
│    1140 kcal rimaste                                    │
├ tiles ─────────────────────────────────────────────────┤
│ ◔ 34 g      │ ◔ 120 g     │ ◕ 14 g ⓘ                    │  ⓘ = exclamationmark.circle.fill (Warning)
│ rimasti     │ rimasti     │ oltre                       │
│ Proteine    │ Carboidrati │ Grassi                      │
├ water card ────────────────────────────────────────────┤
│ 💧 500 / 2000 ml  ▓▓▓░░░░░░░   [+250 ml]  (⋯)           │
├ SuggestionsSection (unchanged, only if any) ───────────┤
├ RecurringCardsSection (unchanged, only if any) ────────┤
├ meal card ─────────────────────────────────────────────┤
│ Colazione  320 kcal   (Y)(P)(M)+2  ⌄       (⋯)  (+)    │  collapsed by default
├ meal card (expanded) ──────────────────────────────────┤
│ Pranzo     640 kcal   (Y)(R)       ⌃       (⋯)  (+)    │
│   Yogurt greco · 170 g                       100 kcal  │  EntryRow (unchanged); tap = edit; swipe = Elimina
│   Riso basmati · 80 g                        540 kcal  │
├────────────────────────────────────────────────────────┤
│ Cena       0 kcal                          (⋯)  (+)    │  empty: no thumbnails, no chevron, no helper text
│ Spuntino   0 kcal                          (⋯)  (+)    │
└ System tab bar (RootView, untouched) ──────────────────┘
```

The container is a `List` with `.listStyle(.insetGrouped)`, `.scrollContentBackground(.hidden)` and the tint background (research R6). Each block is a `Section`.

### Toolbar

| Item | Placement | Built with | Id | Visibility |
|---|---|---|---|---|
| Today | `.topBarLeading` | text `Button` styled like `SvotaoButton(.today)`, key `diary.today` ("Oggi"; § Strings) | `diary.today` | only when `selectedDay != today` |
| Calendar | `.topBarTrailing` | `DatePicker("Scegli il giorno", selection:, displayedComponents: .date)`, compact, `.labelsHidden()` | `diary.calendar` | always |
| Add (002-owned) | `.topBarTrailing` | **existing code, unchanged**: `SvotaoButton(.add)` with `accessibilityLabel("Aggiungi alimento")` | `diary.addFood` | always |

The previous-day and next-day chevrons are removed.

### Header

- **Title**: `.navigationTitle`, large display mode:
  - "Oggi" / "Today";
  - "Ieri" / "Yesterday";
  - otherwise a date with `.dateTime.weekday(.abbreviated).day().month(.abbreviated)`.
- **Status**: `.navigationSubtitle`. It falls back to a first content row if the verify step fails (research R6).

| `DayStatus` | it | en |
|---|---|---|
| `.left(n)` | "{n} kcal rimaste" | "{n} kcal left" |
| `.over(n)` | "{n} kcal oltre l'obiettivo" | "{n} kcal over target" |
| `.noTarget(n)` | "{n} kcal mangiate" | "{n} kcal eaten" |

- **Tint**: shown when Reduce Transparency is off **and** Increase Contrast is off. Otherwise the background is the plain `systemGroupedBackground`.

### Week strip

| State | Visual | VoiceOver |
|---|---|---|
| default | weekday (`.caption`), number (`.body`, monospaced) | "{weekday wide} {day}" |
| today, not selected | 1.5 pt accent outline | + ", oggi" / ", today" |
| selected | filled accent capsule, white bold text | trait `.isSelected` |
| has entries | dot under the number (`.secondary`; white on selected) | + ", ha voci" / ", has entries" |

- **Interactions**:
  - tap a chip: select that day (`selectedDay = date`);
  - drag horizontally: page to the previous or next week, while the selection stays (FR-011);
  - "Oggi" or a calendar pick: select the day and page to its week.
- **At ≥ `.accessibility1`**: one continuous, horizontally scrolling row of day chips that grow with the text.
- **Ids**: `diary.weekStrip` on the container, `diary.day.<yyyy-MM-dd>` on each chip (`en_US_POSIX`, Gregorian).

### Goal card

- **Row**: a `NavigationLink` to the Daily Breakdown. Id `diary.goalCard`.

| State | Visible | VoiceOver (one element) |
|---|---|---|
| under or at budget | ring + "{eaten} / {budget} kcal" + "{n} kcal rimaste" | "Calorie, {eaten} su {budget}, {n} rimaste" / "Calories, {eaten} of {budget}, {n} left" |
| over | ring with second lap + "{eaten} / {budget} kcal" + ⓘ "{n} kcal oltre" | "Calorie, {eaten} su {budget}, {n} oltre l'obiettivo" / "Calories, {eaten} of {budget}, {n} over target" |
| no target | empty ring + "{eaten} kcal" + "Completa il profilo per vedere gli obiettivi." (existing string) | "Calorie, {eaten} mangiate" / "Calories, {eaten} eaten" |

- **Hint**: "Apre il dettaglio del giorno" / "Opens the daily breakdown".

### Macro tiles

- **Ids**: `diary.macro.protein`, `diary.macro.carbs`, `diary.macro.fat`.

| State | Visible | VoiceOver |
|---|---|---|
| left | ring + "{n} g" + "rimasti" | "Proteine, {n} grammi rimasti" / "Protein, {n} grams left" |
| over | ring with second lap + "{n} g" + ⓘ "oltre" | "Grassi, {n} grammi oltre l'obiettivo" / "Fat, {n} grams over target" |
| no or zero target | empty ring + "{eaten} g" | "Carboidrati, {eaten} grammi" / "Carbohydrates, {eaten} grams" |

- **Layout**: 3 equal columns. At ≥ `.accessibility1`, they stack vertically.
- **Names**: the nutrient names "Proteine", "Carboidrati" and "Grassi" already exist in the code. 003 uses them through new keys only if the existing literal strings can't be reused as is. Either way, the en values are "Protein", "Carbohydrates" and "Fat" for 003's tiles (see § Strings).

### Water card

- **Ids**: `diary.water`, `diary.water.add250`, `diary.water.custom`.
- **Content**: `drop.fill` + "{ml} / {target} ml" + a linear `ProgressView` (accent).
- **"+250 ml"**: a bordered button. Its label is "Aggiungi 250 ml" / "Add 250 ml".
- **Custom amount**: `SvotaoButton(.more)`, with today's accessibility label "Quantità personalizzata" kept. It opens the **existing** alert "Acqua (ml)" with a TextField and "Aggiungi"/"Annulla", whose behaviour is unchanged.
- **VoiceOver** for the summary: "Acqua, {ml} su {target} millilitri" / "Water, {ml} of {target} millilitres".

### Meal card

| Part | Built with | Id | Notes |
|---|---|---|---|
| Header toggle area | `Button` (borderless) | `diary.meal.<slot>` | name, kcal, thumbnail stack, chevron; toggles only if `entryCount > 0` |
| Menu | `Menu` labelled `Label(SvotaoAction.more)` with `AdaptiveLabelStyle` | `diary.meal.<slot>.menu` | the only item is `SvotaoAction.copyFromDay` "Copia da un altro giorno"; the same item is in `.contextMenu` on the header |
| Add | `SvotaoButton(.addToMeal)` | **`diary.addMeal.<slot>`** (kept, used by 002 tests) | accessibility label "Aggiungi a {pasto}"; presents `AddFoodSheet(day:slot:)` |
| Entry rows (expanded) | existing `Button { editing = entry } label: { EntryRow(entry:) }` with `.swipeActions { Button("Elimina", role: .destructive) … }` | `diary.entry` | unchanged behaviour (FR-020) |

- `<slot>` is `MealSlot.rawValue`: `breakfast`, `lunch`, `dinner` or `snack`.
- **Header VoiceOver**: "{pasto}, {kcal} kcal, {n} alimenti" / "{meal}, {kcal} kcal, {n} foods", with plural variants.
  - The value is "espanso"/"compresso" ("expanded"/"collapsed") only when there are entries.
  - The hint is "Mostra o nasconde le voci" / "Shows or hides the entries".
- **Thumbnail stack**: at most 3 discs plus a "+N" disc. Each disc shows the initial or `fork.knife` on a palette colour at 22%. The stack is hidden from VoiceOver.
- **States**:
  - **empty**: name, "0 kcal", menu and "+" only;
  - **collapsed**: header only, with the chevron pointing down;
  - **expanded**: header with the chevron pointing up, then the entry rows.
  
  Every card starts collapsed and all reset to collapsed on a day change (FR-018).

### Sheets presented from the Diary (all existing, unchanged)

| Trigger | Sheet |
|---|---|
| Toolbar "+" (002) | `AddFoodSheet(day:)` |
| Meal "+" | `AddFoodSheet(day:slot:)` |
| Entry tap | `EntryEditView(entry:)` |
| Menu or long press › Copia da un altro giorno | `NavigationStack { CopyMealView(day:slot:) }` |
| Water custom amount | the existing alert |

## 2. Daily Breakdown

- **Navigation**: a push from the goal card, title "Dettaglio del giorno" / "Daily breakdown", with the day's short date as the subtitle. Id `breakdown.screen`.
- **Toolbar**: a trailing `NavigationLink { TargetsView() }` with `Label(SvotaoAction.edit)` (pencil) and `AdaptiveLabelStyle`. Its accessibility label is "Modifica obiettivi" / "Edit targets", and its id is `breakdown.editTargets`. `TargetsView` is unchanged.

| Section | Row | Visible | Id |
|---|---|---|---|
| Gauge | calorie ring ~160 pt | centre "{eaten}" + "di {budget} kcal" / "of {budget} kcal"; over: ⓘ "{n} kcal oltre l'obiettivo" | `breakdown.gauge` |
| Macronutrienti / Macronutrients | protein, carbs, fat | colour dot (decorative) + name + "{eaten} / {target} g", or "{eaten} g" without a target | `breakdown.row.protein`, `.carbs`, `.fat` |
| Acqua / Water | water | "{ml} / {target} ml" | `breakdown.row.water` |
| Altri valori / Other values | saturated fat, sugars, fibre, salt | "{value} g", or "—" when no entry states it | `breakdown.row.saturatedFat`, `.sugars`, `.fiber`, `.salt` |

- **Gauge VoiceOver**: "Calorie, {eaten} su {budget}" / "Calories, {eaten} of {budget}" (`gauges.md › Best practices`: the value and the endpoint).
- **"—" VoiceOver**: "non indicato" / "not stated".
- **Never**: a score, grade, rating, red/green or good/bad wording (FR-028).

## 3. Accessibility and appearance requirements (all screens above)

- Dynamic Type text styles only. Numbers use `.monospacedDigit()` and are never scaled down. Nothing is clipped at `accessibility5` (FR-030).
- Every hit target is ≥ 44 × 44 pt.
- Light and dark appearance use semantic colours and the `Ring*` and `Warning` assets only. There are no hard-coded `.orange`, `.yellow`, `.blue` or `.red` meanings in 003's files.
- Reduce Motion: there are no ring, fill, strip or expansion animations (FR-032).
- Reduce Transparency or Increase Contrast: no tint gradient (FR-001).
- Right-to-left: the stacks and the strip mirror, and digits are not reversed.

## 4. Strings (new keys, it source → en)

The format specifiers are those Swift generates for `Int` (`%lld`) and `String` (`%@`). **Visible** numbers are interpolated with `format: .number` so they follow the device number format (it_IT "2150" and "12.500", en_US "2,150" and "12,500"), which generates `%@` keys. Corrected 2026-12-17: it_IT does not group 4-digit numbers; only 5 or more digits are grouped. Labels that only VoiceOver reads use `%lld` (research R15). Every key is added to `Svotao/Resources/Localizable.xcstrings` with `en` in the `translated` state. The final key spelling must match the code exactly (research R15).

| it (key) | en |
|---|---|
| `diary.today` (default "Oggi") | Today |
| Ieri | Yesterday |
| %@ kcal rimaste | %@ kcal left |
| %@ kcal oltre l'obiettivo | %@ kcal over target |
| %@ kcal mangiate | %@ kcal eaten |
| rimasti | left |
| rimaste | left |
| oltre | over |
| `diary.nutrient.protein` (default "Proteine") | Protein |
| `diary.nutrient.carbs` (default "Carboidrati") | Carbohydrates |
| `diary.nutrient.fat` (default "Grassi") | Fat |
| `diary.calendar` (default "Scegli il giorno") | Choose day |
| ha voci | has entries |
| oggi | today |
| Calorie, %lld su %lld, %lld rimaste | Calories, %lld of %lld, %lld left |
| Calorie, %lld su %lld, %lld oltre l'obiettivo | Calories, %lld of %lld, %lld over target |
| Calorie, %lld mangiate | Calories, %lld eaten |
| Calorie, %lld su %lld | Calories, %lld of %lld |
| %@, %lld grammi rimasti | %@, %lld grams left |
| %@, %lld grammi oltre l'obiettivo | %@, %lld grams over target |
| %@, %lld grammi | %@, %lld grams |
| Apre il dettaglio del giorno | Opens the daily breakdown |
| Acqua, %lld su %lld millilitri | Water, %lld of %lld millilitres |
| Aggiungi 250 ml | Add 250 ml |
| %@, %lld kcal, %lld alimenti *(plural on the last arg: alimento / alimenti)* | %@, %lld kcal, %lld foods *(food / foods)* |
| espanso | expanded |
| compresso | collapsed |
| Mostra o nasconde le voci | Shows or hides the entries |
| Aggiungi a %@ | Add to %@ |
| Dettaglio del giorno | Daily breakdown |
| di %@ kcal | of %@ kcal |
| Macronutrienti | Macronutrients |
| Altri valori | Other values |
| Grassi saturi | Saturated fat |
| Zuccheri | Sugars |
| Fibre | Fibre |
| Sale | Salt |
| non indicato | not stated |
| Modifica obiettivi | Edit targets |

**Notes**:
- "Oggi", "Scegli il giorno", "Proteine", "Carboidrati" and "Grassi" already exist as literal keys in shared code (`SvotaoAction`, `DayRings`, `TargetsView`). Adding an `en` value to those keys would also translate 002-owned screens, which is a side effect against FR-036.
  - 003 therefore uses the **distinct keys** `diary.today`, `diary.calendar`, `diary.nutrient.protein`, `diary.nutrient.carbs` and `diary.nutrient.fat`, each with an Italian `defaultValue`, for example `String(localized: "diary.today", defaultValue: "Oggi")`.
  - **Consequence**: the "Oggi" toolbar button can't be a plain `SvotaoButton(.today)`, because that would use the shared key. It is a `Button` with the same text-only look and `accessibilityShowsLargeContentViewer()`, using `diary.today`. This keeps the `symbols.md` rendering without editing `SvotaoAction.swift`.
  - The compact `DatePicker`'s accessibility label uses `diary.calendar`.
  - Every other key above is new and unique to 003.
- Meal names ("Colazione", …), "Elimina", "Completa il profilo per vedere gli obiettivi." and the suggestion and recurring blocks are **existing** strings. 003 does not translate them (research R15, known limit).

## 5. Out of contract (explicitly not delivered)

- Undo of deletes; duplicate or move on swipe or long press; a merged suggestions block. These belong to 002 US3, which was skipped. 003 does not add them (FR-020, FR-021).
- Pictures for foods (FR-017), a camera screen, a score of any kind, avatars, a bell, a greeting by name (Assumptions).
- Any change to the tab bar, `RootView`, Add, search, the logging screen, the scanner, Progress, Onboarding or Settings (FR-023, FR-036).
