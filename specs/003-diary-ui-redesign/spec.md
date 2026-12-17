# Feature Specification: Diary UI Redesign

**Feature Branch**: `003-diary-ui-redesign`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "[reference image] questa ui per il diario" (the user wants the Diary day screen redesigned after the attached mockup: a greeting-style header, a week strip of days, a goal card with per-macro tiles, and meal cards with quick add. The mockup also shows a "Daily Breakdown" detail screen and a camera screen, used here only as visual references.) The user also requires that the redesign be built and reviewed with the project's Apple design guidance (the `apple-design` skill).

> **Relation to 001 and 002**: This feature changes only how the Diary day screen looks and is organised, and adds the Daily Breakdown screen. It builds on `specs/001-svotao-ios-tracker/spec.md`. It is independent of `specs/002-ui-simplify-food-search/spec.md`: it does not amend, override or replace any 002 requirement, does not change any screen or flow 002 owns, and works both before and after 002's open stories are delivered. 002's skipped diary story (its Story 3, including the header rings of FR-030d) is not a prerequisite; the layout of the Diary day screen is owned by this spec alone (see Assumptions, "Boundary with 002").

## Clarifications

### Session 2026-12-16

- Q: Should the "Daily Breakdown" screen be part of this redesign, or left for later? → A: In scope at the lowest priority (P3), opened by tapping the goal card.
- Q: Which accent colour should the Diary use? → A: Keep the system blue everywhere; no new app accent. The mockup's lavender is only a layout reference.
- Q: How should a meal card with entries look when the Diary opens? → A: Every card opens collapsed (name, kcal, thumbnails, "+"); tapping a card expands it in place, and each card keeps its expanded or collapsed state while the user stays on the Diary.
- Q: With the system blue as the accent, what should the Diary header look like? → A: A very light blue tint at the top of the screen that fades into the background, behind the title and the week strip.
- Q: How should this spec relate to spec 002? → A: It must not interfere with 002: no amendments to 002 requirements, no changes to 002-owned screens or flows; 003 owns only the Diary day screen and the Daily Breakdown.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See how my day is going at a glance (Priority: P1)

The user opens the Diary and, without scrolling, sees a short header for the selected day, a "goal" card and three macro tiles. The goal card shows calories eaten against the day's budget, with a small ring. Each tile (protein, carbohydrates, fat) shows how many grams are left, or how many are over, with its own small ring in the nutrient's colour. The header sits on a very light tint of the system blue at the top of the screen, fading into the background behind the title and the week strip, and it stays subtle in both light and dark appearance.

**Why this priority**: This is what the user sees most often, and the main reason for the redesign. Showing "left" and "over" instead of only "eaten / target" answers the real question: what can I still eat today?

**Independent Test**: With a profile and targets set, log foods so that protein is below target, carbohydrates are below target and fat is above target. Open the Diary for that day and check the goal card and the three tiles without opening anything else.

**Acceptance Scenarios**:

1. **Given** a day with 460 kcal eaten and a budget of 1,600 kcal, **When** the Diary is shown, **Then** the goal card shows both numbers ("460 / 1600") and a ring about 29% full.
2. **Given** protein eaten is 34 g below its target, **When** the Diary is shown, **Then** the protein tile shows "34 g" with the label "left" (or its Italian equivalent) and its ring shows the matching progress.
3. **Given** fat eaten is 14 g above its target, **When** the Diary is shown, **Then** the fat tile shows "14 g" with the label "over", an over-target symbol, and a ring that continues past full; the state is not conveyed by colour alone.
4. **Given** calories eaten exceed the budget, **When** the Diary is shown, **Then** the goal card shows how many kcal over, with a symbol, and the ring continues past full.
5. **Given** the user changes or deletes an entry, **When** the change is saved, **Then** the goal card and the tiles update immediately.
6. **Given** a profile whose active energy counts toward the budget (001 FR-033), **When** the Diary is shown, **Then** the goal card uses that adjusted budget, as the day header does today.

---

### User Story 2 - Move between days with a week strip (Priority: P1)

Under the header, a horizontal strip shows seven days, each as a small chip with the weekday and the date number. The selected day is filled with the system accent colour (blue). Today is outlined when it is not selected. Days that already have logged food carry a small marker. Tapping a chip shows that day. The strip can be paged to the previous or next week by dragging the strip itself. A control returns to today in one tap when another day is shown, and the user can still open a full calendar to reach any date.

**Why this priority**: It makes past days one tap away and shows at a glance which days have data. Navigation by previous-day and next-day arrows needs many taps for anything beyond yesterday.

**Independent Test**: Log food on 3 of the last 7 days. Open the Diary and check which chips carry markers, tap each day, page back one week and forward again, return to today and open the calendar to pick a date two months ago.

**Acceptance Scenarios**:

1. **Given** the Diary opens, **When** it is shown, **Then** the strip shows the 7 days of the week that contains today, today is selected, and the day names follow the device language and calendar's first weekday.
2. **Given** food was logged on Wednesday and Thursday only, **When** the strip is shown, **Then** only those two chips carry a marker, and a screen reader announces it ("has entries").
3. **Given** the user taps another day's chip, **When** the tap ends, **Then** the header, goal card, tiles, water and meal cards all show that day's data.
4. **Given** the strip shows the current week, **When** the user drags it sideways, **Then** the previous week appears, and the selected day stays the selected day until the user taps another one.
5. **Given** a day other than today is selected, **When** the user taps the "today" control, **Then** today is selected and the strip shows the current week.
6. **Given** any day is selected, **When** the user opens the calendar and picks a date outside the visible week, **Then** that day is selected and the strip moves to its week.
7. **Given** the user swipes sideways on the entries list, **When** the swipe ends on an entry, **Then** only the entry's swipe action appears and the day does not change, as today.
8. **Given** a day in the future, **When** the user taps its chip, **Then** the day is shown and the user can plan meals on it, with no marker until something is logged.

---

### User Story 3 - Log into a meal from its card (Priority: P1)

The Diary lists today's meals (breakfast, lunch, dinner, snack) as cards. Each card shows the meal name, its calories, a small stack of overlapping thumbnails for the foods in it, and a "+" button. Tapping "+" opens Add for that meal, whatever form Add has at the time. A meal with no entries shows its name, "0 kcal" and the "+" button, with no empty thumbnail placeholder. A food that has no picture shows a neutral symbol or its initial letter on a coloured disc, so the stack always looks complete.

**Why this priority**: Per-meal quick add is the most frequent action in the app, and the cards replace today's plain section headers.

**Independent Test**: On an empty day, add a food to lunch using only the lunch card's "+". Check that the lunch card then shows the calories and a thumbnail, and that the other cards are unchanged.

**Acceptance Scenarios**:

1. **Given** an empty day, **When** the Diary is shown, **Then** it shows four meal cards, each with name, "0 kcal" and "+", and no other action rows.
2. **Given** lunch holds two foods totalling 640 kcal, **When** the Diary is shown, **Then** the lunch card shows "640 kcal" and two overlapping thumbnails.
3. **Given** a meal holds more foods than fit in the thumbnail stack (more than 3), **When** the card is shown, **Then** the stack shows 3 thumbnails and a "+N" count for the rest.
4. **Given** a food has no picture, **When** its thumbnail is shown, **Then** it shows a neutral food symbol or the initial letter of its name on a disc, in a colour consistent for that food.
5. **Given** the user taps "+" on the dinner card, **When** Add opens, **Then** dinner is the preselected meal and, after logging, the user returns to the Diary with the dinner card updated.
6. **Given** a meal card, **When** the user opens its menu or long-presses its header, **Then** "Copia da un altro giorno" is offered, working as it does today.

---

### User Story 4 - Keep the entry controls the Diary has today (Priority: P2)

Tapping a meal card that has entries shows its entries in place (name, quantity, calories) under the card header. Every entry control the Diary has today keeps working: tap an entry to open the entry editor (quantity, unit, meal, day, copy to a chosen day and meal, delete); swipe an entry to delete it, with no alert; the estimate marker on AI-estimated entries. The "copy a meal from another day" action, the suggestions block and the due recurring meals keep working as they do today. The redesign must not remove any existing diary feature, and does not add entry features the Diary does not have today (no undo control, no duplicate or move actions on swipe or long-press).

**Why this priority**: The redesign is only acceptable if it loses nothing. It is P2 because it protects existing behaviour rather than adding new value.

**Independent Test**: On a day with entries in two meals, run: expand lunch, edit a quantity, change an entry's meal, copy an entry to another day, swipe-delete an entry, copy a meal from another day, confirm a due recurring meal and log a suggestion. Compare each result with the behaviour before the redesign.

**Acceptance Scenarios**:

1. **Given** a meal card with entries, **When** the user taps the card, **Then** its entries appear in place, and tapping again hides them.
2. **Given** an expanded meal, **When** the user taps an entry, **Then** the entry editor opens and works as it does today.
3. **Given** an expanded meal, **When** the user swipes an entry, **Then** the delete action is offered, delete happens without an alert, and the meal card and totals update.
4. **Given** an AI-estimated entry, **When** it is shown, **Then** its estimate marker is visible as today.
5. **Given** a suggestion or a due recurring meal exists, **When** the Diary is shown, **Then** it is available on the Diary and logs, confirms or skips exactly as it does today.
6. **Given** the Diary is first shown, **When** it appears, **Then** every meal card is collapsed, whether or not it has entries, showing only name, kcal, thumbnails and "+"; **And** tapping a card with entries expands it in place and tapping again collapses it; **And** each card keeps its expanded or collapsed state while the user stays on the Diary; **And** selecting another day resets all cards to collapsed.

---

### User Story 5 - Water and a calm, readable look (Priority: P2)

Water stays on the Diary as a compact card between the goal card and the meals, showing the amount drunk against the target with a small fill indicator, and keeps the quick add and custom amount it has today. The whole screen follows the app's design system and Apple's Human Interface Guidelines: soft cards, rounded rings, the system accent colour (blue) and no other accent, one colour per nutrient, light and dark appearance, system-native materials (including Liquid Glass where the system provides it), and the system's tab bar.

**Why this priority**: Water is already tracked (001 FR-005) and must not disappear. The visual quality and accessibility of the new look are required for the redesign to be accepted.

**Independent Test**: Walk through the Diary in light and dark appearance, at the default and the largest text sizes, with a screen reader and with reduced motion, on a small and a large iPhone.

**Acceptance Scenarios**:

1. **Given** water logged for the day, **When** the Diary is shown, **Then** the water card shows the amount and the target (for example "500 / 2000 ml") and a fill indicator with the same proportion.
2. **Given** the water card, **When** the user taps its add control or the custom amount control, **Then** water is logged as it is today and the card updates.
3. **Given** the device is in dark appearance, **When** the Diary is shown, **Then** all text meets the contrast of the accessibility guidelines and the header's blue tint stays subtle, with no light-only colours.
4. **Given** the largest accessibility text size, **When** the Diary is shown, **Then** numbers are not clipped, the macro tiles stack vertically instead of shrinking, and every control stays at least 44 × 44 points.
5. **Given** a screen reader is on, **When** the user moves through the Diary, **Then** each of the header, week strip chips, goal card, tiles, water card and meal cards is read as one meaningful element ("Protein, 34 grams left"), and every symbol-only control has a label.
6. **Given** "Reduce Motion" is on, **When** a ring or fill changes, **Then** it changes without animation.

---

### User Story 6 - See the day in more detail (Priority: P3)

Tapping the goal card opens a "Daily Breakdown" screen with a large calorie gauge (eaten / budget), the three macros in grams with their colours, the water amount, and the other nutrients the app already records for the day: saturated fat, sugars, fibre and salt, as plain values. A pencil control opens the existing screen where the calorie and macro targets are edited. The screen does not rate the day: it shows no score and no good/bad marker.

**Why this priority**: It adds depth, but the Diary is fully usable without it, and it only reuses data the app already has.

**Independent Test**: Log foods that include fibre, sugars and salt. Tap the goal card and check that every value equals the sum of the day's entries, then use the pencil to open target editing and return.

**Acceptance Scenarios**:

1. **Given** the Diary is shown, **When** the user taps the goal card, **Then** the Daily Breakdown opens, and a back control returns to the Diary at the same day.
2. **Given** a day with logged entries, **When** the breakdown is shown, **Then** calories, protein, carbohydrates, fat, saturated fat, sugars, fibre, salt and water equal the day's totals.
3. **Given** an entry does not state a nutrient (for example fibre), **When** the breakdown is shown, **Then** that value counts as zero in the total, and if no entry on the day states it, the row shows "—" instead of "0".
4. **Given** the pencil control, **When** the user taps it, **Then** the existing target editing screen opens, and on return the breakdown and the Diary show the new targets.
5. **Given** the breakdown is shown, **When** it is reviewed, **Then** it contains no score, grade or red/green judgement of any nutrient.

---

### Edge Cases

- **No target set** (profile not completed): the goal card shows calories eaten without a budget and one line pointing to the profile; tiles show grams eaten without "left/over"; rings stay empty rather than full or broken (001 behaviour: "Completa il profilo...").
- **Over target**: calories and each macro show "over" with a symbol and a second ring lap; the colour is never the only signal.
- **Empty day**: all numbers read zero, rings are empty, four meal cards with "+", and no markers on the strip.
- **Many meals or many foods**: a meal with 30 entries stays usable; the thumbnail stack is capped at 3 plus a "+N" count; the list scrolls and the header does not take more than about a third of the screen at the default text size.
- **Future and past days**: any day, past or future, can be shown and edited; the strip does not limit the range. A far-away day is reached through the calendar.
- **Very large numbers** (for example 12,500 kcal or 9,999 g): numbers are shown in full without clipping or overlapping, using the device's number format, and rings cap at full plus one extra lap.
- **A zero or missing macro target**: its tile shows grams eaten with no "left/over" and an empty ring, with no division by zero.
- **Largest Dynamic Type**: the week strip chips grow or the strip becomes scrollable; tiles stack; nothing is cut off; no horizontal scrolling is needed outside the strip.
- **Dark Mode and high contrast**: all text, rings and markers stay legible; the strip's selected, today and marker states stay distinguishable without colour.
- **Foods without images**: always the fallback thumbnail (symbol or initial); no empty or broken picture ever appears.
- **Midnight rollover** while the Diary is open: the strip and "today" update to the new day the next time the Diary appears, without losing the user's selected day.
- **Time zone or first-weekday change**: the strip follows the device calendar's first weekday and the day names stay in the device language.
- **Right-to-left languages**: the strip, tiles and stack mirror correctly if the device language is right-to-left.
- **Deleting the last entry of a day**: the day's strip marker disappears and the goal card returns to zero.
- **Reduce Transparency or Increase Contrast turned on**: glass and translucent surfaces fall back to solid, legible ones, and no information is lost.

## Requirements *(mandatory)*

### Functional Requirements

**Header and goal card**

- **FR-001**: The Diary MUST show, at the top, a header for the selected day with a short title ("Oggi", "Ieri" or a short date), a one-line status of the day, and, behind the title and the week strip, a very light tint of the system blue at the top of the screen that fades into the background. The tint MUST stay subtle in dark appearance, all text over it MUST meet the contrast guidelines, and with Reduce Transparency or Increase Contrast on it MUST fall back to a plain background. The header MUST NOT show personal names, avatars, profile pictures or a notifications control.
- **FR-002**: The Diary MUST show a goal card with calories eaten against the day's budget as numbers and a ring, using the same budget the app uses elsewhere (including active energy when the user turned it on, 001 FR-033).
- **FR-003**: When calories eaten exceed the budget, the goal card MUST show the excess as a number with an over-target symbol, and the ring MUST continue past full.
- **FR-004**: The Diary MUST show a tile for each of protein, carbohydrates and fat, each with the amount left (or over) in grams, a word saying "left" or "over", and a small ring in that nutrient's own colour. The nutrient colours MUST be the same everywhere in the app.
- **FR-005**: Over-target states MUST be shown with a symbol and text, not by colour alone.
- **FR-006**: When no target is set, or a macro target is zero or missing, the goal card and tiles MUST show amounts eaten without "left/over" and MUST NOT show errors, infinite or full rings.

**Week strip and day selection**

- **FR-007**: The Diary MUST show a horizontal strip of 7 day chips, each with the short weekday name and the date number, starting on the device calendar's first weekday.
- **FR-008**: The selected day's chip MUST be visibly filled. When today is not selected, today's chip MUST be visibly outlined. The two states MUST differ by more than colour.
- **FR-009**: A chip MUST carry a marker if and only if the day has at least one diary entry. The marker MUST be available to screen readers.
- **FR-010**: Tapping a chip MUST select that day and update the whole Diary (header, goal card, tiles, water, meal cards, suggestions) in one step.
- **FR-011**: Dragging the strip sideways MUST show the previous or next week without changing the selected day. Horizontal swipes anywhere else on the Diary MUST NOT change the day (as today).
- **FR-012**: When a day other than today is selected, a "today" control MUST return to today in one tap. The Diary MUST keep a way to open a full calendar to reach any date, as it has today. The strip MUST move to the week of any day chosen through the calendar.
- **FR-013**: Any past or future day MUST be selectable, viewable and editable, with no limit on range.

**Meal cards**

- **FR-014**: The Diary MUST show one card per meal (breakfast, lunch, dinner, snack) in the existing order, each with the meal name, the meal's total kcal, a stack of overlapping thumbnails of its foods (at most 3, plus a "+N" count when there are more), and a "+" button.
- **FR-015**: The "+" button MUST open Add with that meal preselected, whatever form Add has at the time, and after logging the user MUST return to the Diary with the card updated. This is the only way the Diary calls into Add for a meal; it MUST NOT depend on how Add, search or the logging screen look or behave.
- **FR-016**: A meal with no entries MUST show no thumbnail placeholders and no helper text beyond its name, "0 kcal" and the "+" button.
- **FR-017**: Every food thumbnail MUST show a fallback when no picture is available: a neutral food symbol or the food's initial letter on a disc whose colour is stable for that food. The Diary MUST NOT fetch pictures from any online source (001 FR-027).
- **FR-018**: A meal card with entries MUST expand and collapse in place on tap to list its entries. On first display, every meal card MUST be collapsed, whether or not it has entries. Each card MUST keep its expanded or collapsed state while the user stays on the Diary, and selecting another day MUST reset all cards to collapsed.
- **FR-019**: The meal card MUST offer a menu (and long-press on its header) with "Copia da un altro giorno", opening the existing copy-meal flow unchanged.

**Existing behaviour that MUST be kept**

- **FR-020**: Entries MUST keep what the Diary has today: tap to open the entry editor (quantity, unit, meal, day, copy to a chosen day and meal, delete); swipe to delete, with no alert; the estimate marker on AI-estimated entries. This spec adds no undo control, no duplicate or move action on swipe or long-press, and no other new entry action.
- **FR-021**: Suggestions and due recurring meals MUST remain available on the Diary and MUST keep logging, confirming and skipping exactly as they do today. This spec does not merge or restyle them into a new block beyond fitting the new layout.
- **FR-022**: The water card MUST stay on the Diary, showing amount against target with a fill indicator, and MUST keep its quick add and custom amount actions (001 FR-004, FR-005).
- **FR-023**: The tab structure and the "+" entry point in the Diary's top bar belong to 002. The redesign MUST NOT change them: whatever tabs and top-bar "+" the app has when this spec is delivered MUST stay as they are, and scanning from the Add flow, from shortcuts and from intents MUST work as before.
- **FR-024**: The redesign MUST NOT change what is stored, exported or imported, nor add any network request.
- **FR-036**: The redesign MUST NOT amend, override or replace any requirement of spec 002, and MUST NOT change any screen or flow 002 owns (Add and search, the logging screen, the scanner, the tab structure, the Diary top-bar "+" entry point, and the Progress, Onboarding and Settings screens). It MUST work the same whether 002's open stories have been delivered or not, and MUST NOT rely on any 002 behaviour that does not exist yet.

**Daily Breakdown**

- **FR-025**: Tapping the goal card MUST open a Daily Breakdown screen with: a large calorie gauge (eaten and budget), protein, carbohydrates and fat in grams with their nutrient colours, the water amount against its target, and saturated fat, sugars, fibre and salt as plain values for the day, each equal to the sum of the day's entries.
- **FR-026**: A nutrient that no entry of the day states MUST be shown as "—", not "0".
- **FR-027**: The Daily Breakdown MUST offer a pencil control that opens the existing target editing screen, and MUST return to the Diary on the same day.
- **FR-028**: The Daily Breakdown MUST NOT show a score, grade, rating or good/bad marker for any nutrient, and MUST NOT show nutrients the app does not record.

**Look, accessibility and localisation**

- **FR-029**: The screen MUST work in light and dark appearance and meet the contrast guidelines for text, rings, markers and selected states in both.
- **FR-030**: The screen MUST support all text sizes up to the largest accessibility size without clipped numbers; at accessibility sizes the tiles MUST stack vertically, and all controls MUST be at least 44 × 44 points.
- **FR-031**: Every element MUST have a meaningful screen-reader description: rings read as sentences ("Protein, 34 grams left"), chips as day plus state ("Thursday 12, has entries, selected"), meal cards as name, kcal and number of foods. Every symbol-only control MUST have a label.
- **FR-032**: Rings, fills and the strip MUST respect "Reduce Motion" by changing without animation.
- **FR-033**: Every new string MUST be available in Italian and English and follow the device language; dates, weekday names, numbers and units MUST follow the device locale (001 FR-030). This applies to the strings this spec introduces; it does not change the localisation of any other screen. The layout MUST mirror in right-to-left languages.
- **FR-034**: The interface MUST use the system's native materials and controls where they exist (including the system tab bar), and MUST NOT copy the reference mockup's branding, imagery, wording or the elements excluded in the Assumptions.
- **FR-035**: Before release, every redesigned screen (the Diary day screen and the Daily Breakdown) MUST pass a review against Apple's Human Interface Guidelines made with the project's `apple-design` skill, covering at least accessibility, typography, colour, layout, navigation, dark appearance and Liquid Glass. The review MUST be recorded, every finding MUST end as fixed or (Medium and Low only) deferred with a written reason, and there MUST be no open High or Critical finding.

### Key Entities *(include if feature involves data)*

- **Day summary**: for one calendar day, the calories and nutrients eaten, the budget and the macro targets in force, the water drunk against its target, and whether the day has any entry. All of it is derived from data the app already stores.
- **Meal card**: one meal on one day, with its name, total kcal, the ordered foods it holds and each food's thumbnail (picture, symbol or initial).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On a standard iPhone at the default text size, a user can state how many kcal and how many grams of each macro are left or over for today within 3 seconds of opening the Diary, with no scrolling and no tap (checked with 5 test users, at least 4 of 5 correct).
- **SC-002**: Reaching any of the last 7 days takes 1 tap, and returning to today from any day takes 1 tap; reaching a date two months back takes at most 3 taps.
- **SC-003**: Logging a food into a chosen meal takes no more taps than from the Diary today (the meal's add action, then Add), and an empty day shows 0 action rows besides the four "+" buttons.
- **SC-004**: 100% of the diary features listed in FR-020 to FR-022 behave as before, checked by running the existing diary test scenarios and a manual checklist of those features with no regressions.
- **SC-005**: With the largest accessibility text size, light and dark appearance, and a screen reader, a review of the Diary and the Daily Breakdown finds 0 clipped numbers, 0 controls smaller than 44 × 44 points, 0 unlabeled symbol-only controls and 0 text or state below the contrast guidelines.
- **SC-006**: The Diary opens on a day with 30 entries and shows its header and first cards in under 1 second on the target device (90th percentile of 20 opens), and the day switches in under 0.3 seconds after a chip tap.
- **SC-007**: In a 5-task test (find what is left today, check what was eaten last Tuesday, add food to dinner, delete and undo an entry, open the breakdown and find fibre), every task is completed first try by at least 4 of 5 test users, with no wrong taps on a control they did not recognise.
- **SC-008**: A full network inspection of a day of use shows no new request caused by the Diary redesign (FR-024).
- **SC-009**: With the device in English, then in Italian, every string introduced by this spec appears in the device language, with no text of this spec in the other language.
- **SC-010**: The `apple-design` review of FR-035, done in light and dark appearance and at the default and the largest accessibility text size, ends with 0 open High or Critical findings and a written reason for every deferred Medium or Low finding, and a second review after the fixes confirms the result.
- **SC-011**: After delivery, every acceptance scenario of spec 002's non-skipped stories that passed before still passes unchanged, and no 002 requirement, screen or flow differs from before (checked by running 002's existing scenarios and tests and comparing 002-owned screens before and after).

## Assumptions

- **Scope**: The primary scope is the Diary day screen after the mockup's main screen. The Daily Breakdown (mockup's first screen) is a secondary, lower-priority story (Story 6), reachable by tapping the goal card; it was judged in scope because it only reuses data the app already has. It can be dropped without affecting Stories 1 to 5.
- **Design authority**: The HIG guidance of the project's `apple-design` skill is the design authority for this feature. The mockup is only a visual reference. Where the mockup conflicts with the Human Interface Guidelines, the guidelines win. Examples: a custom floating tab bar instead of the system tab bar, a saturated decorative gradient header, and low-contrast pastel text or thin light-grey labels must be adapted (system tab bar, text that meets the contrast guidelines). A decorative header is allowed only as the subtle light-blue tint described in FR-001, which keeps text contrast.
- **Out of scope**: photo-based food recognition (the mockup's camera screen is a visual reference only; scanning keeps using the existing barcode and label flows); a "Health Score" or any rating of the day (the score is an invented metric); avatars and profile pictures; a notifications bell; a personalised greeting by name; changes to the tab structure; any new tracking; undo of deleted entries, duplicate or move actions on swipe, or a merged suggestions block (the Diary does not have them today, and this spec does not add them).
- **What the app already tracks**: calories, protein, carbohydrates, fat, saturated fat, sugars, fibre and salt per entry, and water per day with a daily water target. Sodium is not tracked separately; salt is shown instead, and the breakdown shows only those nutrients.
- **Boundary with 002**: 002 owns the Add and search flow, the logging screen, the scanner, the tab structure, the "+" entry point in the Diary's top bar, and the Progress, Onboarding and Settings screens. This spec owns only the content of the Diary day screen (header, week strip, goal card, macro tiles, water card, meal cards, entry list) and the new Daily Breakdown screen. It does not change any 002-owned screen or flow. Its only call into Add is "open Add with a given meal preselected", whatever Add looks like at the time, so it works before and after 002's open stories land.
- **Independence from 002's skipped diary story**: 002's Story 3 (the diary rework: header rings of FR-030d, undo control, merged suggestions block, new toolbar, previous/next arrows) was skipped and is not a prerequisite. This spec does not amend, replace or complete it. Wherever this spec mentions diary behaviour, it means what the Diary does today: the day header with remaining kcal and macro bars, previous-day and next-day buttons with a date picker in the top bar, tap-to-edit entries, swipe-to-delete without alert or undo, a copy-meal action per meal, separate suggestions and recurring-meal blocks, and the water card with quick add and custom amount. The redesign replaces the layout of those elements, not their behaviour.
- **Food pictures**: the app is local-first and holds no food pictures, and loading pictures from online sources would send extra requests (001 FR-027). Thumbnails therefore always use the fallback (symbol or initial). Showing real pictures is a possible later change that needs its own privacy decision.
- **Look**: the app keeps the system blue accent everywhere; the mockup's lavender is not used and is only a layout reference. Soft cards and rings are adapted to the system accent, the nutrient colours, materials and Liquid Glass, not copied literally. Dark Mode, Dynamic Type and VoiceOver are required, not optional.
- **Meal calories**: a meal card shows one kcal total, not the range shown in the mockup.
- **Week start**: the week begins on the device calendar's first weekday, not always Monday.
- **Dependencies**: the entry editor, copy meal, suggestions, recurring meals, water logging, target editing and the Add sheet for a given meal already exist today and are reused unchanged. Add, the tab bar and the top-bar "+" are 002-owned and used as they are when this spec is delivered. The `apple-design` skill (in the project's skills folder) is available for the review in FR-035.