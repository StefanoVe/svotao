# Implementation Plan: Claude decides the portion

**Branch**: `005-claude-portion-decisions` (no git branch is created; work happens on `main`, as for 003 and 004) | **Date**: 2026-12-19 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/005-claude-portion-decisions/spec.md`. Builds on `specs/004-claude-meal-assistant/` (engine, bridge contract, cards).

## Summary

Today the assistant asks Claude to guess the weight of a portion while it only reads the sentence, before any record is found. When the record has no serving, a deterministic script (`PortionResolver.resolve`) falls back to that guess. The guess is the cause of the 100 g logged for "Panino kebab".

This feature moves the decision to a new engine step, **deciding portions**, after the record of every food is chosen. One batched bridge call sends Claude the original request (or the photo descriptions), the chosen record's name, nutrition basis and every serving it declares. Claude answers a typed JSON `portions` object with quantity, unit, total weight, the serving used, an assumed flag and a short reason. The app validates it (one retry), then does arithmetic only. When the answer is missing or the bridge is down, the food enters a **portion to set** state: it cannot be logged until the user enters a portion, and 100 g is never applied.

**Technical approach** (see [research.md](./research.md)):

- New `RequestStage.decidingPortions` between choosing and estimating; one batched call (R1).
- Claude decides the portion for every food that is not stated in grams or millilitres, also when the record has servings (R2).
- New `PortionDecision` type and `AssistantAnswers.portions` with arithmetic consistency checks (R3, R4).
- `RequestedFood.portion` becomes optional; `nil` is the portion to set state (R5).
- The interpretation answer stops carrying a weight guess the app trusts: `grams` becomes null unless the user stated g or ml (R6).
- The estimate round returns the reason and the portion is `quantity × portionGrams` (R7).
- An alternative pick re-decides the portion for that one food (R8). "Cerca ancora" clears the chosen record and keeps the portion until an alternative is picked.
- Bridge down or budget spent at this step never fails the request (R9, R10).

## Technical Context

**Language/Version**: Swift 6.0 with `SWIFT_STRICT_CONCURRENCY: complete`, Xcode 27, iOS 27.0+, iPhone only.

**Primary Dependencies**: SwiftUI, SwiftData (not touched), Foundation `URLSession` through the existing `BridgeClient`. Local package `SvotaoKit` (`MealAssistant`, `FoodLookup`, `NutritionCore`). No new dependency.

**Storage**: none new. No SwiftData change, no backup change, no new defaults key. The portion decision is transient per request; the logged entry keeps its grams as today.

**Testing**: Swift Testing in `SvotaoKit/Tests/MealAssistantTests` run with `npx nx run svotao-ios:test-kit` (fake bridge transport and test clock). One UI flow test in `SvotaoUITests/ClaudeAssistantUITests` with a new scripted scenario, run once at the end (lean UI tests).

**Target Platform**: iOS 27.0+; SvotaoKit also builds for macOS 26 for host tests. Reference device: iPhone Air.

**Project Type**: mobile app (`apps/svotao-ios`) plus the local package `SvotaoKit`. Not part of `bun run release`; released with `scripts/ios-release.sh`.

**Performance Goals**: one extra bridge round of about 2-3 s with `haiku` (text) or `sonnet` (photo), inside the existing 60 s active work budget; text requests still show cards within 10 s for 90% of cases (004 SC-006).

**Constraints**:
- The bridge server is not changed; the existing `/chat` body is used as is ([contracts/portion-contract.md](./contracts/portion-contract.md)).
- FR-012: only request text, photo description, record name, brand, source, basis, per-100 nutrition and servings are sent; nothing from the diary or profile; the photo is never resent.
- No automatic 100 g anywhere; no fixed default weight in the app (FR-003, FR-008).
- No comments in any code or document (CLAUDE.md); Italian and English strings.
- Manual search and logging outside the assistant keep their behaviour.

**Scale/Scope**: 3 user stories, 14 FRs, 6 SCs; 1 new stage, 1 new answer type, about 12 source files, about 25 new tests.

## Constitution Check

No ratified constitution: `.specify/memory/constitution.md` is still the unfilled template. Project rules from `CLAUDE.md` applied instead:

| Rule | Status |
|---|---|
| Pure logic in `SvotaoKit`, host-tested with `test-kit` | Pass: decision types, prompts, validation, engine step and arithmetic live in `MealAssistant` |
| No comments in code or docs | Pass: enforced in every task prompt and in the quickstart check |
| Bridge address and password never in repo, fixtures or docs | Pass: placeholder `https://bridge.example` only; fixtures use scripted transport |
| Privacy of the assistant payload (004 FR-031) | Pass: payload fields listed in the portion contract section 5, no diary or profile data |
| Implementation delegated to Haiku subagents | Applies to the tasks phase |
| Standing release rule (bump `MARKETING_VERSION`, run `scripts/ios-release.sh`) | Applies after implementation, delegated to a Haiku subagent |
| Lean UI tests | Pass: one flow test, targeted runs between steps |

Re-check after design: no violation, no Complexity Tracking entry.

## Project Structure

### Documentation (this feature)

```text
specs/005-claude-portion-decisions/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── checklists/requirements.md
├── contracts/
│   ├── portion-contract.md
│   └── ui-contract.md
└── tasks.md             (created later by /speckit-tasks)
```

### Source Code (repository root)

```text
apps/svotao-ios/
├── SvotaoKit/
│   ├── Sources/MealAssistant/
│   │   ├── PortionDecision.swift          new: PortionDecision, PortionFallback, PortionLimits
│   │   ├── AssistantModels.swift          RequestStage.decidingPortions and transitions; RequestedFood.portion optional, portionReason, portionFallback, needsPortion; RequestedPortion.servingLabel
│   │   ├── AssistantAnswers.swift         PortionFood, PortionsAnswer, AssistantAnswers.portions(_:for:), InterpretedFood.grams optional, EstimateAnswer.reason
│   │   ├── AssistantPrompts.swift         portionsSystem, portionsRequest, PortionsPayload, interpret/describe prompts without trusted grams, estimate payload without grams, estimate reason
│   │   ├── AssistantEngine.swift          decidePortions step in resolve, single-food re-decision on alternative pick, estimate portion arithmetic, canConfirmFoods gate
│   │   └── PortionResolver.swift          reduced to stated weights, decisions applied to records, and the edit path
│   └── Tests/MealAssistantTests/
│       ├── AssistantEngineTests.swift     new tests (see Test plan); helper for portions answers
│       ├── AssistantAnswersTests.swift    portions validation tests
│       ├── PromptPayloadTests.swift       portions payload and privacy tests
│       ├── PortionResolverTests.swift     rewritten for the reduced resolver
│       ├── AssistantModelsTests.swift     stage transitions
│       └── AssistantCorpusTests.swift     corpus uses scripted portions answers
└── Svotao/
    ├── Features/ClaudeAssistant/
    │   ├── ProposalCardView.swift         portion to set state, assumed marker, reason line, busy state
    │   ├── MultiFoodRecapView.swift       same row states, OK disabled while any kept row needs a portion
    │   ├── AssistantSession.swift         optional portion handling, gating
    │   ├── AssistantLogger.swift          logs only rows with a portion
    │   └── AssistantContentView.swift     thinking label for the new stage
    ├── App/AssistantUITestSupport.swift   scripted scenarios for the portions round
    └── Resources/Localizable.xcstrings    new strings (it, en)
apps/svotao-ios/SvotaoUITests/ClaudeAssistantUITests.swift   one flow test: kebab portion to set and assumed
```

**Structure Decision**: all decision logic in the existing `MealAssistant` target so it is host-testable; the app layer only renders the states and gates logging. No new target and no new Package.swift change.

### Test plan (summary)

| Test | Where | Checks |
|---|---|---|
| Panino kebab, record without servings | `AssistantEngineTests` | fake bridge answers interpret, then portions with 300 g assumed; proposal has 300 g, `portionAssumed`, reason; the portions call carries the record with `servings: []` and the request text; no 100 g |
| Record with servings | `AssistantEngineTests` | "2 fette biscottate", record serving 7 g; answer `servingUsed` "fetta", quantity 2; portion 14 g from the record weight, not from Claude's `grams` |
| Several servings, Claude picks | `AssistantEngineTests` | the matching serving is used and its label kept |
| Stated weight | `AssistantEngineTests` | "80 g di pasta": no portions call at all when every food is stated; portion 80 g, not assumed |
| Mixed stated and unstated | `AssistantEngineTests` | the payload lists only the unstated food |
| Invalid answer retry | `AssistantEngineTests`, `AssistantAnswersTests` | first answer invalid, retry carries the note, second accepted; invalid twice gives portion to set for all, request still reaches proposals |
| Bridge failure at the step | `AssistantEngineTests` | unreachable, unauthorized, failed: proposals with `portion == nil` and the matching fallback; `canConfirmFoods` false; cancel is not a failure |
| Budget spent | `AssistantEngineTests` | no call, portion to set |
| Two foods, one call | `AssistantEngineTests` | exactly one portions call for two foods |
| Estimate path | `AssistantEngineTests` | estimated food portion is `quantity × portionGrams`, assumed, with the reason |
| Alternative pick | `AssistantEngineTests` | pick triggers one single-food call; failure leaves portion to set |
| Edit path | `PortionResolverTests` | edited grams clear assumed and reason; per-unit scaling of a decided piece |
| Photo | `AssistantEngineTests` | portions payload carries descriptions, never the image |
| Privacy | `PromptPayloadTests` | no diary or profile keys; servings capped |
| UI flow | `ClaudeAssistantUITests` | kebab card shows reason and "Porzione ipotizzata"; a failed portions round shows "Porzione da impostare" and OK is disabled until a weight is entered |

## Complexity Tracking

No constitution violations to justify.
