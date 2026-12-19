# Quickstart and validation: Claude decides the portion (005)

**Plan**: [plan.md](./plan.md) | **Contracts**: [portion](./contracts/portion-contract.md), [UI](./contracts/ui-contract.md)

Run every command from the repository root. Record each result (pass or fail, date, notes) at the bottom.

## Prerequisites

- macOS with Xcode 27 and the iOS 27 simulator runtime; reference device iPhone Air.
- XcodeGen (`brew install xcodegen`), Bun and Node for the Nx wrapper.
- Live checks only: your own reachable bridge, address and password from the environment, never written to a file or logged (CLAUDE.md).

## Commands

```sh
npx nx run svotao-ios:generate
npx nx run svotao-ios:test-kit
npx nx run svotao-ios:build
npx nx run svotao-ios:test
```

Between steps run the targeted suite only:

```sh
swift test --package-path apps/svotao-ios/SvotaoKit --filter MealAssistantTests
```

Run the full `svotao-ios:test` once at the end (lean UI tests).

## Validation scenarios

### Q1. Logic (SvotaoKit)

`npx nx run svotao-ios:test-kit` is green, including the new tests:

- Panino kebab with a record without servings: the fake bridge receives a `portions` call containing the request text and `servings: []`; the proposal has 300 g, assumed, with the reason (US1, SC-001).
- "2 fette biscottate" with a serving of 7 g: portion 14 g, `servingLabel` "fetta", not assumed (US2, SC-003).
- Several servings: the one named in `servingUsed` is used.
- "80 g di pasta": no portions call, 80 g not assumed (SC-004).
- Two foods in one request: exactly one portions call.
- Invalid answer once: retried with the note and accepted; invalid twice: portion `nil`, fallback `invalidAnswer`, request still reaches proposals, `canConfirmFoods` false (SC-006).
- Unreachable, unauthorized, failed and exhausted budget at the step: portion `nil`, fallback `bridgeUnavailable`.
- Cancellation during the step stops the request without applying anything.
- Estimate path: portion is quantity × `portionGrams`, assumed, with the reason.
- Alternative pick: one single-food call; failure leaves portion to set.
- Payload privacy: no diary or profile keys, servings capped at 8, no image in photo requests.
- `AssistantCorpusTests` pass with scripted portions answers; no corpus request ends with an automatic 100 g.

### Q2. The Panino kebab scenario in the app (US1, US3)

Run the targeted flow test:

```sh
cd apps/svotao-ios
xcodebuild test -project Svotao.xcodeproj -scheme Svotao \
  -destination 'platform=iOS Simulator,name=iPhone Air' CODE_SIGNING_ALLOWED=NO \
  -only-testing:SvotaoUITests/ClaudeAssistantUITests/testKebabPortionIsDecidedAndFailureNeedsAWeight
```

- Scenario `kebab`: message "Panino kebab" then Invia. The card shows "1 pezzo (300 g)", "Porzione ipotizzata" and the reason; OK is enabled; calories match 300 g.
- Scenario `kebabPortionsFail`: the card shows "Porzione da impostare" and the note; OK is disabled; entering 250 g enables OK and clears the marker and the reason; the logged entry has 250 g.

### Q3. Simulator check, manual (SC-002, SC-005)

1. Build and run on the iPhone Air simulator with the assistant on and your own bridge address entered in settings.
2. Add screen, message, "Panino kebab", Invia. Expect a proposal near 250-350 g marked assumed with a one-line reason; the calories are those of that weight, not of 100 g.
3. "2 fette biscottate": expect 2 slices and the weight of the record's slice.
4. "ottanta grammi di riso": expect 80 g, no assumed marker.
5. Airplane mode just before step 2 is not possible (the request needs the bridge); instead point settings at an unreachable address after the first request, pick "No" and an alternative: the busy row then "Porzione da impostare" appears and the user can enter the weight.
6. Edit any portion: the value changes, the marker and reason disappear, calories update in under 10 seconds of interaction (SC-005).
7. Check with Reduce Motion, AX5 and English (`-AppleLanguages (en)`).

### Q4. Privacy (FR-012)

With a proxy and a test build, inspect one text and one photo request: the portions bodies contain only the fields of the portion contract section 8; the photo appears only in the describe call.

### Q5. Code rules

- No comments in changed files: `git diff -U0 -- apps/svotao-ios specs/005-claude-portion-decisions | grep -E '^\+.*(//|/\*|<!--)'` returns only tool-required lines.
- No real bridge address or password in the app or specs.
- `grep -rn "servings.first" apps/svotao-ios/SvotaoKit/Sources/MealAssistant` returns nothing.
- No literal default weight: `grep -rnE "grams: 100\b" apps/svotao-ios/SvotaoKit/Sources/MealAssistant` returns nothing.

### Q6. Release (CLAUDE.md)

After `test-kit` and `build` are green and the change is pushed: bump `MARKETING_VERSION` in `apps/svotao-ios/project.yml`, run `scripts/ios-release.sh`, check `gh run list --workflow svotao-ios-source.yml` shows a new successful run. Delegated to a Haiku subagent.

## Results

| Scenario | Result | Date | Notes |
|---|---|---|---|
| Q1 | | | |
| Q2 | | | |
| Q3 | | | |
| Q4 | | | |
| Q5 | | | |
| Q6 | | | |
