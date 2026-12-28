# Quickstart and validation: Lock Screen Rings Widget (007)

**Plan**: [plan.md](./plan.md) | **Contract**: [widget-contract.md](./contracts/widget-contract.md)

Run commands from the repository root. Record results in the table at the bottom.

## Commands

```sh
npx nx run svotao-ios:generate
swift test --package-path apps/svotao-ios/SvotaoKit --filter NutritionCoreTests
npx nx run svotao-ios:build
scripts/test-full.sh -only-testing:SvotaoTests/DaySnapshotTests -only-testing:SvotaoTests/WidgetRefresherTests
```

At the final gate, once:

```sh
bun run test:fast
bun run test:full
scripts/test-inventory.sh
```

Expected inventory: 264 tests (with the `DataEraser` regression test), 9 launches.

## Simulator checks

Add the widget to the lock screen of an iOS 27 iPhone Air simulator.

| # | Do | Expect |
|---|---|---|
| S1 | Open the lock screen widget gallery | "Anelli di oggi" is a separate choice; "Oggi" looks as before |
| S2 | Set targets, log food to reach about 50%, 25%, 75% and 100% | Rings match from outside in |
| S3 | Log, edit, delete, change a target; lock right after each | Rings are right within 5 s |
| S4 | Take one macro 1% over, one 30% over, one above 200%, one at exactly 100% | Short groove, longer groove, full groove, solid ring |
| S5 | Set a macro target to 0; then erase all data | Empty track for that ring; then the placeholder |
| S6 | Tap the widget: app closed; on another day; on another tab; with the breakdown pushed; with a half-filled add sheet open | Today's diary each time; with the sheet open, the sheet and its input are unchanged |
| S7 | Log food, then set the Mac's clock to just before midnight and wait | Rings are empty after midnight without opening the app |
| S8 | VoiceOver or Accessibility Inspector, in Italian and in English | One element, four values with targets; "no target" where missing |
| S9 | Add the existing widgets to the Home Screen | Same look; "kcal left" equals the diary |

## Device checks

| # | Do | Expect |
|---|---|---|
| **D0** | **Before implementing the release step**: with the published build installed through SideStore, add the existing "Oggi" widget | It shows the diary's numbers. If it does not, the App Group is not shared: stop and read research R12 |
| D1 | Install the new build through SideStore and add the rings | Same day and values as the app (SC-008) |
| D2 | Active energy on, walk, open the diary, lock | The calorie ring uses the diary's budget, also after a reload while locked |
| D3 | Log through Siri with the app closed | Rings update within 5 s |
| D4 | Look at the always-on display | Four rings legible, progress distinct from track |
| D5 | Turn off lock screen widget access under "Allow Access When Locked", then lock | Placeholder only; VoiceOver says "Contenuto nascosto." or the system's own text |
| D6 | Restart, do not unlock | Placeholder (four tracks with the fork-and-knife symbol) or the system's hidden state, never progress |
| D7 | Look the next morning before opening the app | Rings of the new day |
| D8 | Ask someone who knows the order to read 10 mixed states | At least 9 right (SC-006) |

## Static checks

- No comments in new or changed code.
- `git diff` shows no change to the view code in `TodayWidget.swift` or `QuickLogWidget.swift`.

## Results

| Check | Date | Result | Notes |
|---|---|---|---|
| S1 | 2026-12-28 | Pass | Separate choice, existing "Oggi" unchanged on the lock screen |
| S2 | 2026-12-28 | Pass | 50%, 25%, 75%, 100% match the diary |
| S3 | 2026-12-28 | Pass after a fix | One reload in 12 was dropped with `AppIntentConfiguration` (R13). With `StaticConfiguration`, 30 of 30 target changes were shown within 5 s |
| S4 | 2026-12-28 | Pass after a fix | A hairline at 12 o'clock on closed rings was removed |
| S5 | 2026-12-28 | Pass after a fix | "Cancella tutti i dati" failed on foods and left the diary in place; now `DataEraser` |
| S6 | 2026-12-28 | Partial pass | App closed, other tab, other day, add sheet open. Not tried: breakdown pushed, text typed in the sheet |
| S7 | 2026-12-28 | Pass, simulated | Day change moved to 60 s ahead in a temporary build, app closed; the Mac clock was not changed |
| S8 | 2026-12-28 | Pass | Spoken labels read from the accessibility tree in Italian and English, including no target |
| S9 | 2026-12-28 | Partial | Lock screen only; Home Screen sizes not tried, their view code is unchanged |
| Design fixes | 2026-12-28 | Pass | Legend page, gallery description, four-track placeholder, wider macro groove and opaque track seen on the simulator: zero, partial, 100%, 130%, over 200% and placeholder are distinct. On the dark wallpaper progress/track is 3.37:1 and track/background 3.88:1. Always-on and a real device not tried |
| 270° arcs, round ends, calories number | 2026-12-28 | Pass | Replaces the closed rings of the rows above. Seen on the simulator lock screen: zero, partial, 100%, 130%, over 200%, placeholder; numbers 2000, 1000, 0, +600, +3600. Always-on and a real device not tried |
| D0 | 2026-12-28 | Fail, fix ready | "Oggi" always shows 0 on the iPhone. Fix in research R12, checked on the simulator with a renamed group; to be confirmed on the device after the next release |
| D0, 0.2.16 | 2026-12-28 | Fail | Widget shows "Apri Svotao". The iPhone uses SideInstaller, whose group name was rejected (research R12); fixed after 0.2.16 |
| SideInstaller group name | 2026-12-28 | Pass, simulated | Same data and group `group.com.svotao.app.TEAM123`: 0.2.16 shows "Apri Svotao", the fix shows 1000 kcal left right after the first launch and 700 after a new entry |
