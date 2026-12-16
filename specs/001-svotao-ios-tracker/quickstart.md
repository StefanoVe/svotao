# Quickstart & validation: Svotao

How to build, run and prove the feature works end to end. Details are in the [data model](./data-model.md), the [contracts](./contracts/) and the [research](./research.md).

## Prerequisites

- macOS with Xcode 27.2 and the iOS 27 simulator runtime.
- XcodeGen: `brew install xcodegen`.
- An iPhone Air on iOS 27 with Apple Intelligence on, for the on-device AI and HealthKit checks. The simulator lacks the camera, and its HealthKit data is limited.
- An Apple developer team set in `apps/svotao-ios/project.yml` (App Group and HealthKit entitlements).

## Build and test

```sh
cd apps/svotao-ios
xcodegen generate                                   # creates Svotao.xcodeproj (gitignored)
swift test --package-path SvotaoKit                 # pure logic: parser, OFF decoding, habits, targets, export
xcodebuild test -project Svotao.xcodeproj -scheme Svotao \
  -destination 'platform=iOS Simulator,name=iPhone Air'
# or via Nx from the repo root:
npx nx run svotao-ios:test-kit
npx nx run svotao-ios:test
```

Optional live check against the OFF staging server: `OFF_LIVE_TESTS=1 swift test --package-path SvotaoKit --filter OFFLive`.

## Validation scenarios

| # | Scenario | Steps | Expected |
|---|---|---|---|
| Q1 | Label parser accuracy (SC-001) | `swift test --filter LabelParserCorpus` on `Tests/Fixtures/labels/` (≥ 50 labels) | ≥ 90% of nutrient values are correct; the report lists the misses |
| Q2 | Label scan offline (US1, FR-007) | Device in airplane mode → Scan label → a real package → set 35 g → save | Values pre-filled and scaled to 35 g; unreadable fields highlighted; the day's totals update |
| Q3 | OFF contract check | `OFF_LIVE_TESTS=1` run against staging with 3 known barcodes and 1 unknown | Nutrient keys decode as in [off-client.md](./contracts/off-client.md); the unknown barcode → `nil`. **If keys differ, update the contract first.** |
| Q4 | Barcode online then offline (US3, FR-010a) | Online: scan 20 common Italian barcodes. Then airplane mode: scan the same 20 again, plus one new barcode | ≥ 70% found online (SC-009); 100% of the logged ones found offline; the new one offers the label scan |
| Q5 | Search rate limiting | Submit 11 searches within 60 s | The 11th shows "riprova tra N secondi" without a network request (check with the Network instrument) |
| Q6 | Network privacy (SC-005) | Use the app for a day with the Network instrument / a proxy | Only `openfoodfacts.org` / `search.openfoodfacts.org` requests, carrying only a barcode or a search text |
| Q7 | Device backup (FR-029a, SC-006) | Log data → back up the device to the Mac (Finder) → erase the simulator/device → restore | All Svotao records present. **This confirms research R2 on App Group backup.** |
| Q8 | Export/import round trip (US6, SC-006) | Run the `ExportRoundTrip` test (90 seeded days); then on the device: export → erase all → import | Records are identical; importing again skips everything as `alreadyPresent` |
| Q9 | Suggestions (US4-1) | Run the `HabitEngineTests` seeded scenario; on the device, use the "Seed demo history" debug menu | The usual breakfast is the first suggestion on a weekday morning; one tap logs it |
| Q10 | Reminders (US4-2) | Debug menu: seed lunch at about 13:30 for 14 days, don't log today, advance the clock to 14:30 | Exactly one lunch reminder; none if lunch is logged |
| Q11 | On-device assistant (US5) | Airplane mode → "due uova strapazzate e una fetta di pane integrale" | Editable proposals; nutrition values come from the library/OFF matches, never from the model; vague portions are marked as estimates |
| Q12 | AI unavailable (FR-022) | Turn Apple Intelligence off → open the assistant | The AI options are disabled with an explanation; scan, barcode and manual entry work |
| Q13 | Health (FR-032–035) | Enable Health → add a weight in the Health app → log a meal → edit it → delete it | The weight appears in the trend without duplicates; the meal correlation appears in Health, is updated, then removed. Turn on active energy → the budget increases |
| Q14 | Health denied (FR-035) | Deny the permissions | Everything else works; weight is entered by hand |
| Q15 | Intents and widgets (FR-019) | "Aggiungi acqua in Svotao" with Siri; the water button in the widget; the "Registra yogurt" shortcut | Entries created with `origin = intent`; the widget updates |
| Q16 | Onboarding speed (SC-008) | Fresh install → profile → log the first food | Under 3 minutes |

## Removing the old project

The deletion of `apps/svotao-client` is already staged. Commit it with the first implementation commit, then check that `npx nx show projects` no longer lists it and that the build of `svotao-p2p-share-client` and `svotao-share-api` still passes.
