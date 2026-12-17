# Verify-first results (T003, T004, T005)

Device: iPhone Air simulator `03A19B3E-897A-47F0-8427-F64472D16F62` (iOS 27), app `com.svotao.app`, launched with `-uiTesting -uiTestingDiarySeed`. Screenshots are in `specs/003-diary-ui-redesign/verify-first/`. Every temporary change was removed by editing; `git diff` on `DiaryDayView.swift` and `Localizable.xcstrings` is empty afterwards.

## T003 (R6): status line under the large title

**Tried:** one temporary line on the `List` in `DiaryDayView.swift`: `.navigationSubtitle("1.140 kcal rimaste")`. Built, installed and launched on the seeded diary (today, 30 entries).

**Evidence:**
- `t003-default.png` (text size `large`): the subtitle "1.140 kcal rimaste" shows directly under the large title "giovedì 17 dic". Not truncated.
- `t003-ax5.png` (text size `accessibility-extra-extra-extra-large`): the subtitle is fully visible under the title, on one line, with no truncation. The title also stays on one line.

**DECISION:** use `.navigationSubtitle` (R6 primary). The R6 fallback (a `.subheadline` `.secondary` first row) is not needed. T027 follows this.

## T004 (R4): day-switch time with `.id(day)`

**Tried:** a temporary child view `VerifyIDWrapper(day:)` wrapped around the `List`, which applied `.id(day)` to the content. A temporary UI test (`VerifyFirstDaySwitchUITests`, since deleted) ran on the seeded diary. Each sample: untimed tap on the previous-day chevron until yesterday's title shows, then a timed tap on the next-day chevron until today's title shows (today has 30 seeded entries). Ten samples per run.

**Method note:** I first tried `measure(metrics: [XCTClockMetric()])` with `startMeasuring()`/`stopMeasuring()`. It failed with `-stopMeasuring shouldn't be called in autoStop mode`, even with `XCTMeasureOptions.invocationOptions = [.manuallyStart]`. So I timed the tap with `Date()` in a loop and printed each sample from the test log. The timed span includes XCUITest's own tap and wait handling, so the absolute values include harness overhead.

**Measured (copied from the test output):**

| Run | Samples (s) | Average |
|---|---|---|
| Baseline, no `.id(day)` | 2.353, 2.309, 2.320, 2.367, 2.349, 2.336, 2.345, 2.323, 2.330, 2.304 | **2.334 s** |
| With `.id(day)` wrapper | 2.485, 2.416, 2.373, 2.392, 2.431, 2.376, 2.378, 2.404, 2.396, 2.387 | **2.404 s** |

**What this does and does not show:**
- The wrapper adds about 0.07 s on average in this harness. That difference is small against the spread of the samples.
- Both figures are far above the 0.3 s limit (SC-006). The harness cannot tell how much of that is app rendering and how much is XCUITest waiting for the app to become idle. So the 0.3 s check is **not settled** by these numbers. Q6 still needs an Instruments measurement (Time Profiler or SwiftUI instrument on a day switch) before SC-006 can be claimed.
- Nothing was measured on the R4 fallback (a single `DiaryDayContent` with a `day`-keyed query), because the `.id(day)` result did not show a difference that would justify it.

**DECISION:** keep `.id(day)` (R4). The fallback is not needed on this evidence; the 0.3 s figure must still be confirmed with Instruments under Q6.

## T005 (R15): number grouping and generated localisation keys

**Tried:** two temporary catalogue keys with `en` values (`state: translated`), and a temporary two-line view at the top of the diary list:
- `Text("\(1140) kcal rimaste")`
- `Text("\(1140, format: .number) kcal rimaste")`

Launched with `-AppleLanguages (en) -AppleLocale en_US`. The task text lists the second key as "%@ kcal rimasti"; I used "rimaste" to match the rendered text, because the key has to match what Swift generates.

**Generated keys** (from the compiler's `DiaryDayView.stringsdata`, built with `SWIFT_EMIT_LOC_STRINGS`):
- `%lld kcal rimaste` for the plain `Int`
- `%@ kcal rimaste` for `.number`

**Evidence:**
- `t005-en.png`: both lines render as "1,140 kcal remaining". The plain `Int` line is **grouped**, which contradicts R15's earlier claim that it shows "1140" (corrected in research.md R15, 2026-12-17).
- `t005-en-int-control.png`: a control run. The `%lld` key's English value was set to "%lld kcal INT-KEY" to show which key each line resolved to. The first (plain `Int`) line shows "1,140 kcal INT-KEY", so it did resolve to the `%lld` key and was still grouped. The second (`.number`) line shows "1,140 kcal remaining", so it resolved to the `%@` key.

**Finding:** on iOS 27, en_US, `Text` with an `Int` interpolation (`%lld`) is grouped as well. R15's statement "an `Int` renders without grouping" is wrong for this runtime. Italian (it_IT) was not run, so the separator there is not measured here (measured later: it_IT shows "2150", with no grouping for 4-digit numbers, and "12.500" for 5 digits).

**DECISION:** keep R15's rule of `format: .number` with `%@` keys for every visible number. It gives explicit grouping that does not depend on the runtime's `Int` handling, and the generated keys are as above. The R15 sentence about `Int` was corrected in research.md on 2026-12-17.

## Cleanup

- `Svotao/Features/Diary/DiaryDayView.swift`: temporary subtitle, wrapper and view removed.
- `Svotao/Resources/Localizable.xcstrings`: temporary keys removed; file parses as JSON.
- `SvotaoUITests/VerifyFirstDaySwitchUITests.swift`: deleted; `xcodegen generate` re-run.
- Text size reset to `large`.

## T066 review screenshots (2026-12-17)

- Captured 16 Diary PNGs under `specs/003-diary-ui-redesign/review/` (today and empty, light and dark, default and AX, it and en) on the second iPhone Air (DED5F746…). The Breakdown and the day-without-targets state are not captured (see the T066 report).
- Reduce Transparency via `defaults write com.apple.Accessibility ReduceTransparencyEnabled -bool true` works on the simulator. The header's blue tint is gone: it renders as flat grey, and the rest of the layout is unchanged. Screenshot: `diary-today-light-default-it-reducetransparency.png`.
- Increase Contrast was set through `EnhancedBackgroundContrastEnabled` and Darken System Colors through `DarkenSystemColors`. Both wrote without error, but no separate screenshot was taken for them.
- All accessibility defaults were reset to false, and appearance and content size were reset to light and large.
