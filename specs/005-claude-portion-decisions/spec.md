# Feature Specification: Claude decides the portion

**Feature Branch**: `005-claude-portion-decisions` (no git branch is created; the spec directory is `specs/005-claude-portion-decisions`)

**Created**: 2026-12-19

**Status**: Draft

**Input**: User description (summarised from Italian): "The portion handling is still not right. If I search 'Panino kebab' it logs 100 g. Claude must decide the portion when the YAZIO/Open Food Facts record has no default portion. Not a script: Claude itself must analyse the request and the records found, think, and report a JSON."

> **Relation to earlier specs**: This feature refines the Claude meal assistant of `specs/004-claude-meal-assistant/spec.md`. Every requirement of that spec stays in force unless stated here. It supersedes the earlier quick fix that only carried serving data from Open Food Facts and from duplicate records into the chosen record.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A sensible portion when the record has none (Priority: P1)

The user asks the assistant for a food, for example "Panino kebab". The product found online or in the library has nutrition values per 100 g but no default portion. The assistant proposes a realistic portion for one kebab sandwich (hundreds of grams, not 100 g), says that the portion is an estimate, and shows the resulting calories and macros for that portion.

**Why this priority**: This is the reported defect. A wrong portion makes every logged calorie wrong by a large factor, so the assistant is not trustworthy without it.

**Independent Test**: Ask for "Panino kebab" with a result that has no default portion. The proposal shows a plausible portion for one sandwich, marked as assumed, and the calories match that portion.

**Acceptance Scenarios**:

1. **Given** the chosen record has no default portion, **When** the user asks for "Panino kebab", **Then** the proposed portion is the weight of one whole sandwich as judged by Claude after reading the request and the records, and not 100 g.
2. **Given** the chosen record has no default portion, **When** the proposal is shown, **Then** it is marked as an assumed portion and the user can edit it before confirming.
3. **Given** the user asks for "due panini kebab", **When** Claude decides the portion, **Then** the quantity is 2 and the total weight is twice one sandwich.

---

### User Story 2 - Portions declared by the record are respected (Priority: P1)

When the chosen record carries a portion (for example YAZIO says one slice is 7 g), the assistant uses that portion for requests expressed in portions or pieces, without inventing a different weight.

**Why this priority**: Declared portions are the most reliable data; ignoring them is the other half of the reported defect.

**Independent Test**: Ask for "2 fette biscottate" with a record whose portion is one slice of 7 g. The proposal is 14 g, shown as 2 slices.

**Acceptance Scenarios**:

1. **Given** the record declares a portion, **When** the user asks for a number of portions or pieces, **Then** the total weight is that number times the declared portion.
2. **Given** the record declares several portions, **When** Claude decides, **Then** it picks the one that matches the request and says which one it used.
3. **Given** the user states an exact weight ("80 g di pasta"), **When** the proposal is built, **Then** that weight is used as stated.

---

### User Story 3 - Visible reasoning for the portion (Priority: P2)

For every portion Claude decided, the user can see in one short line why that portion was chosen (for example "un panino kebab medio, circa 300 g"), so the number can be trusted or corrected quickly.

**Why this priority**: The decision is an estimate; a short explanation makes it checkable without extra taps.

**Independent Test**: Open the proposal of an assumed portion. A short reason is visible next to the portion.

**Acceptance Scenarios**:

1. **Given** Claude decided the portion, **When** the proposal is shown, **Then** a short reason in the user's language is shown with it.
2. **Given** the user edits the portion, **When** they confirm, **Then** the edited value is logged and the reason is no longer presented as the basis of the value.

---

### Edge Cases

- Claude's portion answer is missing, malformed or outside plausible limits: the proposal falls back to an obvious "portion to set" state and asks the user to enter the weight, and never silently logs 100 g.
- The bridge is unreachable or times out at the portion step: the food is still proposed, with the portion left for the user to fill in and a clear message.
- Several foods in one request: each food gets its own portion decision in one round trip.
- The request has a weight in the text but the record also has a portion: the stated weight wins.
- Drinks and liquid foods: the portion is in millilitres when the record is per 100 ml.
- Photo requests: the portion decision also uses what Claude saw in the photo.
- The record has a single odd portion (for example "1 gram"): Claude judges whether it fits the request and may ignore it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: After the record for each requested food is chosen, the assistant MUST ask Claude to decide the portion, giving it the original request text (and photo description when present), the chosen record's name, nutrition basis and every portion the record declares.
- **FR-002**: The portion decision MUST be made by Claude's own reasoning over the request and the records, and MUST be returned as a structured JSON answer containing at least: quantity, unit (grams, millilitres, portion or piece), total weight in grams or millilitres, which declared portion was used (if any), whether the portion was assumed, and a short reason.
- **FR-003**: The app MUST NOT replace Claude's portion decision with a fixed default weight. Mechanical arithmetic on the numbers Claude returned (for example total from quantity times portion) is allowed.
- **FR-004**: When the user states an exact weight or volume, the assistant MUST use it as stated.
- **FR-005**: When the record declares a portion and the request is in portions or pieces, the assistant MUST base the weight on a declared portion that matches the request.
- **FR-006**: When the record declares no portion and the user stated no weight, Claude MUST estimate a realistic weight for the requested quantity of that food, and the proposal MUST be marked as an assumed portion.
- **FR-007**: The app MUST validate Claude's portion answer (positive weight within plausible limits, known unit, consistent quantity and total). An invalid answer MUST trigger one retry with the validation note, and after that a "portion to set" state.
- **FR-008**: In the "portion to set" state the food MUST NOT be loggable until the user enters a portion, and 100 g MUST NOT be applied automatically.
- **FR-009**: The proposal MUST show the portion, an "assumed" marker when applicable, and Claude's short reason in the user's language.
- **FR-010**: The user MUST be able to edit the portion in every state; the edited value is the one logged and the calories and macros update accordingly.
- **FR-011**: All foods of one request MUST have their portions decided together in a single exchange with Claude, within the existing time budget of the assistant.
- **FR-012**: The portion step MUST send only data already allowed by 004 (request text, record names and nutrition, portions, photo description) and nothing about the user's diary or profile.
- **FR-013**: When the portion step cannot reach Claude, the proposal MUST still be shown with the portion left to the user, with a clear message.
- **FR-014**: The earlier carrying of portion data from Open Food Facts results and from duplicate records into the chosen record stays in force, so Claude always sees every portion known for the product.

### Key Entities

- **Portion decision**: Claude's answer for one food: quantity, unit, total weight, the declared portion used (optional), assumed flag, short reason.
- **Record portion**: a portion declared by a YAZIO, Open Food Facts or library record, with a label and a weight.
- **Requested food**: the food as asked by the user, with its chosen record and its portion decision.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For a set of 20 reference requests with no stated weight and records without a default portion (for example "Panino kebab", "una pizza margherita", "un piatto di pasta al pomodoro"), none ends with a proposed portion of exactly 100 g unless 100 g is a realistic portion for that food.
- **SC-002**: For at least 90% of the reference requests, the proposed weight is within a realistic range for the food as judged by a reviewer, and the user has to edit the portion in at most 1 request out of 5.
- **SC-003**: For 100% of requests where the record declares a matching portion, the proposed weight equals the number of portions times that declared weight.
- **SC-004**: For 100% of requests with a stated weight, the proposed weight equals the stated weight.
- **SC-005**: Every assumed portion shows its short reason, and the user can correct the portion in under 10 seconds.
- **SC-006**: In 100% of failure cases at the portion step, no entry is logged with an automatic default weight.

## Assumptions

- The assistant, its bridge and the proposal screens exist as specified in 004; this feature adds the portion decision step and changes how portions are decided.
- Claude is available through the user's own bridge as in 004; without it the assistant is not offered, so there is no offline portion decision.
- The language of the reason follows the language of the user's request.
- Plausible limits for a single portion are those already used by the assistant for portion answers.
- Manual search and logging outside the assistant keep their current portion behaviour.
