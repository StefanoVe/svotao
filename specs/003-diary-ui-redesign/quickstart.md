# Quickstart and validation: Diary UI Redesign (003)

**Plan**: [plan.md](./plan.md) | **Contract**: [contracts/diary-ui.md](./contracts/diary-ui.md)

This guide covers how to build, test and validate 003. Run every command from the repository root. Record each Q result (pass/fail, date, notes) at the bottom of this file.

## Prerequisites

- macOS with Xcode 27 and the **iOS 27 simulator runtime**. The reference device is the **iPhone Air** simulator.
- XcodeGen, installed once with `brew install xcodegen`.
- Bun/Node for the Nx wrapper. Install the root dependencies with `bun install`.
- The `apple-design` skill at `.claude/skills/apple-design/`, for Q9.
- An optional HTTP proxy (Proxyman or Charles) for Q8.

## Build and test commands (from CLAUDE.md)

```sh
npx nx run svotao-ios:generate   # xcodegen generate (Svotao.xcodeproj is gitignored)
npx nx run svotao-ios:test-kit   # swift test on SvotaoKit (macOS host, fast)
npx nx run svotao-ios:build      # xcodebuild, generic iOS Simulator, no signing
npx nx run svotao-ios:test       # SvotaoTests + SvotaoUITests on iPhone Air (iOS 27)
```

003 adds no new Nx target and does not change `project.yml` or `Package.swift`. New source files are picked up by the existing `sources` paths. Run `generate` after adding files so that Xcode sees them.

To run only the 003 UI tests:

```sh
cd apps/svotao-ios
xcodebuild test -project Svotao.xcodeproj -scheme Svotao \
  -destination 'platform=iOS Simulator,name=iPhone Air' CODE_SIGNING_ALLOWED=NO \
  -only-testing:SvotaoUITests/DiaryRedesignUITests
```

## Launch arguments for manual checks

| Argument | Effect |
|---|---|
| `-uiTesting` | the existing seed: profile, targets and one saved food (002 tests) |
| `-uiTestingDiarySeed` | **003, DEBUG only** (`App/DiaryUITestSeed.swift`). It seeds: entries on 3 of the last 7 days; 30 entries today across the 4 meals; one meal with 5 distinct foods; foods with and without fibre, sugars and salt; fat over target and protein under; 500 ml of water |
| `-AppleLanguages (en) -AppleLocale en_US` | English, US week (Sunday first) |
| `-AppleLanguages (it) -AppleLocale it_IT` | Italian, Monday first |
| `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES` | right-to-left smoke test |

Set them in the scheme (Edit Scheme › Run › Arguments), or use `xcrun simctl launch booted com.svotao.app -uiTesting -uiTestingDiarySeed`.

## Q1. Logic tests (SvotaoKit)

Run `npx nx run svotao-ios:test-kit`.

**Pass**: all suites are green, including the new `DaySummaryTests`, `WeekStripTests`, `MealCardSummaryTests` and `MonogramTests`, and all existing suites. Existing suites must be unchanged: Portability round trip, FoodLookup and so on.

## Q2. App and UI tests, including the 002 regression (SC-004, SC-011)

Run `npx nx run svotao-ios:test`.

**Pass**: all of the following are green.
- `DiaryQueriesTests` and `DiaryRedesignUITests`.
- **Unchanged** 002 tests: `AddFlowUITests` (it taps `diary.addFood` and `diary.addMeal.lunch`, and expects the sheet titled "Pranzo") and `LabelScanFlowTests`.
- `SmokeTests` and `SmokeUITests`.

If any 002 test needs editing to pass, 003 broke FR-036. Fix 003, not the test.

**Layout check for 002's test**: under the plain `-uiTesting` seed (empty day, no suggestions) on the iPhone Air, the lunch card's "+" (`diary.addMeal.lunch`) must be on screen **without scrolling**. A SwiftUI `List` may not create off-screen rows, so if the taller header pushes lunch below the fold, `AddFlowUITests` fails (SC-011). The fix belongs in 003's layout (a more compact header or tiles), not in the test.

## Q3. Glance check (US1, SC-001)

1. Launch with `-uiTesting -uiTestingDiarySeed` on the iPhone Air, at default text size, in light mode.
2. Without scrolling, check that you can see:
   - the large title "Oggi" and the status line;
   - the strip;
   - the goal card "{eaten} / {budget} kcal" with a ring;
   - the three tiles. Protein shows "N g rimasti", and fat shows "N g oltre" with ⓘ and a second lap.
3. Check that the header area (title, status and strip) takes no more than about ⅓ of the screen height.
4. Edit a fat entry to lower it below target. The fat tile switches to "rimasti" at once (US1-5).
5. With a profile that has active energy on (Settings › Salute, on a device with Health data), check that the goal budget includes active energy (US1-6). Skip this step on the simulator if there is no Health data, and say so.
6. **SC-001 user test**: 5 users, each with 3 seconds after opening, say kcal and grams left or over. Pass if at least 4 of 5 are correct.

## Q4. Week strip and day navigation (US2, SC-002)

1. Check that the markers appear only on the seeded days. VoiceOver reads "…, ha voci".
2. Tap the chip of another seeded day. Every block switches, and every meal card is collapsed.
3. Drag the strip right, then left. The week changes, and the selected day does not.
4. Tap "Oggi". Today is selected and the strip is on the current week. "Oggi" disappears.
5. Use the calendar (the date in the toolbar) to pick a date 2 months back. That day is selected and the strip shows its week. **Count the taps** and record them against SC-002, together with the interpretation (research R5).
6. Swipe left on an entry row. Only "Elimina" appears and the day does not change (US2-7).
7. Tap a future day. The Diary shows it and "+" works, and the chip has no marker until you log something (US2-8).
8. Set the device to English with the US region. The week starts on Sunday and the day names are in English. Back in Italian, it starts on Monday.
9. Delete the only entry of a past day. Its marker disappears.

## Q5. Meal cards and preserved behaviour (US3, US4, SC-003, SC-004)

Run this on a day that has data, and on an empty day.

1. Empty day: four cards, each with "0 kcal", "⋯" and "+", and nothing else (SC-003).
2. Tap the lunch card's "+", log a food, and return. The lunch card shows the kcal and one thumbnail, and the other cards are unchanged (US3-1, US3-5).
3. Check the meal with 5 distinct foods: the stack shows 3 discs and "+2". The same food relaunched shows the same disc colour (US3-3, US3-4).
4. Tap a card: it expands, and a second tap collapses it. Expand two cards, switch to the Progressi tab and back: they are still expanded. Change day: everything is collapsed (US4-6).
5. Use the long press or the "⋯" menu, then "Copia da un altro giorno". The existing copy sheet opens and works (US3-6).
6. On an expanded meal, run the US4 checklist and compare each result with `main`:
   - tap an entry to edit its quantity, change its meal, copy it to another day, and delete it from the editor;
   - swipe-delete an entry (no alert);
   - check that the estimate mark is visible on an AI-estimated entry.
7. Check that suggestions and due recurring meals still log, confirm and skip as before (US4-5).
8. Use water "+250 ml" and the custom amount. The card updates (US5-2).

## Q6. Performance (SC-006)

1. Use a Release build on the reference device if available, otherwise the iPhone Air simulator (say which). Launch with `-uiTestingDiarySeed` (30 entries today).
2. **Open time**: open the Diary tab 20 times, cold from another tab, and time how long the header and the first cards take to show. Use Instruments › SwiftUI plus Time Profiler, or an XCUITest `measure(metrics: [XCTClockMetric()])` around waiting for `diary.goalCard`. **Pass**: the 90th percentile is under 1.0 s.
3. **Day switch**: tap a chip and time until `diary.goalCard` shows the new value. **Pass**: under 0.3 s. If this fails, apply the fallback in research R4 and measure again.
4. Note the store size used. Optionally add the 002 debug seed of 20 000 entries, to show that the day and week queries are bounded.

## Q7. Look, accessibility and language (US5, SC-005, SC-009)

1. Check light and dark mode. The header tint is subtle in both and fades into the background, with no light-only colours.
2. Turn on Settings › Accessibility › Display › **Reduce Transparency**, then **Increase Contrast**. The tint is gone, the background is plain, and nothing is lost.
3. At the largest accessibility text size (`accessibility-extra-extra-extra-large`, from Xcode's Environment Overrides or `xcrun simctl ui booted content_size accessibility-extra-extra-extra-large`):
   - no number is clipped;
   - the tiles stack;
   - the strip becomes a scrolling row of chips;
   - every control is at least 44 × 44 pt (check with the Accessibility Inspector).
4. **VoiceOver**: move through the header, the chips, the goal card, the tiles, the water card and the meal cards. Each one reads as a single sentence, as in `contracts/diary-ui.md`. No control is unlabelled.
5. **Reduce Motion**: log or delete an entry. The rings and the fill change without animation.
6. **English** (`-AppleLanguages (en)`): every string in `contracts/diary-ui.md › Strings` is English. Existing strings such as the meal names may stay Italian (known limit, research R15); record them, but they do not fail SC-009.
7. **Right-to-left** launch arguments: the strip, the tiles and the stack mirror, and the digits are not reversed.
8. Run the Accessibility Inspector › Audit on the Diary and the Breakdown. Record the warnings.

## Q8. Daily Breakdown and network (US6, SC-008)

1. Tap the goal card. The Breakdown opens, and Back returns to the same day (US6-1).
2. Compare each row with the sum of the seeded entries (US6-2). Fibre shows "—" on a day where no entry states fibre, and a number on a day where at least one does (US6-3).
3. On **today**, tap the pencil. `TargetsView` opens. Change the kcal and go back. The Breakdown and the Diary show the new budget (US6-4).
   - **Known behaviour**: on a past day, the target stays the one in force that day (research R11).
4. Check that there is no score, grade or red/green anywhere (US6-5).
5. **Network** (SC-008): with a proxy, use the Diary and the Breakdown for a full session (change days, expand cards, log water). **Pass**: no request is caused by the Diary or the Breakdown. Requests from Add/search (002) are out of scope; filter them out.

## Q9. HIG review with `apple-design` (FR-035, SC-010)

1. **Screenshots**: Diary (today with data, empty day, over-target day, day without targets) and Breakdown. Take them in light and dark mode, at the default size and at `accessibility-extra-extra-extra-large`, in Italian and English, on the iPhone Air. Save them under `specs/003-diary-ui-redesign/review/`.
   ```sh
   xcrun simctl ui booted appearance dark
   xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
   xcrun simctl io booted screenshot specs/003-diary-ui-redesign/review/diary-dark-ax.png
   ```
2. **Review 1**: run the `apple-design` skill in Review mode and in Code audit mode. Use the screenshots and the changed sources (`Features/Diary/*`, `DesignSystem/ProgressRing.swift`).
   - Cover the lenses: accessibility, typography, colour, layout, navigation, dark mode and Liquid Glass.
   - Compute contrast with `node .claude/skills/apple-design/scripts/contrast.mjs`, using the asset hex values and the composited tint colour.
   - Write every finding, with its severity and citation, into `specs/003-diary-ui-redesign/design-review.md`.
3. Fix every Critical and High finding. Fix each Medium or Low finding, or defer it with a written reason.
4. **Review 2**: repeat step 2 on the fixed build, and record the result. **Pass**: 0 open Critical or High findings, every deferral has a reason, and both review dates are recorded.

## Q10. Usability task test (SC-007)

Five users each do five tasks:
- find what is left today;
- check what was eaten last Tuesday;
- add food to dinner;
- delete an entry, then undo it;
- open the Breakdown and find fibre.

**Pass**: at least 4 of 5 users complete each task on the first try.

**Note**: "undo an entry" has no control in the Diary. The spec excludes undo (FR-020). Record how users recover, for example by adding the entry again, and flag this task to the spec owner as inconsistent with FR-020.

## Results

| Q | Date | Result | Notes |
|---|---|---|---|
| Q1 | | | |
| Q2 | | | |
| Q3 | | | |
| Q4 | | | |
| Q5 | | | |
| Q6 | | | |
| Q7 | | | |
| Q8 | | | |
| Q9 | | | |
| Q10 | | | |
