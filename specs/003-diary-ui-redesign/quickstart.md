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
- delete an entry;
- open the Breakdown and find fibre.

**Pass**: at least 4 of 5 users complete each task on the first try.

**Note**: the Diary has no undo control and the spec excludes undo (FR-020), so the task is only "delete an entry". SC-007 was corrected to match (2026-12-17).

## Results

| Q | Date | Result | Notes |
|---|---|---|---|
| Q1 | 2026-12-17 | PASS | `npx nx run svotao-ios:test-kit`: all suites green, including `DaySummaryTests` (20), `WeekStripTests` (11), `MealCardSummaryTests` (10), `MonogramTests` (7). Existing suites unchanged. |
| Q2 | 2026-12-17 | PASS | Full suite at 13:21: 27 unit tests pass (incl. `DiaryQueriesTests`); `AddFlowUITests` 5/5, `LabelScanFlowTests`, `ScreenshotTour`, `Smoke` pass, with no edit to the 002 tests; `DiaryRedesignUITests` 36/36. The class was then restructured into 9 flow tests (one per story, AX, English) plus 3 env-gated tools: 12 executed, 3 skipped, 0 failures; the US4 flow was re-run and passes. Layout check (SC-011): the lunch "+" (`diary.addMeal.lunch`) is hittable without scrolling on the iPhone Air; it is asserted in `testUS3EmptyDayMealCards` and passes. Scope guard (T063): no changes in the 002/collision files; `SvotaoApp.swift` differs only by the DEBUG seed block; `DiaryDayView.swift` only in the `DiaryDayView` struct. Note: the final T071 gate after the test slimming has not been run. |
| Q3 | 2026-12-17 | PARTIAL: automated part passes; **manual — to do by the user** | Passes: the US1 flow test (goal card, tiles, protein "rimasti" / fat "oltre" states, fat edit switching the tile, step 4) and the review screenshots (`review/diary-today-*-default-*.png`, `us1-light.png`) show the large title, strip, goal card and tiles. **Not done**: the header at no more than ⅓ of the screen height was not measured; the SC-001 5-user test (step 6) was not run; US1-6 (active energy from Health data, step 5) is **skipped**: the simulator has no Health data. **Manual — to do by the user**: (a) launch `-uiTesting -uiTestingDiarySeed` on the iPhone Air, default size, light; check the header (title, status line, strip) is about ⅓ of the screen at most (step 3); (b) on a device with Health data, Settings › Salute with active energy on: the budget includes it (step 5); (c) SC-001: 5 users, 3 seconds each after opening, say kcal and grams left or over; pass if at least 4 of 5 are correct (step 6). |
| Q4 | 2026-12-17 | PARTIAL: automated part passes; **manual — to do by the user**. SC-002: **4 taps via the calendar; spec says 3** | The US2 flow test passes (markers only on seeded days, chip switch collapses every card, "Oggi" returns to today and disappears, swipe-delete on an entry leaves the day unchanged, future day shows with "+" working, English/US week starts on Sunday). Tap count for a date two months back with the native calendar: open the calendar, month chevron twice, the day = **4 taps** (or 2 taps plus 2 month swipes). The spec was not changed (FR-034, R5): the spec owner decides whether swipes count as gestures or SC-002 is relaxed to 4. **Manual — to do by the user** (the VoiceOver part of step 1, and a final look): VoiceOver reads "…, ha voci" on the marked chips (step 1); repeat steps 3 and 9 by hand if wanted (strip drag keeps the selected day; deleting the only entry of a past day removes its marker). |
| Q5 | 2026-12-17 | PARTIAL: automated part passes; **manual — to do by the user** | Passes: US3 empty-day flow (four cards with "0 kcal", "⋯" and "+" only, SC-003), US3 logging from the lunch card, thumbnail stack and "+2" for the 5-food meal, expand/collapse and persistence across tabs, US4 expand/edit/delete flow (edit quantity, change meal, copy to another day, delete from editor, swipe-delete without alert), US5 water flow (+250 ml and custom amount). The 002 regression tests pass unchanged (SC-004, SC-011). **Not done**: the step-6 comparison against `main` by hand, the estimate mark on an AI-estimated entry by eye, and suggestions / due recurring meals (step 7) by hand. **Manual — to do by the user**: run steps 6 and 7 on a day with data and compare with `main`; check the estimate mark; check that suggestions and due recurring meals log, confirm and skip as before. Note for the test owner: at AX5, `testUS4ExpandEditDeleteFlow` fails at "no hittable diary entry for olive oil" (scroll budget of `scrollToEntryRow`, review 3); it passes at `large` and was not changed. |
| Q6 | 2026-12-17 | FAIL (open p90 3.023 s vs 1.0 s, from process start; switch p90 0.158 s vs 0.3 s, PASS) | Device: iPhone Air simulator (iOS 27.2), Debug build, 30-entry seed. In-app timing with `-diaryPerf` (DEBUG only, `DiaryDayView.Perf`), 10 cold launches. **open_ms** (process start to first goal card `onAppear` plus one main-queue hop): p50 2.573 s, p90 3.023 s; samples (ms): 3023, 2734, 2465, 2573, 2506, 3448, 2703, 2510, 2761, 2555. **view_ms** (`DiaryDayView` first `onAppear` to the same point, the part the Diary controls): p50 287 ms, p90 308 ms; samples (ms): 380, 299, 278, 283, 287, 278, 302, 272, 308, 300. **switch_ms** (day set to goal card `onAppear` plus one hop; 20 switches per launch, first switch of each launch dropped as warm-up, n=188): p50 133 ms, p90 158 ms, max 228 ms. Raw output: /private/tmp/claude-501/s/578355412878/scratchpad/perf-inapp.txt. R4 fallback not applied (switch p90 under 300 ms). Debug build on a simulator is a worse case than Release on device. Superseded (XCUITest overhead, not comparable): `testPerformanceColdOpenDiary` open p90 7.058 s (includes XCUITest launch overhead) and `testPerformanceDaySwitchToYesterday` switch p90 0.843 s (includes tap and idle-wait overhead). |
| Q7 | 2026-12-17 | PARTIAL: automated and review part passes; **manual — to do by the user** | Done: light and dark and AX5 captures reviewed in reviews 1–3 (`review/`); 0 open Critical or High, no clipped numbers or mid-word breaks after the fixes (CR1, H2–H5, N1–N3 confirmed fixed by capture). **Reduce Transparency**: the header tint is gone (`diary-today-light-default-it-reducetransparency.png`). **Increase Contrast** was applied on the simulator (review 2, `diary-today-*-default-it-increasecontrast.png`); the high-contrast `secondaryLabel` value was not verified. **English**: the English UI test (T061) passes and 003's strings were checked (T060). Open below High: N7 (Medium, "Aggiungi a…" truncated at AX5, VoiceOver reads the full title; fix proposed in `MealCardView.swift`). Not verified in the reviews: Breakdown at AX (fixed in code, not seen), over-target day (kcal), three-digit "+N". **Manual — to do by the user**: (1) VoiceOver on a device through header, chips, goal card, tiles, water card, meal cards: one sentence each, no unlabelled control (step 4); (2) Reduce Motion: log or delete an entry, rings and fill change without animation (step 5); (3) right-to-left launch (`-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`): strip, tiles and stack mirror, digits not reversed (step 7); (4) Accessibility Inspector › Audit on the Diary and the Breakdown, record warnings, and check every control is at least 44 × 44 pt at AX5 (steps 3 and 8); (5) Increase Contrast by eye if wanted. Localisation note: CLDR it_IT does not group 4-digit numbers ("2150"; "12.500" for 5 digits), and on iOS 27 `%lld` is grouped too in en_US ("1,140", verify-first T005); the rule of `format: .number` with `%@` keys is kept. R15 was corrected in research.md on 2026-12-17. |
| Q8 | 2026-12-17 | PARTIAL: automated part passes; **manual — to do by the user** | Passes: the US6 flow test (goal card opens the Breakdown, Back returns to the same day, rows match the seed, fibre "—" or a number, no score/grade/red-green) and the Breakdown screenshots (`review/breakdown-*-default-*.png`). SC-008 static check only (T063): no `URLSession`, `URLRequest` or `AsyncImage` in `Features/Diary`. This is **not** a proxy inspection. **Manual — to do by the user**: (1) pencil on **today**: tap it, `TargetsView` opens, change kcal, go back, the Breakdown and the Diary show the new budget (step 3; a past day keeps its own target, R11); (2) SC-008 network check: with Proxyman or Charles, use the Diary and the Breakdown for a full session (change days, expand cards, log water); pass if no request comes from them (Add/search requests of 002 are out of scope) (step 5). |
| Q9 | 2026-12-17 | PASS | `apple-design` reviews, all dated 2026-12-17: review 1 (1 Critical, 4 High, 5 Medium, 6 Low), review 2 FAIL (2 High open: H5, N1), review 3 (T069) **PASS: 0 open Critical, 0 open High**. Every deferral (M1, M2, M4, L1, L4, L5) has a written reason; N4 accepted. One open Medium: N7. Findings and citations in `design-review.md`; screenshots in `review/` (light/dark, default/AX5, it/en). Gaps listed there: Breakdown at AX, over-target day, VoiceOver on a device. |
| Q10 | | **manual — to do by the user** (not run) | SC-007 5-task test with 5 users: find what is left today; check what was eaten last Tuesday; add food to dinner; delete an entry; open the Breakdown and find fibre. Pass: at least 4 of 5 users complete each task on the first try. The SC-007 inconsistency is resolved: task 4 now reads "delete an entry". |

### Open items

- **Pending user decision (Q6, SC-006)**: does "opens in under 1 second" mean cold app launch or opening the Diary? Figures: Diary view appear to goal card p50 287 ms, p90 308 ms (PASS); cold launch to goal card p50 2.573 s, p90 3.023 s (FAIL against 1 s; about 2.2 s is app startup before the Diary appears, outside 003). Day switch p90 158 ms (PASS under 0.3 s). Debug build on a simulator.
- **Manual items still to do by the user**: Q3 (header at most ⅓ of screen; SC-001 5-user test; US1-6 with Health data), Q4 (VoiceOver marker reading), Q5 (steps 6–7 compared with `main`), Q7 (VoiceOver on a device, Reduce Motion, right-to-left, Accessibility Inspector audit and 44 pt check), Q8 (pencil on today; SC-008 proxy check), Q10 (SC-007 5-task test).
- **Spec issues for the spec owner**: SC-002: accepted as is by the spec owner (4 taps via the calendar). SC-007: resolved, task 4 now reads "delete an entry". R15: resolved (corrected 2026-12-17: it_IT does not group 4-digit numbers, and `%lld` is grouped on iOS 27).
- **Not run**: T071 final gate after the UI test slimming.

**Closed 2026-12-17 by the spec owner.** Q6 is accepted on the Diary-screen reading of SC-006 (view appear → goal card p90 308 ms; day switch p90 158 ms); cold app launch (p90 3.0 s) is app startup outside 003. The manual checks in the open items above were not run before closing.
