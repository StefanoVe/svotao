# Data model: Lock Screen Rings Widget

**Feature**: 007 | **Research**: [research.md](./research.md)

No SwiftData model, backup format or migration changes. One new value in the App Group defaults.

## Stored

| Key | Where | Value | Written by | Removed by |
|---|---|---|---|---|
| `health.activeEnergyReading` | App Group `UserDefaults` | JSON of `ActiveEnergyReading` | `ActiveEnergyProvider`, only when the measured day is today and the read succeeded | `EraseAllView.wipe()` |

It is not part of the backup and never leaves the device.

## `ActiveEnergyReading` (NutritionCore)

| Field | Type | Rule |
|---|---|---|
| `dayKey` | `String` | `yyyy-MM-dd` in the calendar's time zone, Gregorian |
| `kcal` | `Double` | `max(value, 0)`; not finite becomes 0 |

`kcal(on:calendar:)` returns `kcal` when the day key matches, otherwise 0.

## `DaySnapshot` (`Svotao/Intents/DaySnapshot.swift`)

| Field | Type | Note |
|---|---|---|
| `summary` | `DaySummary` | from `DaySummary.make` |
| `hasProfile` | `Bool` | `TargetRepository.profile() != nil` |
| `waterEnabled` | `Bool` | as today |
| `suggestions` | `[SuggestedFood]` | as today |

Computed, same names and types as today: `kcalEaten`, `kcalTarget` (`summary.budgetKcal` rounded to `Int?`), `protein`, `carbs`, `fat`, `proteinTarget`, `carbsTarget`, `fatTarget`, `waterMl`, `waterTargetMl`, `kcalLeft`.

## `SvotaoEntry` (`SvotaoWidgets/WidgetData.swift`)

| Field | Type | Note |
|---|---|---|
| `date` | `Date` | now, or the next midnight |
| `snapshot` | `DaySnapshot?` | `nil` = data could not be read |
| `isGalleryPreview` | `Bool` | default `false`; `context.isPreview` in `snapshot(for:in:)` |

## Widget state (first match wins)

| Condition | Shown |
|---|---|
| `redactionReasons` not empty | placeholder, "hidden" label |
| `isGalleryPreview` and (no snapshot or no profile) | sample rings: 50%, 25%, 75%, 100% |
| `snapshot == nil` or `!hasProfile` | placeholder, "unavailable" label |
| otherwise | rings from `summary` |

## `RingFill` (NutritionCore), from `MacroProgress`

`c` is the ring's `arcLength` in units (270° of its circle).

| `MacroProgress` | `RingFill` |
|---|---|
| `eaten <= 0`, or `.noTarget` | `.empty` |
| `.left(n)`, `n > 0` | `.partial(clamp(ringProgress, 2.5 / c, 1 - 2 / c))` |
| `.left(0)` | `.full` |
| `.over` | `.lapped(excess: clamp(ringProgress - 1, 5 / c, 1))` |
