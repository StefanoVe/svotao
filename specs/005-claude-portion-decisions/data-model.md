# Data model: Claude decides the portion (005)

**Date**: 2026-12-19 | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

Nothing is persisted by this feature. No SwiftData model, no backup field and no defaults key changes. Everything below is transient, per assistant request, in `SvotaoKit/Sources/MealAssistant`.

## 1. New: PortionDecision (`PortionDecision.swift`)

Claude's validated answer for one food.

| Field | Type | Rule |
|---|---|---|
| `foodIndex` | Int | Equals the `index` of a food that was sent; exactly one decision per sent food |
| `quantity` | Double | Greater than 0, at most 5000 |
| `unit` | `PortionUnit` | `g`, `ml`, `serving` or `piece` |
| `grams` | Double | Total weight or volume of the whole portion, greater than 0, at most 5000. With `servingUsed` it must be within 10% of `quantity` × the serving grams. Without `servingUsed` and with unit `g` or `ml` it must be within 1% of `quantity` |
| `servingUsed` | String? | `nil`, or a label equal (ignoring case and spacing) to one sent serving; stored as the sent label |
| `portionAssumed` | Bool | Must be true when `servingUsed` is `nil` and the unit is `serving` or `piece` |
| `reason` | String | 1-160 characters after trimming, in the language of the request |

Static limits live in one `PortionLimits` enum in `PortionDecision.swift`: `maxQuantity = 5000`, `maxGrams = 5000`, `reasonLength = 1...160`, `servingTolerance = 0.10`, `statedTolerance = 0.01`, `servingsSent = 8`, `servingLabelLength = 40`. The 5000 limit is defined only there (`maxQuantity`, `maxGrams`), and the answer validation, the resolver and the estimate read it from there. The copy "Inserisci un peso tra 1 e 5000" in `FoodPortionSection.swift` repeats the number as text.

### PortionFallback

```text
enum PortionFallback: Equatable, Sendable {
    case bridgeUnavailable
    case invalidAnswer
}
```

Why a food has no portion. `bridgeUnavailable` covers `unreachable`, `unauthorized`, `failed` and an exhausted budget; `invalidAnswer` covers two invalid answers in a row.

## 2. Changed: RequestedPortion

Adds one field.

| Field | Type | Rule |
|---|---|---|
| `servingLabel` | String? | The label of the serving used, when the portion came from a declared serving. `nil` otherwise. Not logged; shown in the description when present |

`quantity`, `unit`, `grams`, `portionAssumed` unchanged. An initializer default keeps existing call sites valid.

## 3. Changed: RequestedFood

| Field | Before | After | Rule |
|---|---|---|---|
| `portion` | `RequestedPortion` | `RequestedPortion?` | `nil` is the portion to set state; never replaced by an automatic value |
| `portionReason` | none | `String?` | Claude's short reason; set with a decided or estimated portion; cleared when the user edits the portion |
| `portionFallback` | none | `PortionFallback?` | Set only when `portion == nil` because the step failed; `nil` when the food was never decided yet or after the user sets a portion |
| `needsPortion` | none | computed `Bool` | `portion == nil` |
| `amount` | none | `RequestedAmount?` | The interpreted quantity and unit; see section 8 |

Initializer: `portion` parameter becomes `RequestedPortion? = nil`; `portionReason`, `portionFallback` and `amount` default to `nil`. A food planned from the interpretation starts with `portion == nil` for serving and piece, and with the stated portion for g and ml.

A food gets a portion decision only when all three hold: it has a chosen record, its `amount` unit is `serving` or `piece`, and `portion == nil`. Foods stated in g or ml, and foods with no chosen record (they go to the estimate), are never sent to the portions step.

### Rules

| Event | Effect on `portion`, `portionReason`, `portionFallback` |
|---|---|
| planned from the interpretation, unit g or ml | portion = stated amount, not assumed, no reason |
| planned from the interpretation, unit serving or piece | portion `nil`, no fallback yet |
| portions step answers with a valid decision | portion from the decision (`PortionResolver.apply`), `portionAssumed` as answered, reason set, fallback cleared |
| portions step fails | portion stays `nil`, fallback set |
| estimate arrives for an unmatched food and the food has no portion | portion = quantity × `portionGrams`, assumed true, reason from the estimate when present. If that weight is above 5000 no portion is set and the reason and fallback stay as they were |
| user edits the portion | portion from `PortionResolver.edited`, then `RequestedFood.withEditedPortion` sets `portionAssumed` false, reason `nil`, fallback `nil` |
| user picks an alternative | the decided portion, its reason and its fallback are cleared, except a portion stated in g or ml, which is kept. A single-food decision then starts when the food still needs one; the card is busy until it returns |
| user rejects the chosen record | the chosen record, its estimate, the decided portion, its reason and its fallback are cleared, except a portion stated in g or ml, which is kept |
| "Cerca ancora" (new search for the food) | the chosen record and the estimate are cleared; `portion` is kept until an alternative is picked, and that pick clears it |

## 4. Changed: RequestStage

New case `decidingPortions`, active.

| From | To |
|---|---|
| `searching` | `choosing`, `decidingPortions`, `proposals`, `estimating` |
| `choosing` | `decidingPortions`, `proposals`, `estimating` |
| `decidingPortions` | `estimating`, `proposals` |
| `proposals` | `searching`, `choosing`, `decidingPortions`, `estimating`, `logging` |

`isActive` is true for `decidingPortions`. `failed` and `cancelled` are reachable from it like from any active stage.

Two labels show this stage. The stage label "Decido le porzioni…" (`AssistantContentView`) is shown while the request is in `decidingPortions`. In the card's "Quantità" section, each food in that stage with no portion yet shows the busy row "Calcolo la porzione…" (`FoodBusyIndicator`, identifier `portionBusy`). The thinking label in the UI is in [ui-contract.md](./contracts/ui-contract.md).

## 5. Changed: interpretation and estimate answers

| Type | Change |
|---|---|
| `InterpretedFood.quantity` | `Double?`: when present it is greater than 0 and at most 5000. Required for g and ml; `nil` is accepted for serving and piece |
| `InterpretedFood.grams` | `Double?`: when present it is greater than 0 and at most 5000. It is decoded and checked, but the portion is taken from `quantity` and `unit` only, never from `grams` |
| `InterpretedFood.portionAssumed` | now refers to the quantity (the user did not say how many) |
| `EstimateAnswer` | adds `reason: String?` (1-160 characters when present) |
| `PortionsAnswer` | new: `decisions: [PortionDecision]`, sorted by `foodIndex` |
| `Estimate` | adds `reason: String?` |

## 6. Changed: engine surface

| Member | Change |
|---|---|
| `canConfirmFoods` | delegates to `AssistantEngine.canConfirm(foods:)`: every kept food (not removed) is in `proposed` or `estimate` state and has a non-nil `portion`. With no kept food it is `false` |
| `decidePortion(foodIndex:)` | new, returns a `Task`. Runs only from `proposals`, for a food in `proposed` or `alternatives` state that has a chosen record, a `serving` or `piece` unit and no portion. Otherwise it returns an already finished task |
| `pickAlternative(foodIndex:candidateId:)` | returns `Task<Void, Never>?`: `nil` when the pick is refused. Otherwise it clears the decided portion (section 3) and returns the task of `decidePortion`, which is already finished when no decision is needed |

## 7. Unchanged

`FoodCardState`, `Candidate` (`SearchCandidate.servings` already carries the merged servings), `AssistantRequest.activeWorkBudget`, `DiaryEntry`, `Food`, backup, defaults.

## 8. Deviations as built

The code differs from sections 3, 5 and 6 in the points below. The code is the reference.

| Item | As built |
|---|---|
| `RequestedFood.amount` | new `RequestedAmount` (`quantity`, `unit`, `quantityAssumed`), not in the table of section 3. `quantity` is the interpreted quantity, or 1 when the user gave none; `quantityAssumed` is the interpreted `portionAssumed`. It is kept while `portion` is `nil`, and the decision step and the estimate read it |
| `RequestedAmount` | declared in `AssistantModels.swift`, next to `RequestedFood`. It is set once when the food is planned |
| `PortionFood` | new in `AssistantAnswers.swift`: `foodIndex` and `sentServings`. The sent servings are the chosen record's servings with weight above 0, the label trimmed and cut to 40 characters, empty labels dropped, and only the first 8 kept. The answer validator and the payload both use this list; `servingUsed` must match one of these servings |
| `PortionsAnswer` validation | exactly one entry per sent food: no duplicate or unknown `foodIndex`. `unit` must be `g`, `ml`, `serving` or `piece`; `quantity` and `grams` within the limits. With `servingUsed` the label must match a sent serving (ignoring case and spacing) and `grams` must be within 10%. Without it, `g` and `ml` must be within 1% of `quantity`, and `serving` or `piece` require `portionAssumed` true. Two invalid answers in a row mark every food of the batch with `invalidAnswer` |
| `PortionResolver` | the API as built: `stated(quantity:unit:)` returns a portion only for `g` and `ml` (grams = quantity, not assumed). `apply(_:to:)` turns a decision into a portion: with `servingUsed` the unit is always `serving`, grams = `quantity` × the sent serving's grams (Claude's `grams` is not used) and `servingLabel` is set, even when Claude answered `piece`. Without `servingUsed`, grams = `quantity` for `g` and `ml`, otherwise the decision's `grams`; unit and `portionAssumed` as answered. It returns `nil` when no sent serving matches the label. `perUnit(of:)` returns grams / quantity, or `nil` when the quantity is 0 or less. `edited(quantity:unit:perUnitGrams:)` returns a user portion with `portionAssumed` false: quantity greater than 0 and at most 5000; for `g` and `ml` grams = quantity; for other units grams = quantity × `perUnitGrams`, which needs a value greater than 0 and a result of at most 5000. There is no default weight and no fallback to the first serving |
| `pickAlternative` | returns `Task<Void, Never>?`: `nil` when the pick is refused, otherwise the task from `decidePortion`. A stated g or ml portion is kept on pick |
| `decidePortion(foodIndex:)` | returns `Task<Void, Never>`. Accepted from `alternatives` only when the food has a chosen record. Returns an already finished task when the food is not eligible. The request sent is the request text for a text input, or the photo description of that food for a photo |
| `reject` (section 3 rules) | clears the decided portion, its reason and its fallback, but keeps a portion stated in g or ml (`PortionResolver.stated`). Adds the rejected record to `rejectedIds` |
| `searchAgain` ("Cerca ancora") | the search result replaces the food's search data, clears the chosen record and the estimate, and keeps `portion`, reason and fallback. The food goes to `alternatives`, or to `error` when a source failed. The decided portion is replaced only by a later alternative pick |
| user-triggered estimate | fills a missing portion (`portion == nil`) with quantity × `portionGrams` for serving and piece, assumed, with the estimate reason, as the automatic estimate does. A portion already set is never replaced. `portionGrams` is validated to 1...2000 |
| `RequestedFood.withEditedPortion(_:)` | new pure method: sets the user's portion, `portionAssumed` false, clears reason and fallback. `AssistantSession` applies it to a user edit, and the views compute the value with `PortionResolver.edited` |
| `AssistantEngine.canConfirm(foods:)` | new `public static` function; `canConfirmFoods` delegates to it. A kept food needs `proposed` or `estimate` state and a non-nil `portion` |
| weight entry of the portion-to-set row | `FoodPortionSection` commits the typed weight on submit or when the field loses focus, through `PortionResolver.edited(quantity:unit:.g, perUnitGrams: nil)`. An empty field is ignored. A value outside the limits shows "Inserisci un peso tra 1 e 5000" and changes nothing |
