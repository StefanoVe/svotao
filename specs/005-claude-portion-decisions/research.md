# Research: Claude decides the portion (005)

**Date**: 2026-12-19 | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md) | **Earlier research**: [004 research](../004-claude-meal-assistant/research.md)

Baseline (code of 2026-12-19, app 0.2.6): `AssistantEngine.resolve` runs interpret, search, choose. After choosing, `PortionResolver.resolve(claims[position], candidate:)` uses the candidate's first serving for serving or piece requests and otherwise the grams Claude guessed during interpretation, before seeing any record. The choose round sends candidates without servings. Estimates already return `portionGrams`.

## R1. One batched call after the choice

**Decision**: A new stage `decidingPortions` runs after candidate choice and before estimating. One `/chat` call carries every food that needs a decision, with the request context and each chosen record.

**Rationale**: FR-011 asks for one exchange. Foods in a request are few (usually 1-3); one call costs 2-3 s and one retry at most, while per-food calls multiply latency against the 60 s budget. Claude also sees the whole sentence, which helps ("una pizza e una birra").

**Alternatives considered**:
- One call per food. Rejected: latency scales with the number of foods and the retry doubles it.
- Merge the portion decision into the choose round. Rejected: the choice happens before the app knows which record wins when the selector decides without Claude (decisive ranking skips the choose round), so a merged round would not always run; it also would send servings of ten candidates.
- Decide in the interpret round with servings. Rejected: records are not found yet.

## R2. Claude decides also when the record has servings

**Decision**: Every food that is not stated in g or ml goes to the portion step, whether the record declares servings or not. The app does arithmetic on Claude's answer; when `servingUsed` names a sent serving, the app computes `quantity × serving grams` itself.

**Rationale**: Spec FR-001 and FR-005 say Claude sees all records and portions and picks the matching one; user story 2 scenario 2 needs a choice among several servings; scenario 1 of edge cases needs Claude to ignore an odd serving ("1 gram"). A script that takes `servings.first` cannot do that.

**Alternatives considered**:
- Claude only when no serving exists, script otherwise. Rejected: keeps the wrong-serving risk (first serving may be "1 g" or "100 g") and contradicts FR-005 and the user's direction.
- Trust Claude's `grams` always. Rejected: when a serving is used the declared weight is more reliable than a recomputed number; the app computes it and only checks consistency (R4).

## R3. Stated weights bypass Claude

**Decision**: A food whose interpreted unit is `g` or `ml` is resolved by the app as stated (quantity is the weight, `portionAssumed` false). It is not sent in the portions payload. If every food is stated, the step is skipped and no call is made.

**Rationale**: FR-004 says use it as stated; asking Claude adds latency and a chance to alter the number. The weight comes from the user's sentence as interpreted, which 004 already validates.

**Alternatives considered**: send all foods and let Claude confirm. Rejected: cost without benefit, and risk of Claude "correcting" a stated weight.

## R4. Answer shape and arithmetic checks

**Decision**: Answer `{"kind":"portions","portions":[{foodIndex, quantity, unit, grams, servingUsed, portionAssumed, reason}]}`. `grams` is the total weight (or volume) of the whole portion, quantity included. Validation (details in the portion contract): exactly one entry per sent food, positive quantity and grams within limits, known unit, `servingUsed` null or equal to a sent label, reason 1-160 characters, and consistency: with `servingUsed` the total must be within 10% of `quantity × serving grams` (the app then stores the exact product); with unit g or ml the total must equal quantity within 1%; with serving or piece and no `servingUsed`, `portionAssumed` must be true.

**Rationale**: FR-007 asks for validation of positive weight, plausible limits, known unit and consistent quantity and total. The existing limit for a portion is 5000 (`FoodDTO.validated`). A tolerance on serving arithmetic avoids retries for rounding while the app still owns the final number (FR-003).

**Alternatives considered**: strict equality. Rejected: causes needless retries on rounded weights. No consistency check. Rejected: lets "2 slices of 7 g = 300 g" through.

## R5. Portion to set is `portion == nil`

**Decision**: `RequestedFood.portion` becomes `RequestedPortion?`. `nil` means portion to set. `needsPortion` is derived. The engine's `canConfirmFoods` requires every kept food to have a portion. No new `FoodCardState` case.

**Rationale**: The type system then makes it impossible to log a missing portion or to apply 100 g by forgetting a branch (FR-008, SC-006). A separate state case would duplicate information that `portion` already carries and would have to be kept in sync with `.proposed` and `.estimate`.

**Alternatives considered**: a sentinel `RequestedPortion` with grams 0. Rejected: a number that can reach the logger by mistake. A new `FoodCardState.portionToSet`. Rejected: state transitions in `FoodCardState.successors` would grow and the card would lose its `.proposed` meaning for alternatives and removal.

## R6. The interpretation stops guessing weights the app trusts

**Decision**: `grams` stays a required key (so old fixtures decode) but is nullable: a number only when the user stated g or ml, otherwise `null`. The prompt says so. `InterpretedFood.grams` becomes `Double?`. `portionAssumed` in the interpretation now refers to the quantity (the user did not say how many). The app uses neither as a weight for serving or piece requests.

**Rationale**: The reported defect comes from trusting that guess. Removing it from the trusted path, and from the prompt, keeps one source of truth: the portions step. Keeping the key avoids a breaking shape change for a valid answer.

**Alternatives considered**: drop `grams` from the shape. Rejected for fixtures and for stated g/ml where Claude's parse of "ottanta grammi" is useful as a cross-check. Keep asking for a guess as a hint to the portions round. Rejected: anchors Claude on the pre-record number.

## R7. Estimates

**Decision**: The estimate round keeps `portionGrams` (grams of one portion) and gains an optional `reason` (1-160 characters). The estimate payload no longer sends a guessed `grams`. The food's portion is `quantity × portionGrams` for serving and piece, the stated amount for g and ml, always assumed except stated, with the reason shown.

**Rationale**: FR-006 requires an estimated weight with the "assumed" mark; Claude already estimates that weight in the same call that estimates nutrition, so no extra call is needed.

**Alternatives considered**: a portions call after the estimate. Rejected: extra latency, and the estimate answer already contains the number.

## R8. Alternatives and "Cerca ancora"

**Decision**: When the user picks another record, the engine runs a single-food portions call for it; the card shows a busy state. On failure the food becomes portion to set. A "Cerca ancora" result goes through the same path when the user picks one of the new candidates.

**Rationale**: A different record has different servings; keeping the previous number would break FR-005. Re-asking is the only way for Claude to reason about the new record.

**Alternatives considered**: keep the previous total grams when switching. Rejected: "Panino kebab" from another brand may have a declared piece weight. Always portion to set. Rejected: needless friction.

## R9. Failure never fails the request

**Decision**: Any bridge error at the portions step (`unreachable`, `unauthorized`, `failed`, invalid twice, budget spent) leaves every food of the batch with `portion == nil` and a `PortionFallback` (`bridgeUnavailable` or `invalidAnswer`), and the request moves on to estimating and proposals. Only cancellation stops it.

**Rationale**: FR-013 and the edge cases: the food is still proposed with the portion left to the user and a clear message. The record was already found; discarding it would waste the work.

**Alternatives considered**: fail the whole request like the interpret round. Rejected by FR-013.

## R10. Time budget

**Decision**: The portions call is charged to the same 60 s active work budget, with the usual 20 s per-call cap (30 s is only for the photo describe call), through `answer(...)`. The retry for an invalid answer uses the remaining budget. If no budget remains, the call is not made.

**Rationale**: Reuses the engine's accounting; worst case path is interpret 20 + choose 20 + portions 20 within 60 s, and estimates still run after only when budget remains (they already degrade to an error card).

**Alternatives considered**: a separate budget for portions. Rejected: breaks the 004 guarantee of 60 s of work per request.

## R11. Where reasons live

**Decision**: The reason is part of the answer, kept on `RequestedFood.portionReason` (transient). It is never stored in the SwiftData entry and not exported in the backup. After the user edits the portion, the reason and the assumed flag are cleared (user story 3, scenario 2).

**Rationale**: It explains an estimate shown before confirming; the logged entry holds grams, as today. A stored reason would need a store migration for little value.

**Alternatives considered**: store it in the entry note. Rejected: 004 does not write notes and the user would see an unrequested field.

## R12. PortionResolver after the change

**Decision**: `PortionResolver.resolve` is replaced by pure arithmetic: `stated(...)` for g and ml, `apply(_ decision, to servings)` for a validated decision, `perUnit(...)`, and the existing `edited(...)` which now also scales a decided piece by its per-unit weight. No default weight and no use of `servings.first`.

**Rationale**: FR-003 allows only arithmetic on Claude's numbers. The edit path keeps its role for the portion editor.

**Alternatives considered**: delete the type. Rejected: the edit path and unit conversion need a home, and `ProposalCardView` already uses `PortionResolver.edited`.

## R13. Photo requests

**Decision**: The portions payload uses the photo descriptions from the describe round (`ChooseContext.descriptions`), never the image again. The model is `sonnet` for photo origin and `haiku` for text, as the estimate round does.

**Rationale**: FR-001 asks for the photo description; 004 releases the photo after describing (privacy). A description of "a large plate" is enough for a weight.

**Alternatives considered**: resend the photo. Rejected: privacy and size.

## R14. Servings sent per record

**Decision**: Each sent record includes up to 8 servings `{label, grams}`, labels trimmed to 40 characters, weights above 0; the list is the record's merged servings (YAZIO, Open Food Facts `serving_quantity`, duplicates, library), as FR-014 keeps in force.

**Rationale**: Bounds the payload and the validation set; eight covers every YAZIO product seen.

**Alternatives considered**: no cap. Rejected: unbounded prompt.
