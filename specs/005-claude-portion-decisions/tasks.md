---
description: "Task list for feature 005: Claude decides the portion"
---

# Tasks: Claude decides the portion

**Input**: Design documents from `specs/005-claude-portion-decisions/`: plan.md, spec.md (3 user stories, FR-001 – FR-014, SC-001 – SC-006), research.md (R1–R14), data-model.md, contracts/portion-contract.md, contracts/ui-contract.md, quickstart.md (Q1–Q6). `.specify/memory/constitution.md` is an unfilled template and is ignored. Builds on `specs/004-claude-meal-assistant/`; every 004 requirement stays in force unless 005 changes it.

**Tests**: included (plan.md › Test plan). Unit tests for pure logic live in SvotaoKit (Swift Testing, host tests). UI tests are **lean**: exactly one XCUITest flow for the whole feature, in `apps/svotao-ios/SvotaoUITests/ClaudeAssistantUITests.swift`, with a scripted in-process bridge. Inside each phase, every test task comes before the implementation it covers: run it and check that it fails (or does not compile yet). Each phase ends with a **targeted** test run; the full suite runs once, in the Polish phase.

**Organization**: Setup, Foundational, one phase per user story in priority order US1 (P1), US2 (P1), US3 (P2), then Polish. Paths are relative to the repository root; `apps/svotao-ios/` is written in full.

**Execution**: per CLAUDE.md, every implementation task (code, tests, config, strings) is run by a **Haiku** subagent (`model: "haiku"`). The subagent prompt must repeat the "Rules that apply to EVERY task" below, including the no-comments rule.

## Format: `- [ ] T### [P?] [US#?] Description with file path`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[US#]**: user story from spec.md, used only in story phases
- `data-model.md` `Entity.field` points to a constrained field. The task implements the rule as written there. The task text cites it and does not copy it.
- Contracts and research are cited by section or id (for example "portion-contract.md §5", "R4").
- Commands, all from the repository root:
  - `npx nx run svotao-ios:generate` (after adding files or changing `project.yml`; run it before `build` or `test`)
  - `npx nx run svotao-ios:test-kit` (all SvotaoKit host tests)
  - `swift test --package-path apps/svotao-ios/SvotaoKit --filter <SuiteName>` (targeted SvotaoKit run)
  - `npx nx run svotao-ios:build`
  - targeted app test: `cd apps/svotao-ios && xcodebuild test -project Svotao.xcodeproj -scheme Svotao -destination 'platform=iOS Simulator,name=iPhone Air' CODE_SIGNING_ALLOWED=NO -only-testing:<Target>/<Suite>/<test>`
  - `npx nx run svotao-ios:test` (full app suite, Polish phase only)

## Rules that apply to EVERY task

- **No code comments**: never write a comment in any language or file type (Swift, JSON, YAML, strings). No `//`, `///`, `/* */`, `// MARK:`, `#` and HTML comment markers. Names and small functions explain the code. If you touch an existing comment, delete it. Only tool-required lines (`// swift-tools-version`) stay. Every task that touches code carries this rule.
- **Public repository**: no real bridge address and no password anywhere in code, fixtures, launch arguments, project files, strings or specs. Use only `https://bridge.example` and a fake in-memory password.
- **Do not run** `git checkout`, `git stash` or `git reset`: the working tree holds other uncommitted work. Do not commit unless a task says so.
- **No automatic weight**: never write a default or fixed weight (no `100`, no `servings.first` as a fallback). A missing portion is `nil` (R5, FR-003, FR-008).
- **No "ask Claude again" button**: that control was removed. No task adds a retry-with-Claude control for portions, in any view. Re-deciding happens only after an alternative pick (R8).
- Design-system rule from 002/003: icon buttons use `SvotaoButton`/`SvotaoAction`; colours come from the asset catalogue, with the system blue as the only accent; visible numbers use `format: .number`.
- Strings are added by hand to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: Italian source key from ui-contract.md §6, `en` value in state `translated`. Add keys only; never edit an existing key.
- Boundaries: the bridge server and the `/chat` body are unchanged; manual search and logging outside the assistant keep their behaviour; no SwiftData model, backup field or defaults key changes (data-model.md intro).

---

## Phase 1: Setup (baseline and test helpers)

**Purpose**: confirm the starting point is green and give the tests one place to script portions answers.

- [X] T001 Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests` and record that the baseline is green. Change no file. No code comments.
- [X] T002 [P] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/TestSupport.swift`: add a helper that builds a `portions` answer JSON string from entries (foodIndex, quantity, unit, grams, servingUsed, portionAssumed, reason) in the shape of portion-contract.md §4, and a helper that counts the scripted bridge calls whose prompt has `"task":"portions"` (use the recorder of `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/StubBridgeTransport.swift`). No code comments.

**Checkpoint**: baseline green, helpers available.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the types, answer validation, prompts and arithmetic that every story uses (R3–R7, R12, R14). No story starts before this phase is done.

**⚠️ CRITICAL**: complete all of Phase 2 first.

### Tests first

- [X] T003 [P] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantModelsTests.swift`: stage transitions of `RequestStage.decidingPortions` exactly as the table in data-model.md §4 (allowed and refused successors, `isActive` true, `failed` and `cancelled` reachable from it); `RequestedFood.needsPortion` follows `data-model.md` `RequestedFood.portion`; the initializer defaults of data-model.md §3 leave `portionReason` and `portionFallback` `nil`. No code comments.
- [X] T004 [P] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantAnswersTests.swift`: one test per invalid-answer rule 1–8 of portion-contract.md §5 (including missing and duplicate `foodIndex`, `servingUsed` matching no sent label, the 10% and 1% consistency checks, `portionAssumed` false without a serving, reason length per `data-model.md` `PortionDecision.reason`); the limits of `data-model.md` `PortionDecision.quantity` and `data-model.md` `PortionDecision.grams`; the case-and-spacing-insensitive match of `data-model.md` `PortionDecision.servingUsed`; a valid answer for each row of the arithmetic table in portion-contract.md §5; interpret and describe answers with `grams` null and a number (portion-contract.md §7, R6); estimate answers with and without `reason` (`data-model.md` section 5, `EstimateAnswer.reason`). No code comments.
- [X] T005 [P] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/PromptPayloadTests.swift`: the portions payload has the keys of portion-contract.md §3 and sorted keys; the text variant carries `request`, the photo variant carries `descriptions` and never an image; only foods not stated in g or ml are listed; servings are capped and trimmed per `data-model.md` `PortionLimits.servingsSent` and `PortionLimits.servingLabelLength` (R14); the `retry` key is added with the existing 004 note; no diary, goal or profile key anywhere (portion-contract.md §8, FR-012); the interpret and describe system texts no longer contain the old "always a number greater than 0, never null" sentence and do contain the nullable `grams` rule (portion-contract.md §7); the estimate payload has no `grams`. No code comments.
- [X] T006 [P] Rewrite `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/PortionResolverTests.swift` for the reduced resolver (R12): `stated` for g and ml; `apply` for each row of the arithmetic table in portion-contract.md §5 (serving label kept, grams from `quantity × serving grams`); `perUnit`; `edited` sets `portionAssumed` false, scales a decided piece by its per-unit weight and returns nothing for a value outside the limits of the weight field (ui-contract.md §4). No test uses a default weight. No code comments.

### Implementation

- [X] T007 Create `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/PortionDecision.swift`: `PortionLimits` and `PortionDecision` with the fields and rules of data-model.md §1 (`PortionDecision.foodIndex`, `PortionDecision.quantity`, `PortionDecision.unit`, `PortionDecision.grams`, `PortionDecision.servingUsed`, `PortionDecision.portionAssumed`, `PortionDecision.reason`), and `PortionFallback` with `bridgeUnavailable` and `invalidAnswer` (data-model.md §1). Types are `Equatable` and `Sendable`. No code comments.
- [X] T008 Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantModels.swift`: add `RequestStage.decidingPortions` with the transitions of data-model.md §4; add `RequestedPortion.servingLabel` (`data-model.md` `RequestedPortion.servingLabel`, default `nil` in the initializer); make `RequestedFood.portion` optional and add `portionReason`, `portionFallback` and computed `needsPortion` per data-model.md §3 (R5, R11). No code comments.
- [X] T009 Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantAnswers.swift`: add `PortionsAnswer` and `AssistantAnswers.portions(_:for:)` implementing every rule of portion-contract.md §5 (R4); make `InterpretedFood.grams` optional with the validation of portion-contract.md §7 (`data-model.md` section 5, `InterpretedFood.grams`); add `EstimateAnswer.reason` and `Estimate.reason` (`data-model.md` section 5, R7). Keep the existing `FoodDTO.validated` limit as the single source of the 5000 limit. No code comments.
- [X] T010 Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantPrompts.swift`: add `portionsSystem` with the ten statements of portion-contract.md §2 in that order, `portionsRequest` and `PortionsPayload` (portion-contract.md §3, §8, R13, R14); rewrite the `grams` and `portionAssumed` text of the interpret and describe prompts per portion-contract.md §7 and remove the old sentence; remove `grams` from the estimate payload and add the optional `reason` to the estimate shape (portion-contract.md §7). No code comments.
- [X] T011 Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/PortionResolver.swift`: replace `resolve` by pure arithmetic `stated(...)`, `apply(_ decision, to servings)`, `perUnit(...)` and the existing `edited(...)` extended for a decided piece (R12, portion-contract.md §5). Remove every use of `servings.first` and of Claude's pre-record weight guess. No code comments.
- [X] T012 Make every call site compile with the optional portion, without changing behaviour yet: `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift` (`canConfirmFoods` also requires a portion for every kept food, data-model.md §6; plan the food from the interpretation with `portion` `nil` for serving and piece), `apps/svotao-ios/Svotao/Features/ClaudeAssistant/ProposalCardView.swift`, `apps/svotao-ios/Svotao/Features/ClaudeAssistant/MultiFoodRecapView.swift`, `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantSession.swift`, `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantLogger.swift`. Unwrap only; never substitute a value for a missing portion. No code comments.
- [X] T013 Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests` and `npx nx run svotao-ios:build`; fix only the files of T002–T012 until both pass. No code comments.

**Checkpoint**: types, validation, prompts and arithmetic are in place and tested; the app compiles.

---

## Phase 3: User Story 1 - A sensible portion when the record has none (Priority: P1) 🎯 MVP

**Goal**: for "Panino kebab" with a record that has no serving, Claude decides a realistic assumed portion in one batched round after the record is chosen; failures never log 100 g.

**Independent Test**: engine test with the scripted bridge: interpret, then a portions answer with 300 g assumed; the proposal has 300 g, `portionAssumed` and the reason; the portions call carried the request text and `servings: []`.

### Tests for User Story 1

- [X] T014 [US1] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift`: "Panino kebab", record without servings, scripted portions answer 300 g assumed: proposal portion 300 g, assumed, reason set, fallback `nil`, the portions call prompt contains the request text and `servings: []`, no 100 g anywhere (US1 scenarios 1 and 2); "due panini kebab" gives quantity 2 and the answered total (US1 scenario 3); two foods in one request make exactly one portions call (FR-011, R1); the stage passes through `decidingPortions` between choosing and proposals (data-model.md §4); an unmatched food reaches the estimate path with portion `quantity × portionGrams`, assumed, with the reason (R7). Use the helpers of T002. No code comments.
- [X] T015 [US1] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift` (after T014): failure cases of portion-contract.md §6 and R9, R10: first answer invalid then valid (the second call carries the `retry` note, the decision is applied); invalid twice leaves `portion == nil` with `PortionFallback.invalidAnswer` for every food of the batch, the request still reaches proposals and `canConfirmFoods` is false; unreachable, unauthorized and failed leave `portion == nil` with `PortionFallback.bridgeUnavailable` and never become an `AssistantFailure`; exhausted budget makes no call and gives `bridgeUnavailable`; cancellation stops the request and applies nothing; no case ends with 100 g (SC-006). No code comments.
- [X] T016 [P] [US1] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantCorpusTests.swift`: the corpus requests use scripted portions answers; for requests without a stated weight and without a record serving, none ends with exactly 100 g (SC-001). No code comments.

### Implementation for User Story 1

- [X] T017 [US1] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift`: add the deciding-portions step in `resolve` after candidate choice and before estimating (R1): collect every food with a chosen record whose unit is serving or piece, make one batched call through the existing `answer(...)` with 2 attempts, model `haiku` for text and `sonnet` for photo origin (R13), 20 s call cap inside the 60 s budget (R10), build the payload with `portionsRequest` and the merged servings of the chosen candidate (FR-014, R14), validate with `AssistantAnswers.portions(_:for:)`, then apply each decision through `PortionResolver.apply`, setting `portion`, `portionReason` and clearing `portionFallback` (data-model.md §3 rules table). No code comments.
- [X] T018 [US1] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift` (after T017): failure handling of R9 and portion-contract.md §6: invalid twice sets `PortionFallback.invalidAnswer`; `unreachable`, `unauthorized`, `failed` and no remaining budget set `PortionFallback.bridgeUnavailable`; both leave `portion` `nil`, move on to estimating and proposals, and never end the request; only cancellation stops it. No code comments.
- [X] T019 [US1] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift` (after T018): the estimate path stores `quantity × portionGrams` for serving and piece, assumed, with `Estimate.reason` as `portionReason` (R7, data-model.md §3 rules table). Stop sending any weight guess in the estimate call. No code comments.
- [X] T020 [US1] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantContentView.swift` for the thinking label of `RequestStage.decidingPortions` (ui-contract.md §1; Reduce Motion keeps the indicator static) and add the key "Decido le porzioni…" with English "Working out portions…" to `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`. No code comments.
- [X] T021 [US1] Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests` and `npx nx run svotao-ios:build`; fix only US1 files until both pass. No code comments.

**Checkpoint**: US1 works and is testable alone: a record without servings gets a Claude-decided, assumed portion; failures leave the portion unset.

---

## Phase 4: User Story 2 - Portions declared by the record are respected (Priority: P1)

**Goal**: declared servings drive the weight for portion and piece requests, Claude picks the matching one, stated weights win and bypass Claude, and an alternative pick re-decides the portion for the new record.

**Independent Test**: "2 fette biscottate" with a record serving of 7 g gives 14 g, label "fetta", not assumed.

### Tests for User Story 2

- [X] T022 [US2] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift`: "2 fette biscottate" with serving "fetta" 7 g and an answer with `servingUsed` "fetta", quantity 2: portion 14 g from the record weight (a different Claude `grams` within tolerance does not change it), `servingLabel` "fetta", not assumed (US2 scenario 1, SC-003); several servings, the one named in `servingUsed` is used (US2 scenario 2); an odd serving of 1 g ignored by Claude gives an assumed estimate (spec edge cases); "80 g di pasta": no portions call, 80 g, not assumed (US2 scenario 3, SC-004); a stated weight wins over a record serving; mixed stated and unstated foods: the payload lists only the unstated food; drink in ml with a per-100 ml record keeps ml; photo request: the portions payload carries the descriptions and never the image (R13). No code comments.
- [X] T023 [US2] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift` (after T022): alternative pick (R8, data-model.md §6): `pickAlternative` clears the portion and makes exactly one single-food portions call for the new record, the decision is applied; a failed call leaves `portion == nil` with the matching fallback; `decidePortion(foodIndex:)` is accepted from `proposals` for a food in `proposed` or `alternatives` state and refused otherwise; a result of "Cerca ancora" picked by the user goes through the same path. No code comments.

### Implementation for User Story 2

- [X] T024 [US2] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift`: foods whose interpreted unit is g or ml are resolved by `PortionResolver.stated` (quantity is the weight, not assumed), never sent in the payload, and the whole step is skipped with no call when every food is stated (R3, FR-004). No code comments.
- [X] T025 [US2] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift` and `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/PortionResolver.swift`: when a decision names `servingUsed`, store the unit `serving`, the quantity as answered and the grams as `quantity × serving grams` of the matching sent serving, with `servingLabel` set (portion-contract.md §5 arithmetic, R2). The servings sent per record are the chosen candidate's merged servings capped by `PortionLimits.servingsSent` (R14, FR-014). No code comments.
- [X] T026 [US2] Edit `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantEngine.swift`: add `decidePortion(foodIndex:)` returning a `Task` (data-model.md §6), reusing the payload and apply code of T017 with one entry in `foods`, and make `pickAlternative` clear the portion and start it. Failure uses the same fallbacks as T018 (R8, R9). No code comments.
- [X] T027 [US2] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantSession.swift` and `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AlternativesView.swift`: picking an alternative or a "Cerca ancora" candidate calls the engine's single-food decision and marks the food busy until it returns. Do not add any control that asks Claude again. No code comments.
- [X] T028 [US2] Run `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests` and `npx nx run svotao-ios:build`; fix only US2 files until both pass. No code comments.

**Checkpoint**: US1 and US2 both work: declared servings respected, stated weights untouched, alternatives re-decided.

---

## Phase 5: User Story 3 - Visible reasoning for the portion (Priority: P2)

**Goal**: every Claude-decided portion shows an assumed marker (when applicable) and a short reason; a missing portion shows "Porzione da impostare" and blocks logging until the user enters a weight; editing clears the reason.

**Independent Test**: open the proposal of an assumed portion: marker and reason visible; edit the portion: both disappear and the edited value is logged.

### Tests for User Story 3

- [X] T029 [US3] Edit `apps/svotao-ios/SvotaoKit/Tests/MealAssistantTests/AssistantEngineTests.swift`: the edit path of data-model.md §3 rules table: after the user edits the portion, `RequestedFood.portion` comes from `PortionResolver.edited`, `portionAssumed` is false and `portionReason` and `portionFallback` are `nil`; rejecting the chosen record clears portion, reason and fallback; `canConfirmFoods` becomes true once a portion is set. If the edit is applied only inside a view today, first add a pure `RequestedFood` method for it in `apps/svotao-ios/SvotaoKit/Sources/MealAssistant/AssistantModels.swift` and test that. No code comments.
- [X] T030 [P] [US3] Edit `apps/svotao-ios/Svotao/App/AssistantUITestSupport.swift` and add the matching scenario files next to the existing ones (see `loadScenario(named:)` there): scenario `kebab` (interpret, one library or YAZIO record without servings, portions answer 300 g assumed with a reason) and scenario `kebabPortionsFail` (same, portions step fails). Placeholder host `https://bridge.example` only. No code comments.
- [X] T031 [US3] Edit `apps/svotao-ios/SvotaoUITests/ClaudeAssistantUITests.swift`: add the single flow test `testKebabPortionIsDecidedAndFailureNeedsAWeight` (quickstart.md Q2): scenario `kebab`: message "Panino kebab", Invia, the card shows "1 pezzo (300 g)", "Porzione ipotizzata" and the reason, OK enabled; scenario `kebabPortionsFail`: the card shows "Porzione da impostare" and the note, OK disabled; entering 250 g enables OK and removes marker and reason, and the logged entry has 250 g. Use the identifiers of ui-contract.md §5. This is the only new UI test of the feature. No code comments.

### Implementation for User Story 3

- [X] T032 [US3] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/ProposalCardView.swift`: render every state of the table in ui-contract.md §2 (decided from a serving, estimated, stated, busy, portion to set, after edit); the reason line style of §2 (`.caption`, secondary, up to 3 lines, hidden after an edit); the portion-to-set note through `InlineFeedback` chosen by `RequestedFood.portionFallback` per §2; the editor opens in every state and expanded with the weight field focused and empty the first time a portion-to-set card appears; the identifiers and VoiceOver labels of §5; editing per §4 with `FieldError` for a rejected value; the 44 pt portion row at AX5. No code comments.
- [X] T033 [P] [US3] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/MultiFoodRecapView.swift`: rows use the same states in compact form (reason 2 lines, "Porzione da impostare" in the warning style); the recap OK is disabled while any kept row needs a portion or is busy, with accessibility value "Manca una porzione"; "Rimuovi" on such a row re-enables OK (ui-contract.md §3, §5). No code comments.
- [X] T034 [P] [US3] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantLogger.swift`: log only rows that have a portion and never substitute a value (FR-008, SC-006). No code comments.
- [X] T035 [US3] Edit `apps/svotao-ios/Svotao/Features/ClaudeAssistant/AssistantSession.swift`: gate confirmation on `canConfirmFoods`; apply a user edit through the pure method of T029 so assumed, reason and fallback are cleared and calories and macros update at once; keep the busy state of T027 (FR-010, ui-contract.md §4). No code comments.
- [X] T036 [US3] Edit `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: add the keys of ui-contract.md §6 that do not exist yet (every row except "Decido le porzioni…" from T020 and "Porzione ipotizzata", which exists), Italian as key, `en` as translated. Add keys only. No code comments.
- [X] T037 [US3] Run `npx nx run svotao-ios:generate`, `npx nx run svotao-ios:build`, then the targeted UI test `cd apps/svotao-ios && xcodebuild test -project Svotao.xcodeproj -scheme Svotao -destination 'platform=iOS Simulator,name=iPhone Air' CODE_SIGNING_ALLOWED=NO -only-testing:SvotaoUITests/ClaudeAssistantUITests/testKebabPortionIsDecidedAndFailureNeedsAWeight` and `swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests`; fix only US3 files until all pass. No code comments.

**Checkpoint**: all three stories work: reason and marker visible, portion to set blocks logging, editing clears the reason.

---

## Phase 6: Polish and cross-cutting

**Purpose**: full verification once, rule checks, and the release required by CLAUDE.md.

- [X] T038 Run `npx nx run svotao-ios:test-kit` and fix only files of this feature until green (quickstart.md Q1). No code comments.
- [ ] T039 Run `npx nx run svotao-ios:test` once (full suite, iPhone Air iOS 27 runtime) and fix only files of this feature until green. No code comments.
- [ ] T040 Code-rule greps (quickstart.md Q5), fix every hit in code this feature touched: `git diff -U0 -- apps/svotao-ios specs/005-claude-portion-decisions | grep -E '^\+.*(//|/\*|<!-)'` returns only tool-required lines; `grep -rn "servings.first" apps/svotao-ios/SvotaoKit/Sources/MealAssistant` and `grep -rnE "grams: 100\b" apps/svotao-ios/SvotaoKit/Sources/MealAssistant` return nothing; no real bridge address or password in `apps/svotao-ios` or `specs/005-claude-portion-decisions`. No code comments.
- [ ] T041 Check that no "ask Claude again" control exists or was added: `grep -rniE "ask.?again|chiedi di nuovo|chiedi ancora|riprova con claude" apps/svotao-ios/Svotao apps/svotao-ios/SvotaoKit/Sources` returns nothing related to portions, and no view of `apps/svotao-ios/Svotao/Features/ClaudeAssistant/` exposes a control that re-runs the portions round other than picking an alternative or a "Cerca ancora" candidate. No code comments.
- [ ] T042 [P] Check localization in `apps/svotao-ios/Svotao/Resources/Localizable.xcstrings`: every Italian key of ui-contract.md §6 exists with an `en` value in state `translated`, and no existing key changed (`git diff` shows only added keys). No code comments.
- [ ] T043 [P] Check privacy (quickstart.md Q4): confirm with the payload tests of T005 that the portions body holds only the fields of portion-contract.md §8 and that the photo appears only in the describe call; record the result in the Results table of `specs/005-claude-portion-decisions/quickstart.md` (table cells only, no comments). No code comments.
- [ ] T044 Fill the Results table of `specs/005-claude-portion-decisions/quickstart.md` for Q1, Q2, Q4 and Q5 (result, date, notes). Q3 (manual simulator check with the user's own bridge) is left to the user and recorded as "to do". No code comments.
- [ ] T045 Release, delegated to a dedicated **Haiku** subagent (`model: "haiku"`) per the CLAUDE.md standing rule, only after T038–T041 are green and the user has agreed to push: bump `MARKETING_VERSION` in `apps/svotao-ios/project.yml` from `0.2.6` to `0.2.7`, run `npx nx run svotao-ios:test-kit` and `npx nx run svotao-ios:build`, commit and push the branch, run `scripts/ios-release.sh`, then check with `gh run list --workflow svotao-ios-source.yml` that a new run succeeded (quickstart.md Q6). Never commit `apps/svotao-ios/build-ipa/`. No code comments.

---

## Dependencies & execution order

### Phase dependencies

- **Setup (Phase 1)**: no dependencies.
- **Foundational (Phase 2)**: depends on Setup; blocks all stories. Inside it: T003–T006 (tests, parallel) come before T007–T011; T007 before T008–T011; T012 after T008 and T011; T013 last.
- **US1 (Phase 3)**: depends on Foundational. T014–T016 before T017–T020; T017 → T018 → T019 (same file); T020 is independent of T017–T019.
- **US2 (Phase 4)**: depends on Foundational and on the engine step of T017 (it extends the same function). T022 → T023 (same file); T024 → T025 → T026 (engine); T027 after T026.
- **US3 (Phase 5)**: depends on Foundational; the busy state of T032 uses T027, and the failure scenario needs T018. T029–T031 before T032–T036; T032 and T035 touch different files from T033 and T034.
- **Polish (Phase 6)**: after all stories. T045 is last and needs the user's go-ahead to push.

### Story independence

- US1 is the smallest slice that fixes the reported defect (kebab no longer logs 100 g).
- US2 and US3 each add behaviour on top of the same engine step without changing US1's results.

### Within a story

Test tasks first and failing, then types and engine, then views and strings, then the targeted run.

## Parallel examples per story

- **Setup**: T002 alone (T001 is a run only).
- **Foundational**: T003, T004, T005, T006 together (four different test files); then T009 and T010 and T011 together after T007 and T008 (different source files).
- **US1**: T016 (corpus test file) alongside T014 and T015 (engine test file, sequential between themselves); T020 alongside T017–T019.
- **US2**: T022 and T023 are sequential (same file); T027 can start once T026 exists while T028 waits.
- **US3**: T030 (UI test support) alongside T029 (engine test file); T033 and T034 together, then T032 and T035 (T035 after T032 is not required, different files).

## Implementation strategy (MVP = US1 + US2 since both are P1)

1. Complete Setup and Foundational (T001–T013): everything compiles, the types and validation are tested.
2. Complete US1 (T014–T021): the kebab defect is fixed. Validate with the engine tests.
3. Complete US2 (T022–T028): declared servings and stated weights are respected, alternatives re-decide. **MVP stop point**: both P1 stories are done and the assistant never logs an automatic 100 g, even without the new card states (the gate of T012 already blocks confirmation of a food without a portion).
4. Complete US3 (T029–T037): visible reason, assumed marker, portion to set, one UI flow test.
5. Polish (T038–T045): full suite once, rule greps, then the release by a Haiku subagent.

Per CLAUDE.md all implementation tasks are run by Haiku subagents; research and spec work stays with Sonnet or Opus. Each subagent prompt includes the "Rules that apply to EVERY task".
