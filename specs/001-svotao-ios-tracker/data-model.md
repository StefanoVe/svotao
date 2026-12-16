# Data Model: Svotao

**Spec**: [spec.md](./spec.md) | **Research**: [research.md](./research.md)

All entities are stored locally (SwiftData, see research R2). Every entity has `id: UUID`, `createdAt` and `updatedAt`. Every UUID is stable and is used for export/import merging and for the HealthKit sync identifiers.

Units: mass in grams, volume in millilitres, energy in kcal, body weight in kg. Nutrition is always stored **per 100 g or 100 ml** (the `basis` field). Entry values are computed from it.

## Profile (singleton)

| Field | Type | Rules |
|---|---|---|
| sex | enum `female`, `male` | required (Mifflin-St Jeor) |
| birthDate | date | age 14–100 |
| heightCm | Double | 120–230 |
| activityLevel | enum `sedentary`, `light`, `moderate`, `active`, `veryActive` | factor 1.2 / 1.375 / 1.55 / 1.725 / 1.9 |
| goal | enum `lose`, `maintain`, `gain` | |
| weeklyRateKg | Double | 0 when `maintain`; 0.1–1.0 otherwise |
| useActiveEnergy | Bool | default `false` (FR-033) |
| healthKitEnabled | Bool | default `false` until the user grants permission |
| locale overrides | none | the device locale is used (FR-030) |

Relation: has many `TargetSet`.

The current body weight is the latest `WeightLog.kg` (there is no weight field in Profile). Onboarding creates the first `WeightLog` with `source = svotao`, and the targets (Mifflin-St Jeor, protein in g/kg) use that value.

## TargetSet

The history of targets. The current one is the latest with `effectiveFrom <= today`.

| Field | Type | Rules |
|---|---|---|
| effectiveFrom | date (day) | unique |
| kcal | Int | ≥ 1200 unless `belowFloorConfirmed` |
| proteinG, carbsG, fatG | Int | ≥ 0; macro kcal within ±5% of `kcal` |
| waterMl | Int | default 2000 |
| source | enum `computed`, `manual`, `adaptiveProposal` | |
| belowFloorConfirmed | Bool | |

## Food

| Field | Type | Rules |
|---|---|---|
| name | String | non-empty |
| brand | String? | |
| barcode | String? | digits only, 8–14; **unique** among foods |
| basis | enum `per100g`, `per100ml` | |
| nutrients | `Nutrients` (value) | see below |
| servings | [`Serving`] | `{ label, grams }`, grams > 0 |
| source | enum `openFoodFacts`, `labelScan`, `manual`, `aiEstimate`, `yazioImport`, `backupImport` | |
| offLastFetched | date? | set when `source == openFoodFacts` |
| isFavorite | Bool | |
| isArchived | Bool | archived foods are hidden from search but still referenced by entries |

**Nutrients** (value type): `kcal`, `kj?`, `fat`, `saturatedFat?`, `carbs`, `sugars?`, `fiber?`, `protein`, `salt?`. All are `Double ≥ 0` per basis. `kcal` is required. If only `kj` is known, kcal = kj / 4.184.

Validation:
- the value of every nutrient is ≤ 100 g per 100 g (except energy);
- saturatedFat ≤ fat and sugars ≤ carbs;
- energy consistency: |kcal − (4·carbs + 4·protein + 9·fat + 2·fiber)| / kcal ≤ 15%. When it fails, the food is saved with the flag `consistencyWarning = true`. Saving is still allowed (FR-008).

Rule (FR-010a): a product from OFF becomes a `Food` only when the user logs it or saves it, and from then on it is found offline. If a barcode already exists in the personal library, the personal version is used. Fetching a fresh copy from OFF creates a comparison view and never overwrites it silently (spec edge case).

## Recipe

| Field | Type | Rules |
|---|---|---|
| name | String | |
| ingredients | [`RecipeIngredient`] | `{ food → Food, grams }`, at least 1 |
| servings | Int | ≥ 1 |
| cookedWeightG | Double? | optional, for weight-based servings |

The nutrition per serving is derived from the ingredients and never stored. Logging a recipe creates one `DiaryEntry` with `recipe` set (US4-3).

## DiaryEntry

| Field | Type | Rules |
|---|---|---|
| day | date (local calendar day) | user-chosen, default today (spec edge case) |
| loggedAt | timestamp | |
| mealSlot | enum `breakfast`, `lunch`, `dinner`, `snack` | |
| food | Food? | exactly one of `food` or `recipe` |
| recipe | Recipe? | |
| quantity | Double | > 0 |
| unit | enum `g`, `ml`, `serving` | with `serving`: also stores `servingLabel` = the `Serving.label` (a name, not an index, so it survives reordering) |
| nutrientsSnapshot | `Nutrients` | absolute values for this entry, frozen at save time so later edits of the food don't rewrite history; recalculated if the user edits the entry |
| origin | enum `manual`, `search`, `barcode`, `labelScan`, `suggestion`, `copy`, `recurring`, `freeText`, `intent`, `import` | used to measure SC-003 |
| isEstimate | Bool | true for vague free-text portions (FR-021) |
| healthKitSyncVersion | Int | incremented on each edit (R7) |

State: an entry is created (confirmed) → edited* → deleted. There is no draft state in the store. AI proposals and recurring-meal cards are transient view models until the user confirms them (FR-021, FR-016).

## WaterLog

`day`, `loggedAt`, `ml > 0`, `origin`.

## WeightLog

`day`, `measuredAt`, `kg` (25–350), `source` (`svotao`, `healthKit`), `healthKitUUID?`. Unique per (`day`, `source = svotao`). A HealthKit weight on a day that already has a Svotao weight is not shown (FR-032).

## RecurringMeal

`name`, `mealSlot`, `weekdays` (bitmask Mon–Sun), `items` ([`{ food | recipe, quantity, unit }`]), `isActive`. Each occurrence produces a confirmation card. `lastConfirmedDay` prevents the same card from being shown twice.

## HabitPattern (derived, can be rebuilt)

A cache computed by `HabitEngine` from the last 28 days. It can be deleted and rebuilt at any time and is not exported.
`key` (a food/recipe id, or a hash of the meal group), `mealSlot`, `weekdayType` (`weekday`, `weekend`), `medianMinuteOfDay`, `score`, `lastSeen`.

## ReminderSettings

`mealRemindersEnabled`, `waterRemindersEnabled`, `weighInReminder` (weekday and time, or off), `quietHours`.

## AssistantSettings

`freeTextEnabled`, `diaryQuestionsEnabled`. Availability is read at runtime from the system model and not stored.

## ImportRecord

`kind` (`svotaoBackup`, `yazioGDPR`), `fileName`, `importedAt`, `counts` (`{ entity: imported }`), `skipped` ([`{ entity, reason, rawExcerpt }`]). It is shown after each import (US6-3, FR-031).

## Relationships (summary)

```text
Profile 1─* TargetSet
Food 1─* DiaryEntry        Recipe 1─* DiaryEntry
Recipe 1─* RecipeIngredient *─1 Food
RecurringMeal *─* Food/Recipe (by value items)
```

A food that is referenced by entries or recipes can't be deleted, only archived.
