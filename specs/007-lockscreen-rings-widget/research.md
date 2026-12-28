# Research: Lock Screen Rings Widget

**Feature**: 007 | **Spec**: [spec.md](./spec.md) | **Date**: 2026-12-27

Paths are relative to `apps/svotao-ios/` unless they start with `scripts/`. "Verified" means read in this repo, in the iOS 27.3 SDK interfaces, in SideStore source, or run locally. "Inferred" means it still needs the device or simulator check named in [quickstart.md](./quickstart.md).

## R1. One source for the numbers: `DaySummary`

- **Decision**: `DaySnapshotBuilder.build` calls `DaySummary.make` (NutritionCore), the function the diary already uses. `DaySnapshot` stores that `summary`; its old properties (`kcalEaten`, `kcalTarget`, `protein`, ...) become computed properties over it.
- **Rationale**: Same totals, targets, budget and zero-target rule as the diary (FR-004, FR-013) without a second formula. Existing widget views compile unchanged.
- **Alternatives**: Add active energy to `kcalTarget` by hand (a second copy of the budget rule); reuse `DayRingsModel` (app-only, no "no target" state).
- **Effects to accept**: A zero target becomes `nil` in the existing widgets, as in the diary. `TodaySummaryIntent` and `LogFoodIntent` use the same snapshot, so their "kcal left" also includes active energy.
- `TargetSet.targetValues` is now in `Features/Diary/DiaryDayContent.swift`, which the extension does not compile. Move it to `Persistence/Models/Models.swift`.

## R2. Active energy: day-stamped last known value in the App Group

- **Decision**: The app writes `ActiveEnergyReading` (day key and kcal) to the App Group defaults each time it measures today. The builder reads it, and uses it only if its day key matches the entry's day and the profile has both `useActiveEnergy` and `healthKitEnabled`.
- **Rationale**: HealthKit is unreadable while locked (`HKErrorDatabaseInaccessible`, verified in the SDK header), which is when the widget reloads. The day stamp makes yesterday's value expire. Checking the profile flags at read time makes switching the setting off work at once.
- **Provider change**: `ActiveEnergyProvider` now separates "no samples" from "could not read". `HKError.errorNoData` and a nil sum mean 0. Any other error means unknown: nothing is written, and the stored value for that day is returned. The diary and the widget therefore show the same budget.
- **When it is measured**: today, on every activation of the app and when the active energy setting changes (`RootView`), and the shown day in `DiaryDayView` on the same triggers. Today `DiaryDayView` measures only when the day changes, so it can be stale after a long pause or a settings change.
- **Alternatives**: HealthKit query in the widget (fails when locked); storing it in SwiftData (a model change for a cache); HealthKit background delivery (new entitlement, and the spec accepts "last known").

## R3. Reloading: one save hook plus a flush when the app leaves the foreground

- **Decision**: New `WidgetRefresher` (app target) observes `ModelContext.didSave` for every context in the process. While the app is active it waits 1 s and coalesces. When the scene stops being active it reloads at once if something is pending. A save that arrives while the scene is not active reloads at once.
- **Rationale**: Saves are in about 20 places and future ones would be missed. The debounce turns a burst (entry, `HabitCache.rebuild`, reminders) into one reload. The flush covers "log, then lock immediately" (SC-003). Reloads requested while the app is in the foreground do not count against the WidgetKit budget.
- **No filtering by entity**: The refresher treats every save as relevant. The cost is one extra reload at launch from `HabitCache.rebuild`. Filtering would depend on the shape of the notification's `userInfo`, for little gain.
- **No loop**: A reload runs the provider in the extension process, which only reads, and the app never saves in response to a reload.
- **What stays**: `IntentStore.didWrite()` stays as it is; it is the path for widget buttons (extension process) and for intents (FR-009). `SettingsView` keeps its water toggle reload, because that is a defaults change, not a save.
- **Explicit requests**: `ActiveEnergyProvider` after a changed reading, and `EraseAllView.wipe()`, because defaults changes and batch deletes may post no `didSave`.
- **Alternatives**: A call at every save site (easy to forget); `DiaryEvents` (misses targets, profile, restore, erase); only the scene change (misses background writes).

## R4. Timeline: now, next midnight, hourly reload

- **Decision**: The provider returns two entries: `now` and the next start of day. The second is built with `now` = that midnight, so it uses the next day's entries (normally none), the next day's target and no active energy. Reload policy: `.after(min(now + 1 h, next midnight + 60 s))`.
- **Rationale**: The day changes even if the system refuses a reload (FR-011, SC-005), because the entry is already in the timeline. With R3 the periodic reload is only a fallback. The current 15 minutes asks for 96 reloads a day; Apple describes a typical budget of about 40 to 70, so asking hourly leaves room for the reloads that matter.
- **Midnight**: The end of `calendar.dateInterval(of: .day, for: now)`, which is correct on DST days (contract section 2).
- **Alternatives**: Only `.after(midnight)` (late if postponed); a hard-coded zero entry (wrong when the user planned food for tomorrow).
- **Time zone change**: `Calendar.current` is read at each load, as in the diary. The rings correct themselves at the next reload or app activation.

## R5. Pure logic in NutritionCore

- **Decision**: Two new files, `WidgetRings.swift` (geometry in units, `RingFill`) and `DayTimeline.swift` (`nextMidnight`, `reloadDate`, `ActiveEnergyReading`). Views and localised strings stay in the extension.
- **Rationale**: Host-tested in the fast tier. The extension already links NutritionCore.
- **Alternatives**: Logic in the extension (no test target can import it); a new package product (not needed).

## R6. Ring geometry

- **Decision**: All sizes are in units of 1/58 of the slot side, so the same proportions hold from 58 pt to 76 pt. Outer inset 0.5, gap between rings 1.75.

| Ring | Width | Centre radius | Groove (lap) |
|---|---|---|---|
| Calories | 5.5 | 25.75 | 1.5 |
| Protein | 3.25 | 19.625 | 1.25 |
| Carbohydrates | 3.25 | 14.625 | 1.25 |
| Fat | 3.25 | 9.625 | 1.25 |

- **270° arcs, open at the bottom** (user decision): from 135° to 45° clockwise through the top (`WidgetRings.sweep` 0.75).
- **Round line caps** (user decision). The first design used butt caps because a closed 360° ring at 95% would look full. With an open arc the end of the track stays visible, so 95% and 100% are still distinct.
- **Number in the opening**: calories left, as in the existing "Oggi" gauge; "+" and the excess when over; eaten when there is no target. Size 11 units, semibold, rounded, monospaced digits, centred 22.5 units below the centre in a box of 29 x 13. It shrinks to 70% at most for five characters. The centre hole stays empty.
- **Visibility limits**, as arc length in units: at least 2.5 for any intake above zero, at least 2 left open below target, at least 5 of excess. The worst case is the fat ring (arc length 45.4): 5.5%, 4.4% and 11%. Between these limits the arc is exact.
- **Under, at and over follow the diary's rounding** (`MacroProgress.state`): `.left(0)` with something eaten is a full ring.
- **Alternatives**: Equal widths (FR-002 wants calories thicker); `ProgressRing` (glass effect, app-only).

## R7. Second lap: a groove in the ring

- **Decision**: The arc is drawn full, then a thin round-ended groove is cut out of it (`Path.subtracting`) from its start to the excess. At 200% or more the groove runs along the whole arc.
- **Rationale**: It needs no colour, opacity or shadow. 100% is solid; 200% is double along the whole arc; 97% leaves some track visible. The groove length also shows how much is over. It is plain geometry with no blend modes, which the system's tinting could alter.
- **Alternatives**: A notch at the lap end (at 200% it sits at the end and looks like 97%); a brighter second lap (at 200% equals 100%); darkening and shadow as in `ProgressRing` (lost in a single tint).
- **Risk**: The groove is 1.25 pt (about 3.75 px at 3x) on macro rings at 58 pt. If the device check for SC-006 fails, reconsider the notch capped at 95% of the lap.

## R8. Rendering, always-on and background

- **Decision**: The rings use a single tint in every mode: progress is `Color.primary`, and the whole view is `widgetAccentable()`. The track is an opaque grey, `Color(white: 0.35)`, or `0.30` when `isLuminanceReduced`. The configuration uses `contentMarginsDisabled()` and a clear container background.
- **Rationale**: Position and thickness identify the rings (FR-006). An opaque track keeps its grey level under the system's tint, and progress is never faded, so both stay legible on the dimmed display (FR-018).
- **Assets**: None. The widget does not compile `Colors.xcassets`: the `SvotaoWidgets` sources in `project.yml` have no asset catalog. The full-colour branch is removed, so the widget uses none of the ring colours.
- **Alternatives**: Per-nutrient colours in full colour (dropped: the rings are already identified by position and thickness, and the colours disappear in a single tint); `AccessoryWidgetBackground` (reduces the track's contrast).

## R9. States, privacy and accessibility

- **Decision**: The placeholder is the four ring tracks, drawn with the same geometry from the same `RingSlotView` code, all `.empty`, with the `fork.knife` symbol at 10.5 units in the centre. It is used when the snapshot is nil (unreadable), when `hasProfile` is false, and when `redactionReasons` is not empty. Four empty tracks appear for a true zero or missing targets, without the symbol.
- **Risk**: With the symbol removed, the placeholder and a true zero look alike. Quickstart S5 and D6 check that the symbol is what tells them apart.
- **Privacy**: The rings are `.privacySensitive()` and the view also switches on `redactionReasons`, for both the image and the spoken label. Inferred: the system uses `.privacy` or `.placeholder` for a locked device with "Allow Access When Locked" off. Both are handled the same way; quickstart D5 checks it.
- **Gallery**: With no profile the gallery preview shows sample rings (50%, 25%, 75%, 100%), in this widget only, with its own spoken sentence `rings.spoken.sample`.
- **VoiceOver**: One element. The label has four sentences built from `summary`. `target == nil` says "no target". The hidden state and the unavailable state each have their own sentence and no values.
- **Alternatives**: A dashed circle as the placeholder (replaced in the design review, it does not match the rings); empty tracks with no symbol (identical to a true zero).

## R10. Tap opens today's diary

- **Verified**: `RootView.onOpenURL` handles only file URLs, that is `.svotao` backups opened through `CFBundleDocumentTypes`. Nothing handles any other URL.
- **Decision**: The widget sets `.widgetURL(SvotaoLink.today)` (`svotao://today`). If anything is presented modally, `RootView` does nothing, so unsaved input survives. Otherwise it selects the diary tab, sets `selectedDay = Day.today()` and increments `homeRevision`, which is the `.id` of the `TabView`.
- **Rationale**: Pushed screens live inside the diary, settings and progress, each with private state. Changing the identity resets all of them, including the breakdown pushed in the diary and the week strip position. Sheets are opened from many views with private state, so the check is made once on the window's root view controller (`presentedViewController`). `selectedDay` is not touched while a sheet is open, because `AddFoodSheet` saves on that day.
- **No URL type in Info.plist**: WidgetKit hands `widgetURL` to the containing app directly, so no scheme is registered and other apps cannot use it. Inferred; quickstart S6 checks it. If the check fails, add `CFBundleURLTypes` with `svotao` to `Svotao/Info.plist`.
- **Existing widgets** keep their present tap behaviour.
- **Alternatives**: `Link` (not for accessory families); an `OpenIntent` with a stored flag as in `PendingScanStore` (more moving parts); resetting each sheet by hand (new sheets would be missed).

## R11. Strings

- **Decision**: New `SvotaoWidgets/Localizable.xcstrings`, source language `it`, translation `en`, with only the keys of contract section 6. Every key is explicit and has `extractionState: manual`.
- **Rationale**: FR-019 covers the new widget only. Existing widget texts are not in the catalog, so they still show their Italian key.

## R12. App Group under SideStore (release risk, SC-008)

**Verified**

1. `scripts/ios-release.sh` builds with `CODE_SIGNING_ALLOWED=NO`. In the current `build-ipa/Payload/Svotao.app`, `codesign -d` reports "code object is not signed at all" for both the app and `SvotaoWidgets.appex`, so neither carries any entitlement.
2. SideStore (`develop`, read on 2026-12-27) reads entitlements from the executable. With no app groups there it skips the group assignment (`FetchProvisioningProfilesOperation.updateAppGroups`), and when signing it removes every profile entitlement the executable does not have (`ALTSigner`).
3. When groups are present, SideStore registers `<group>.<TEAMID>`, so `group.com.svotao.svotao` becomes `group.com.svotao.svotao.<TEAMID>`. The `AppGroupIdentifier` key in Info.plist is not rewritten. Current SideStore source has no `ALTAppGroups` key; AltStore writes it.
4. Ad-hoc signing a copy of the built appex with `codesign -f -s - --entitlements` embeds the group correctly.

**Inferred**

- On a SideStore install of 0.2.15, `containerURL(forSecurityApplicationGroupIdentifier:)` is nil in both processes, so `PersistenceController.storeURL()` falls back to each process's own Application Support. The app works; every widget sees an empty store. The rings widget would then show its placeholder permanently.
- A SideStore user can edit entitlements by hand, so a given device may differ. The installed SideStore version may also differ from `develop`.

**D0 result (2026-12-28)**: failed. On the user's iPhone the existing "Oggi" widget always shows 0, which matches the inference above.

**Decision** (implemented)

- `scripts/ios-release.sh` ad-hoc signs the appex and then the app with the App Group only, and stops if either lacks it. HealthKit is left out on purpose, so Health behaves as before. `--build-only` makes the IPA without publishing.
- `AppGroupResolver`: the configured identifier comes first, then the groups of `embedded.mobileprovision` that extend it (`<group>.<TEAMID>`, SideStore), then every other group of the profile in alphabetical order (SideInstaller); the first with a container wins.
- The app asks for a widget reload at every launch, so widgets do not stay on "Apri Svotao" after the first copy.
- `StoreRelocator`: before the store opens, the app copies the old store, its WAL and its external files into the group, once. The main file gets its final name last, so a partial copy is never opened. The old files are kept. If the copy fails, the app keeps using the old store. Defaults are copied once, without overwriting.
- The extension never creates a store: without a shared one it reports "unreadable" ("Apri Svotao", or the rings placeholder) instead of 0.

**Verified on the simulator**: a build without the entitlement (iOS logs "client is not entitled"), then an update with `<group>.TEAM123` and a fake profile. Diary and defaults were carried over, and both widgets showed the diary and followed a new entry.

**SideInstaller** (source read on 2026-12-28, 2.7.2; the user's installer): it ignores the entitlements in the IPA. For every app it registers one group, `group.<main bundle id>.<TEAMID>` (here `group.com.svotao.app.<TEAMID>`), assigns it to the app and its extensions, and puts the main profile in both bundles. It writes `ALTAppGroups` only for SideStore, LiveContainer and AltStore. So 0.2.15 already had a group under a name the app did not look for, and 0.2.16 still rejected it because it accepted only names extending the configured one.

**Not verified**: a real install with SideInstaller or SideStore. Export a backup first.

**Known limit**: changes made after the copy stay in the group. If a later install loses the group, the app opens the old store again, without them.

**Alternatives**: Hard-coding a team id (private, and different per user); dropping the group (the widget cannot work).

## R13. Rings widget uses StaticConfiguration

- **Decision**: `RingsWidget` uses `StaticConfiguration` with its own `RingsProvider: TimelineProvider` and no `WidgetConfigurationIntent`. The shared snapshot and timeline code moves to `WidgetLoader.previewEntry(isGalleryPreview:)` and `WidgetLoader.timeline(entries:now:)`, which both providers call.
- **Rationale**: In the simulator logs WidgetKit sometimes could not resolve the parameterless `SvotaoConfigIntent` ("No AppIntent in timeline(for:with:)") and dropped the reload for an hour. A static configuration has no intent to resolve. The existing two widgets keep their `AppIntentConfiguration`, so already placed widgets are not at risk.
- **Alternatives**: Keep `AppIntentConfiguration` and accept the dropped reloads; move all three widgets to `StaticConfiguration` (would change the kinds' configuration for placed widgets, and the `today` and `quickLog` widgets were not part of the report); give the rings a new intent with parameters (more UI for no gain, and the same resolution path).
