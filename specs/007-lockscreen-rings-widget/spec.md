# Feature Specification: Lock Screen Rings Widget

**Feature Branch**: `007-lockscreen-rings-widget`

**Created**: 2026-12-27

**Status**: Draft

**Input**: User description: "widget lockscreen di svotao 1 unità che mostra 4 anelli nestati con calorie e macro" (a Svotao lock screen widget taking one slot, the small circular size, showing four concentric rings: calories, protein, carbohydrates and fat)

> **Relation to earlier specs**: This feature adds one widget to those defined in `specs/001-svotao-ios-tracker/spec.md`. It also delivers, for every Svotao widget, what 001 intended: widgets follow each diary change and agree with the diary. Over-target and no-target behaviour follows `specs/003-diary-ui-redesign/spec.md`, adapted to a very small space.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See my day on the lock screen (Priority: P1)

The user adds a new Svotao widget to one slot of their lock screen. Without unlocking or opening anything, they see four rings, one inside the other. From the outside in they are calories, protein, carbohydrates and fat. Each ring is a 270° arc, open at the bottom, that fills clockwise from the bottom left as today's intake approaches its target. In the opening, a number shows the calories left.

**Why this priority**: This is the request itself. The existing one-slot widget shows calories only, so the user cannot see how the macros are going without opening the app.

**Independent Test**: With a profile and targets set, log food so that each of the four values is at a different fraction of its target. Add the widget and compare each ring with the diary.

**Acceptance Scenarios**:

1. **Given** the lock screen widget gallery, **When** the user looks for Svotao widgets, **Then** the rings widget is offered as its own choice for one slot, and the existing calorie gauge is still offered and looks as before.
2. **Given** calories are at 50% of the budget, protein at 25%, carbohydrates at 75% and fat at 100%, **When** the widget is shown, **Then** the rings from outside in are half, a quarter, three quarters and completely full.
3. **Given** the lock screen draws widgets in a single tint, **When** the widget is shown, **Then** the four rings are still separate and recognisable by their position, and the calorie ring is visibly the thickest.
4. **Given** the widget is shown, **When** the user taps it and unlocks if asked, **Then** the app opens on today's diary.

---

### User Story 2 - The rings are always current (Priority: P2)

After the user logs, edits or deletes food, or changes a target, the rings reflect it the next time they look at the lock screen. At midnight the rings start again for the new day.

**Why this priority**: Rings that lag behind what the user just logged are worse than no rings. Today, changes made inside the app reach widgets only at a later periodic update.

**Independent Test**: With the widget on the lock screen, log, edit and delete food in the app, log through Siri or a shortcut, and change a target. Return to the lock screen after each action. Check once more after midnight without opening the app.

**Acceptance Scenarios**:

1. **Given** the widget is on the lock screen, **When** the user logs food in the app and returns to the lock screen, **Then** the rings include it.
2. **Given** an entry counted in the rings, **When** the user edits or deletes it in the app, **Then** the rings reflect the new totals.
3. **Given** the app is closed, **When** the user logs food through Siri, a shortcut or a widget button, **Then** the rings include it.
4. **Given** the user changes a calorie or macro target, **When** they return to the lock screen, **Then** the rings are measured against the new target.
5. **Given** active energy counts toward the budget and the diary shows an adjusted budget, **When** the widget is shown, **Then** the calorie ring is measured against that same budget.
6. **Given** food was logged yesterday, **When** the day changes and the app is not opened, **Then** the rings show the new day, empty if nothing has been logged for it.

---

### User Story 3 - Honest, private and accessible in every state (Priority: P3)

The rings never suggest something false. Going over a target looks different from just reaching it, missing information never looks like "nothing eaten", content is hidden on the lock screen when the user's device settings ask for it, and a screen reader can state the exact values.

**Why this priority**: These states are less frequent than the everyday glance, but a misleading or revealing widget would make the user remove it.

**Independent Test**: View the widget with a value over target, a value above twice its target, a macro without a target, no profile, content hiding enabled on a locked device, a screen reader on, a dimmed always-on display, and in Italian and English.

**Acceptance Scenarios**:

1. **Given** one value is exactly at its target and another is 30% over, **When** the widget is shown in a single tint, **Then** both rings are full and only the second carries a second-lap marker showing the excess.
2. **Given** a macro has no target or a target of zero, **When** the widget is shown, **Then** that ring shows only its empty track and the other rings work as usual.
3. **Given** there is no profile or today's data cannot be read, **When** the widget is shown, **Then** it shows a recognisable Svotao placeholder: four empty tracks with a fork-and-knife symbol in the centre, and no progress.
4. **Given** the device is set to hide widget content while locked, **When** the device is locked, **Then** no real progress is visible.
5. **Given** a screen reader is on, **When** the user focuses the widget, **Then** it is announced as one element giving the four values and their targets in the device language.

### Edge Cases

- Nothing logged yet today, with targets set: four empty tracks. This is a true zero, not the placeholder.
- A value above twice its target: the second lap is shown as complete and does not grow further.
- A very small intake above zero: the ring shows a visible start, so it differs from nothing eaten.
- No calorie target but some macro targets (or the reverse): each ring is decided on its own.
- The user taps the widget while the app still has a sheet open: the sheet and what was typed stay as they were.
- The device has restarted and has not been unlocked yet: the placeholder or the system's hidden state appears, never zeros.
- The user travels across time zones: "today" is the same day the diary calls today.
- Active energy changes while the app has not been opened: the rings catch up once the new budget is known to Svotao.
- The system postpones an update (for example to save battery): the rings keep the last shown state and catch up at the next update.
- Several widgets from Svotao are on the same lock screen: they agree with each other once updated.

## Requirements *(mandatory)*

### Functional Requirements

**The widget**

- **FR-001**: The app MUST offer a new lock screen widget that takes one slot, as a choice separate from the existing widgets.
- **FR-002**: The widget MUST show four concentric rings, drawn as 270° arcs open at the bottom with rounded ends, in this fixed order from outside in: calories, protein, carbohydrates, fat. The calorie ring MUST be thicker than the others.
- **FR-003**: Each ring MUST show today's eaten amount as a share of its target, filling clockwise from the bottom left end of the arc to the bottom right end.
- **FR-004**: The calorie ring MUST use the same budget as the diary, including active energy when the user has enabled it. Macro rings MUST use the same totals and targets as the diary.
- **FR-005**: The widget MUST show one number, in the opening below the rings: the calories left, or the calories over target preceded by "+", or the calories eaten when there is no calorie target. It MUST NOT show any other number or letter, and the number MUST be hidden with the rings when widget content is hidden.
- **FR-006**: The rings MUST be identifiable without colour. The rings use a single tint in every mode, so each ring is told apart by its position and thickness.
- **FR-007**: Tapping the widget MUST open the app on today's diary. If the app was left with a sheet open (for example a food being added), the app MUST return to that sheet unchanged, so no unsaved input is lost.

**Staying current**

- **FR-008**: Every change to today's diary made in the app (add, edit, delete) MUST trigger an update of all Svotao widgets without waiting for the periodic update.
- **FR-009**: Changes made through Siri, shortcuts and widget buttons MUST keep triggering an immediate update, including of the new widget.
- **FR-010**: A change to targets, profile or the active energy setting MUST trigger an update of all Svotao widgets.
- **FR-011**: The widget MUST move to the new day after midnight without the app being opened.

**States, privacy, accessibility**

- **FR-012**: A value above its target MUST show a full ring with a second-lap marker for the excess, distinguishable from exactly 100% without colour. The marker MUST stop growing at 200%.
- **FR-013**: A ring with no target or a zero target MUST show only its empty track, with no error.
- **FR-014**: With no profile, or when data cannot be read, the widget MUST show a recognisable placeholder and MUST NOT show zero progress.
- **FR-015**: The widget MUST respect the device setting that hides widget content while locked, showing no real progress in that state.
- **FR-016**: The widget MUST NOT send any data off the device.
- **FR-017**: A screen reader MUST announce the widget as a single element stating calories and the three macros, each with eaten amount and target. A missing target MUST be stated as such.
- **FR-018**: The rings MUST remain legible on a dimmed always-on display.
- **FR-019**: The widget's gallery name, description and spoken text MUST be available in Italian and English.

**Existing widgets**

- **FR-020**: The look and layout of existing widgets MUST NOT change. Their numbers MUST follow the same update rules (FR-008 to FR-011) and the same calorie budget (FR-004), so they can differ from what they showed before this feature.

**In the app**

- **FR-021**: The app MUST explain the order and meaning of the rings in Settings, in Italian and English.

### Key Entities

- **Day progress**: today's eaten calories, protein, carbohydrates and fat, each with its target (the calorie target being the diary's budget for the day). It is derived from the diary and the profile; nothing new is recorded.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can add the widget to the lock screen in under 30 seconds, without opening the app.
- **SC-002**: For any day, each ring matches the diary's share of target, and the calorie ring uses exactly the diary's budget.
- **SC-003**: In at least 95% of attempts, a food added, edited or deleted in the app is reflected within 5 seconds of the user returning to the lock screen.
- **SC-004**: In at least 95% of attempts, logging through Siri or a shortcut is reflected within 5 seconds of viewing the lock screen after the confirmation.
- **SC-005**: In at least 95% of days, the rings show the new day within 15 minutes after midnight.
- **SC-006**: Shown in a single tint, a user who knows the order can say which of the four values are under, at and over target in at least 9 of 10 trials.
- **SC-007**: On a locked device set to hide widget content, no check reveals real progress.
- **SC-008**: On a real device installed through SideStore, the widget appears in the gallery and shows the same day as the app.

## Assumptions

- The rings widget is an additional gallery choice; the existing calorie gauge stays unchanged, so nobody's lock screen changes on its own.
- The order is fixed and not configurable: lock screens normally use one tint, so position identifies a ring.
- The opening has room for one number only. The exact macro values come from the screen reader description and from opening the app.
- The second-lap marker replaces the over-target symbol of 003, which does not fit at this size.
- Nutrition proportions are acceptable on the lock screen; users who disagree use the device setting that hides widget content.
- The system decides when widgets are redrawn, so timing targets apply under normal conditions, not when the system postpones updates.
- Active energy that Svotao has not yet received cannot be counted; "the same budget as the diary" means the budget last known to Svotao.
- Installation: widgets need a system-installed app. They may not work when Svotao runs inside LiveContainer, which is therefore not supported for this feature. SideStore is the supported route. Because the published build is signed by the installer, the sharing of data between app and widget must be confirmed on a real device (SC-008).
- Out of scope: choosing or reordering rings, water, Home Screen sizes, a watch version, and any visual change to existing widgets.
