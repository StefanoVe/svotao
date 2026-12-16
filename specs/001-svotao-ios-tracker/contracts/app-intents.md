# Contract: App Intents, Shortcuts, Siri and widgets

FR-019. Intents are the single way to act from outside the app. Widgets and Siri phrases call the same intents.

## Intents

| Intent | Parameters | Result | Opens the app |
|---|---|---|---|
| `LogWaterIntent` | `amountMl: Int` (default 250, 50–2000) | dialog "Aggiunti N ml, oggi X / Y ml" | no |
| `LogFoodIntent` | `food: FoodEntity`, `quantity: Double?`, `unit: g, ml or serving?`, `mealSlot: MealSlot?` (default: slot from the current time) | dialog with the kcal added and the kcal left | no |
| `RepeatMealIntent` | `meal: MealSlot`, `fromDay: yesterday or the same weekday last week` | dialog with the items copied | no |
| `TodaySummaryIntent` | none | kcal eaten, kcal left, protein, carbs, fat, water | no |
| `OpenScannerIntent` | `mode: label or barcode` | opens the scanner | yes |

Rules:
- Every logging intent creates entries with `origin = intent` and writes to Health if it is enabled (FR-034).
- The quantity defaults to the food's first serving, or 100 g.
- If the food has no data for the requested unit, the intent asks for the quantity in grams.

## Entities

- `FoodEntity`: `id` (Food UUID) and `name`. Its query returns favourites, recents (last 30 days) and a string search over the personal library only. It never searches online.
- `MealSlot`: an `AppEnum` with the values colazione, pranzo, cena, spuntino (English names in `en`).

## App Shortcuts (phrases, `it` and `en`)

- "Aggiungi acqua in ${applicationName}" / "Log water in ${applicationName}"
- "Registra ${food} in ${applicationName}" / "Log ${food} in ${applicationName}"
- "Ripeti la colazione di ieri in ${applicationName}"
- "Quante calorie mi restano in ${applicationName}"

## Widgets

| Widget | Sizes | Content | Interactions |
|---|---|---|---|
| Today | small, medium, lock-screen circular and rectangular | kcal left as a ring, plus the macros (medium) | tap opens the diary |
| Quick log | medium | water +250 ml button; the top 2 suggestions from HabitEngine | buttons run `LogWaterIntent` and `LogFoodIntent` |

Widgets read the shared store in the App Group (research R2). The timeline is reloaded after every write to the diary.
