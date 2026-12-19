# Contract: Testing Policy Outline

`docs/testing-policy.md` must have these sections, in this order. Plain prose and tables, no code comments in snippets.

1. **Purpose**: a small suite that catches real faults; tests are a cost.
2. **Tiers**: the fast, full and opt-in table from `data-model.md`, with commands and when each is required. States that pushes and releases need only the fast tier plus an app build when app code changed (FR-012).
3. **Targeted runs**: the area to command table (`research.md` R6) and the rule: between steps run only affected areas; run the full tier once at the final gate; a change to logic and screens runs the logic area between steps and the full tier at the end.
4. **What deserves a test**: user-facing behavior, decisions with branches, parsing and validation of outside data, privacy guarantees, fixed bugs. Not deserving: static data shapes, icons, monograms, plain Codable round trips, getters, constants.
5. **One layer per behavior**: logic lives in SvotaoKit tests; app tests cover SwiftData, Keychain and HealthKit glue; UI tests check the flow only, never calculations.
6. **Table-driven first**: cases that differ only by input and expectation are one `@Test(arguments:)` whose row type carries a readable label so a failing row names its input.
7. **UI tests**: one UI flow test per user story of a UI area; stories may share one flow when they share a launch; the app is launched only inside the test body, never in `setUp` or a loop; several assistant scenarios share one launch through a combined fixture.
8. **Opt-in tests**: live network, performance, screenshot and review tools are gated by env vars, must compile in normal runs, and gate before any launch.
9. **Budget**: per feature at most 1 UI flow test per user story (FR-016); suite-wide at most 10 non-gated launches and at most 270 tests counted by `scripts/test-inventory.sh`. The cap of 10 launches takes precedence: a new flow that would exceed it replaces or merges an existing flow in the same change. A feature that would exceed any budget removes or merges tests in the same change.
10. **Regression guards**: a test protecting a fixed bug may be merged but not removed; record it in the feature's guard ledger.
11. **Fixtures and helpers**: delete them in the same change that removes their last user.
12. **Proving safety**: `scripts/fault-check.sh` and `scripts/kit-coverage.sh`, when to run them (any change that removes tests).

The budget rule must be checkable: running `scripts/test-inventory.sh` before and after a feature shows the delta per target.
