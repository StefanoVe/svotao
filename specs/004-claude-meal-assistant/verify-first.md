# Verify-first results (feature 004)

## V1: SwiftData lightweight migration from 0.1.9 (R19)

**Environment**: iPhone Air simulator, iOS 27.2 (id `DED5F746-87F4-4F11-9F08-A1DF3A135179`), app built from the working tree after T026.

**Method**: `SvotaoTests/Fixtures/store-0.1.9/` (synthetic store from commit `95bd25c`) copied to a temporary folder and opened with the new `SvotaoSchema.models`. Run with `-only-testing:SvotaoTests/<function>()` per Swift Testing function (XCTest-style suite filters select nothing for top-level `@Test` functions). `EstimateMarkTests` ran as a suite.

**Results**: `storeFromVersion0190OpensWithTheNewSchema`, `everyEntryKeepsItsValuesAfterMigration`, `estimateMarkIsFalseOnEveryMigratedEntry`, `assistantSettingsEntityIsGoneWithoutError`, `freeTextEntryStaysReadableAndEditable`: all passed (5 of 5). `EstimateMarkTests`: 9 of 9 passed. The store logs a CoreData message that persistent history is truncated because the `AssistantSettings` entity was removed; the open and every check succeed.

**Decision**: automatic lightweight migration (R19). The `SvotaoSchemaV1`/`SvotaoSchemaV2` fallback is not needed.

## V2: keyboard send and keyboard toolbar (R17)

**Environment**: iPhone Air simulator, iOS 27.2 (id `DED5F746-87F4-4F11-9F08-A1DF3A135179`). App built from the working tree.

**Method**: temporary `.submitLabel(.send)` and `.onSubmit(of: .search)` on the searchable content, plus a temporary `ToolbarItemGroup(placement: .keyboard)` button in `AddFoodSheet.swift`, with `.searchToolbarBehavior(.minimize)` kept. A temporary UI test opened the add sheet, focused the search field, and dumped the keyboard and toolbar hierarchy once with the field empty and once with "pane" typed. The file was then restored from a byte-identical snapshot (SHA-256 checked) and the temporary test was deleted.

**Results**:
- (a) Return key: **failed**. The key is `identifier: 'Search'`, `label: 'cerca'`, in both states. It does not read "Invia" or "Send".
- (b) Keyboard toolbar item "Chiedi a Claude": **failed**. The item is absent from the hierarchy while the field is focused with the minimised bar.

**Decision**: use the **R17 fallback**. In Claude mode, replace the system search field with a custom bottom-bar `TextField` bound to the same text, with `.submitLabel(.send)`, `.onSubmit` and a `@FocusState` that keeps the keyboard up across the switch. T071 implements this.

## V3: single DataScanner on a physical iPhone (R10)

**Result**: **not verified**. No physical iPhone is connected (`xcrun devicectl list devices` shows simulators, an Apple Watch and an unavailable iPad). The simulator has no camera, so the check cannot run here.

**Decision**: implement the fallback-safe design: the two scanner configurations are swapped on shutter, behind one `CameraScannerRepresentable` interface. The final device check is in T149.
