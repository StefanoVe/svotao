# Data Model: Diary UI Redesign (003)

**Date**: 2026-12-16 | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

## Persisted data: no change

**003 changes no SwiftData model, no stored field, and nothing in the backup or export format** (spec FR-024). The following stay byte-identical:

- `Svotao/Persistence/Models/Models.swift` and `SvotaoSchema.models`;
- `SvotaoKit/Sources/Portability/SvotaoBackup.swift` (`currentSchemaVersion` stays 1);
- `Svotao/Persistence/Repositories/Repositories.swift`.

There is no migration, no new `@Model` and no `UserDefaults` key. Every value below is **derived at render time** from these existing models (spec 001 `data-model.md`):

| Source model | Fields read by 003 |
|---|---|
| `DiaryEntry` | `id`, `day`, `loggedAt`, `mealSlot`, `nutrientsSnapshot`, `isEstimate`, `food?.id`, `recipe?.id`, `displayName` |
| `WaterLog` | `day`, `ml` |
| `TargetSet` | `effectiveFrom`, `kcal`, `proteinG`, `carbsG`, `fatG`, `waterMl` |
| `Profile` (via `ActiveEnergyProvider`, unchanged) | `useActiveEnergy`, `healthKitEnabled` |

The writes 003 triggers are all existing repository calls, unchanged:
- `DiaryRepository.delete` (swipe);
- `DiaryRepository.logWater` (water card);
- the existing sheets (`EntryEditView`, `CopyMealView`, `AddFoodSheet`, `TargetsView`), which do their own writes.

## Derived value types

All of these types live in **SvotaoKit › NutritionCore**. They are `public`, `Sendable` and `Equatable`, and their inputs are plain values with an injected `Calendar`. They carry **no user-facing strings**: the app formats them.

### `NutrientGoal` (enum)

`kcal`, `protein`, `carbs`, `fat`. This enum identifies a ring or tile. The app maps it to its colour asset (`RingEnergy`, `RingProtein`, `RingCarbs`, `RingFat`) and to its name.

### `MacroProgress`

The progress of one nutrient against its target for one day.

| Field | Type | Rule |
|---|---|---|
| `goal` | `NutrientGoal` | |
| `eaten` | `Double` | ≥ 0 (negative inputs clamp to 0) |
| `target` | `Double?` | `nil` when there is no `TargetSet`, or when the target is ≤ 0 |
| `state` | `ProgressState` | see below |
| `ringProgress` | `Double` | `0` when `target == nil`, else `min(max(eaten, 0) / target, 2)` |

`ProgressState`:
- `.noTarget(eaten: Int)`;
- `.left(Int)`;
- `.over(Int)`.

The values are whole kcal or grams. The comparison uses the **rounded** values: it is `.over(eatenR − targetR)` iff `eatenR > targetR`, and `.left(targetR − eatenR)` otherwise. This avoids "0 g over". Derived from: `eaten = Nutrients.total(entries.map(\.nutrientsSnapshot)).protein` (or `.carbs`, `.fat`, `.kcal`), and `target = TargetSet.proteinG` (and so on).

For the `kcal` goal, `target` is the **budget** (`DaySummary.budgetKcal`).

**Examples**:
- spec US1-1: 460 eaten against 1600 gives `.left(1140)`, ring 0.2875;
- US1-2: protein 34 g under gives `.left(34)`;
- US1-3: fat 14 g over gives `.over(14)`, ring > 1;
- edge case "very large": 12 500 against 1 600 gives the ring capped at 2.

### `DaySummary`

Everything the goal card, the tiles, the header status line and the breakdown need for one day.

| Field | Type | Derivation / rule |
|---|---|---|
| `day` | `Date` | start of day under the injected calendar |
| `totals` | `Nutrients` | `Nutrients.total(snapshots)`: unknown optionals count as 0 (existing behaviour) |
| `stated` | `Set<NutrientKey>` | keys among `saturatedFat`, `sugars`, `fiber` and `salt` that **at least one** snapshot states (`!= nil`). kcal, fat, carbs and protein are always included |
| `budgetKcal` | `Double?` | `TargetSet.kcal + activeEnergyKcal` when a target set exists and `kcal > 0`; otherwise `nil`. `activeEnergyKcal` is ≥ 0 and is 0 unless 001 FR-033 is on (the provider decides) |
| `kcal` | `MacroProgress` | goal `.kcal`, target `budgetKcal` |
| `protein`, `carbs`, `fat` | `MacroProgress` | targets from `TargetSet.proteinG` / `carbsG` / `fatG` (nil if ≤ 0 or there is no set) |
| `waterMl` | `Int` | the sum of `WaterLog.ml` on the day, ≥ 0 |
| `waterTargetMl` | `Int` | `TargetSet.waterMl`, or 2000 when there is no set (same default as today) |
| `waterFill` | `Double` | `min(waterMl / max(waterTargetMl, 1), 1)` |
| `entryCount` | `Int` | the number of entries on the day |
| `hasEntries` | `Bool` | `entryCount > 0` |
| `status` | `DayStatus` | `.left(Int)` or `.over(Int)` from `kcal.state`, or `.noTarget(eatenKcal: Int)` |

**Factory**:

```text
DaySummary.make(day:, snapshots: [Nutrients], target: TargetValues?, activeEnergyKcal:, waterMl:, calendar:)
```

`TargetValues` is a plain struct (`kcal`, `proteinG`, `carbsG`, `fatG`, `waterMl`) that the app builds from `TargetSet`, so SvotaoKit has no SwiftData dependency.

**Display rule for the "—"** (FR-026, US6-3): the breakdown shows `totals[key]` when `stated.contains(key)` and "—" otherwise.

### `WeekStrip` / `DayChip`

`WeekStrip` is a namespace of pure functions:

| Function | Rule |
|---|---|
| `weekStart(containing:calendar:) -> Date` | the start of `calendar.dateInterval(of: .weekOfYear, for:)`, honouring `calendar.firstWeekday` |
| `days(weekStart:calendar:) -> [Date]` | exactly 7 start-of-day dates, from `calendar.date(byAdding: .day, value: i, …)` (correct over DST) |
| `weekStart(offset:from:calendar:) -> Date` | `byAdding: .weekOfYear`. Any offset is valid (no range limit, FR-013) |
| `offset(of:from:calendar:) -> Int` | the whole weeks between two week starts |
| `titleKind(for:today:calendar:) -> DayTitleKind` | `.today`, `.yesterday` or `.other` |
| `markedDays(entryDays:calendar:) -> Set<Date>` | the start of day of every input |

`DayChip` is the value one chip renders:

| Field | Type | Rule |
|---|---|---|
| `date` | `Date` | start of day |
| `isSelected` | `Bool` | `date == selectedDay` |
| `isToday` | `Bool` | `date == today` (today is refreshed on appear, on activation and at midnight; it is not stored) |
| `hasEntries` | `Bool` | `markedDays.contains(date)`, true iff the day has at least 1 entry (FR-009) |
| `isFuture` | `Bool` | `date > today`. Informational only; future days stay selectable and editable (US2-8) |

**Validation**: `days` always returns 7 distinct, increasing dates, and the first has `weekday == calendar.firstWeekday`.

**App side**: each week page fetches only the `day` values in `[weekStart, weekStart + 7 days)` (research R4) and passes them to `markedDays`.

### `MealCardSummary` and `ThumbnailItem`

The values one meal card renders for one `MealSlot` on one day.

| Field | Type | Rule |
|---|---|---|
| `slot` | `MealSlot` | |
| `kcal` | `Int` | the rounded sum of `nutrientsSnapshot.kcal` over **all** the slot's entries (FR-014, US3-2) |
| `entryCount` | `Int` | all entries; decides whether the card can expand (FR-016, FR-018) |
| `distinctFoodCount` | `Int` | the number of distinct `identity` values; used for VoiceOver "N alimenti" |
| `thumbnails` | `[ThumbnailItem]` | the first **3** distinct items in `loggedAt` order |
| `overflowCount` | `Int` | `max(distinctFoodCount − 3, 0)`. The "+N" disc is shown iff it is > 0 (US3-3) |

**Factory**: `MealCardSummary.make(slot:, items: [MealItemInput])`. `MealItemInput` is `(identity: UUID, name: String, kcal: Double, loggedAt: Date)`, which the app builds from `DiaryEntry`. The identity is `food?.id ?? recipe?.id ?? entry.id`.

`ThumbnailItem`:

| Field | Type | Rule |
|---|---|---|
| `identity` | `UUID` | food, recipe or entry id |
| `monogram` | `Monogram` | see below |

### `Monogram` (thumbnail fallback)

| Field | Type | Rule |
|---|---|---|
| `initial` | `String?` | the first `Character` of the name where `isLetter`, uppercased with the locale; `nil` when there is none, and then the app shows the SF Symbol `fork.knife` |
| `paletteIndex` | `Int` | `FNV-1a-64(uuid bytes) % paletteCount`; deterministic across launches and devices, never `hashValue` (research R9). Always in `0..<paletteCount` |

`Monogram.make(name:identity:paletteCount:locale:)`. The app owns the palette (6 system colours, research R9). SvotaoKit only picks the index.

**Validation**: the same `identity` gives the same index; `paletteCount` must be ≥ 1 (enforced with a precondition).

### `BreakdownRow` (app side, built from `DaySummary`)

The Daily Breakdown is a fixed list. Its order is: the gauge (kcal), protein, carbs, fat, water, saturated fat, sugars, fibre, salt.

| Field | Type | Rule |
|---|---|---|
| `key` | `NutrientKey` or `.water` | |
| `value` | `Double?` | `nil` means "—" (not stated by any entry); macros and kcal are never nil |
| `target` | `Double?` | macros, kcal and water only; `nil` means "no target", and the row shows the value alone |
| `unit` | `g` / `kcal` / `ml` | |
| `colourRole` | ring colour or none | the macros and kcal use their ring colour; the others have none (FR-028: no good/bad colour) |

`BreakdownRow` has no logic beyond reading `DaySummary`, so it lives in the view file and is not in SvotaoKit.

### UI-only state (not persisted)

| State | Owner | Lifetime |
|---|---|---|
| `selectedDay: Date` | `RootView` (existing, untouched), passed as a binding | the app session |
| `today: Date` | `DiaryDayView` `@State` (**outside** the `.id(day)` boundary), passed to the strip | refreshed on appear, on `scenePhase == .active` and on `.NSCalendarDayChanged` |
| `visibleWeekOffset: Int?`, `anchorWeekStart: Date` | `DiaryDayView` `@State` (outside the boundary), bindings into the strip | survive chip taps; re-anchored on calendar pick and on "Oggi" |
| `activeEnergyKcal: Double` | `DiaryDayView` `@State`, loaded by `.task(id: day)` | one value for the subtitle, the goal card and the Breakdown |
| `expanded: Set<MealSlot>` | `DiaryDayContent` `@State` (**inside** the `.id(day)` boundary) | starts empty, resets on day change (FR-018) |
| `addingSlot: MealSlot?`, `copying: MealSlot?`, `editing: DiaryEntry?` | `DiaryDayContent` `@State` | the sheet presentation (the toolbar "+" sheet stays in `DiaryDayView`, unchanged) |

## Backup and export check

- No field is added, removed or reinterpreted, so `BackupMapper.swift` and `SvotaoBackup.swift` are unaffected, and the round-trip tests (`PortabilityTests/ExportRoundTripTests.swift`) need no change.
- The widgets (`SvotaoWidgets`) and the intents read the same models and are unaffected.
- **No schema or backup change is needed.** Nothing in this feature requires one. If an implementation task ever proposes one, it violates FR-024 and must stop and be escalated.
