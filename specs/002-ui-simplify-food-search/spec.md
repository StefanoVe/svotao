# Feature Specification: A simpler, search-first Svotao — whole-app UI overhaul and seamless food search

**Feature Branch**: `001-svotao-ios-tracker` (no branch hook ran, so no branch was created; the spec directory is `specs/002-ui-simplify-food-search`)

**Created**: 2026-12-16 · **Revised**: 2026-12-16 (rewritten after the whole-app design audit)

**Status**: Draft

**Input**: User description: "semplificazione ui, uso di icone invece che testo per lungo, audit con apple-design, integrazione swagger/yazio-openapi.yml come query seamless quando si cerca un alimento esistente" — revised with: "questa spec mi sembra underbaked sinceramente. la ui ora come ora è clunky in tutta l'applicazione. oltre ad altre cose, il fatto che cercare un alimento non lo cerca automaticamente tra quelli salvati e online da se per esempio è una delle cose da semplificare. inoltre va applicata la skill apple-design e fare un audit+correzione"

> **Relation to 001**: This feature changes the Svotao app specified in `specs/001-svotao-ios-tracker/spec.md`. Every 001 requirement stays in force unless this spec says otherwise. Adding the YAZIO food catalogue as a search source (FR-012) amends 001's scope note, its clarification on the food database, FR-010, FR-011, FR-027, SC-005 and the "Inspiration" and "YAZIO data" assumptions; those lines in 001 point here.
>
> **Audit**: `audit.md` in this folder is the whole-app design review against Apple's Human Interface Guidelines, made with the `apple-design` skill on 2026-12-16. Its findings (A-01 … A-24, each with file, line and guideline; 9 High, no Critical) are the baseline this spec fixes. Requirements below cite them.

## Clarifications

### Session 2026-12-16

- Q: Should search also query the YAZIO catalogue described in `swagger/yazio-openapi.yaml`? → A: Yes. Open Food Facts and YAZIO are queried together, seamlessly, and the YAZIO source is on by default. The user accepted the risks: the API is private and unlicensed, may break YAZIO's terms or EU database rights, can stop working without notice, and receives the search text.
- Q: When a barcode isn't in the personal library, should the scan also look it up in YAZIO, not just Open Food Facts? → A: Yes. Ask Open Food Facts and YAZIO at the same time and merge the answers, as text search does.
- Q: Should the bottom tab bar keep short text labels under its icons, or show icons only? → A: Keep an icon plus a one-word label on every tab.
- Q: When a food saved earlier from Open Food Facts or YAZIO comes up again with different values at the source, should Svotao update the saved copy? → A: No automatic update. The detail screen shows the newer source values, with a one-tap update that affects only future entries.
- Q: What replaces the "Aggiungi" action tab? → A: No fourth tab. Adding starts only from the "+" in each meal header and a "+" in the diary's top bar.
- Q: How should the user move between days, given that a sideways swipe on a food row already deletes or duplicates it? → A: No swiping between days. Tap the title for a calendar, plus small previous and next arrows next to the title.
- Q: Open Food Facts asks clients not to search as you type (10 searches/min). How should it be queried? → A: Pause-triggered: saved foods follow every keystroke and YAZIO a short pause; Open Food Facts is queried once, automatically, after about 1 s without typing, never per keystroke, with no button.
- Q: YAZIO has no barcode endpoint. How should FR-012d work? → A: Verified live on 2026-12-16: YAZIO search accepts a barcode as the query, and the top hits' details list their barcodes (`eans`). The barcode lookup searches by barcode and accepts only a hit whose details contain the scanned code.
- Q: How should the day header at the top of the diary show calories remaining? → A: As rings, inspired by the Apple Watch activity rings: a calorie ring with the remaining kcal in its centre and three smaller macro rings.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Find any food by just typing (Priority: P1)

The user opens Add and the search field is already active with the keyboard up. Before typing, favourites and recent foods are listed. As soon as the user types, matching saved foods appear immediately; after a short pause, Open Food Facts and YAZIO results join the same list by themselves. There is no "search online" button, no Return to press, no section per source and no "load more" button: scrolling to the end loads more. Next to the field, icon buttons start a barcode scan, a label scan or a meal description. When nothing matches, the empty state offers manual entry and recipes.

**Why this priority**: Logging food is the core task, and the user named this exact friction. Today it takes 2 menu levels to reach search, and online results need an explicit request (audit A-02 … A-05).

**Independent Test**: With the library seeded with 30 foods, search 20 common foods (e.g. "pasta", "mela", "yogurt greco") online and 10 offline. Count taps from the diary to a visible result, time the first and the online results, and check order, duplicates and source markers. Repeat with one online source unreachable.

**Acceptance Scenarios**:

1. **Given** the diary is shown, **When** the user taps the "+" in the top bar or in a meal header, **Then** the search field is focused with the keyboard visible in 1 tap, and favourites and recents are listed below.
2. **Given** the library holds "Yogurt greco 0%", **When** the user types "yog", **Then** that food appears within 0.5 seconds, without pressing Return.
3. **Given** a network connection, **When** the user stops typing for a moment on a query of at least 2 characters, **Then** Open Food Facts and YAZIO are queried automatically and their results are added below the saved foods in the same list.
4. **Given** online results are shown, **When** the user scrolls to the end of the list, **Then** more results load automatically, with a small progress indicator and no button.
5. **Given** the same product comes from the library and from an online source (same barcode, or same name and brand), **When** results are shown, **Then** it appears once, as the saved version.
6. **Given** an online source is slow (no answer in 5 seconds) or failing, **When** the user searches, **Then** the other results stay visible, and at most one small, non-blocking note says some online results are missing.
7. **Given** the device is offline, **When** the user searches, **Then** saved foods are searched normally, with one compact offline note and no error screen.
8. **Given** no result matches, **When** the list is empty, **Then** the empty state offers "Inserisci a mano", "Ricette", barcode scan and label scan as next steps.

---

### User Story 2 - Log a found food in one screen (Priority: P1)

Tapping any result — saved, Open Food Facts or YAZIO, or a scanned barcode — opens one logging screen: product name and brand, quantity with unit or serving, meal (preset from where the user came from or the time of day), a live summary of kcal and macros, and a prominent "Registra". Nutrition values are not shown as editable fields unless some are missing; otherwise they are edited only through an explicit "Modifica valori". Logging an online product also saves it to the library.

**Why this priority**: Today an online product needs 6 taps over two screens and a 9-field form (A-06). Every meal pays this cost.

**Independent Test**: Log 10 saved foods and 10 online foods. Count taps from the diary to the saved entry and check that online foods land in the library with their source.

**Acceptance Scenarios**:

1. **Given** a result with complete values, **When** the user taps it, **Then** a single screen shows quantity, meal and a summary, and "Registra" saves the entry and returns to the diary.
2. **Given** an online result with missing values, **When** the user taps it, **Then** the same screen marks what is missing and shows only the missing fields for completion; "Registra" is enabled once they are filled.
3. **Given** a food that has servings, **When** the logging screen opens, **Then** the first serving is preselected with quantity 1; otherwise 100 g or 100 ml.
4. **Given** the user opened Add from a meal in the diary, **When** the logging screen opens, **Then** that meal is preselected.
5. **Given** a saved food whose source now returns different values, **When** its logging screen opens, **Then** the difference is shown with a one-tap update (FR-009a).

---

### User Story 3 - A calm diary that puts the day first (Priority: P1)

The diary opens on today with the day header first: a calorie ring with the remaining kcal in its centre and three smaller rings for the macros, inspired by activity rings, each also showing its value as text, including how far over a target the user is. Each meal is a section whose header has the meal name, its kcal and a "+" that adds straight to that meal. There are no action rows under the meals. Copying a meal, duplicating or moving an entry, and deleting live in context menus and swipe actions, and deleting can be undone. Suggestions and recurring meals sit in one compact block that logs with a single tap and hides when empty. The user moves between days with small arrows beside the short title, or by tapping the title to open a calendar.

**Why this priority**: The diary is the screen the user sees most. Today an empty day shows 8 action rows, and date navigation crams 3 controls into the top bar (A-07, A-11, A-13, A-14, A-17, A-20).

**Independent Test**: Open an empty day and count visible action rows (target 0). Run: add to lunch, copy yesterday's dinner, delete and undo an entry, go back 3 days with the arrows and return to today, confirm a recurring meal. Count taps for each.

**Acceptance Scenarios**:

1. **Given** an empty day, **When** the diary is shown, **Then** it shows the day header and four meal sections, each with a "+" in its header, and no other action rows.
2. **Given** the user taps the "+" of Pranzo, **When** Add opens, **Then** it is the search of Story 1 with Pranzo preselected.
3. **Given** an entry, **When** the user swipes it or long-presses it, **Then** delete, duplicate, move to another meal or day, and edit quantity are available, and delete happens without an alert.
4. **Given** an entry was just deleted, **When** the user taps the undo control (visible for at least 5 seconds) or uses the system undo gesture while the diary is still shown, **Then** the entry is restored exactly.
5. **Given** a meal section, **When** the user long-presses its header or opens its menu, **Then** "Copia da un altro giorno" is offered, and copying needs at most a source day choice and one confirmation.
6. **Given** protein eaten is above target, **When** the header is shown, **Then** the overrun is visible as a number and a symbol, not only by colour.
7. **Given** today is shown, **When** the user taps the previous-day arrow beside the title, **Then** the previous day is shown; **When** the user taps the title, **Then** a calendar opens; **When** not on today, **Then** a "Oggi" control returns to today in 1 tap. Swiping sideways on the diary never changes the day.
9. **Given** any day, **When** the diary is shown, **Then** the header shows a calorie ring with the remaining kcal as a number in its centre, and three smaller rings for protein, carbohydrates and fat, each with its value as text.
10. **Given** the user has eaten more than the budget, **When** the header is shown, **Then** the ring continues past full in a second lap, and the centre shows how many kcal over, with a symbol, not only a colour change.
8. **Given** a recurring meal is due, **When** the diary is shown, **Then** it appears as one row; a tap confirms it and a swipe skips it.

---

### User Story 4 - Icon-first, short copy across the whole app (Priority: P2)

Every screen in the app — diary, add and search, logging, scanners, assistant, recipes, recurring meals, progress, onboarding and all settings — uses system symbols for familiar actions, short labels where text is needed, and at most one line of helper text, with longer explanations behind an info button. Required notices stay in full.

**Why this priority**: The user asked for icons instead of long text everywhere. The audit found long explanations and verbose labels on 12 screens (A-15, A-19, A-21, A-22).

**Independent Test**: For each screen in the inventory (FR-031), count visible words and text buttons before and after, and run a VoiceOver and largest-text pass.

**Acceptance Scenarios**:

1. **Given** any screen, **When** it is shown, **Then** familiar actions (add, delete, edit, copy, duplicate, scan barcode, scan label, describe meal, search, favourite, share, close, settings, water) are symbols, the same symbol for the same action everywhere.
2. **Given** a symbol-only control, **When** VoiceOver focuses on it or the user long-presses it, **Then** its name is read or shown, in Italian or English.
3. **Given** an action with no widely recognised symbol, **When** it is shown, **Then** it keeps a text label of at most 3 words.
4. **Given** helper text longer than one line, **When** the screen is reviewed, **Then** it is shortened to one line or moved behind an info button, unless it is a required notice (FR-016).
5. **Given** a sheet with no unsaved changes, **When** it is shown, **Then** it closes with the standard close control; "Annulla" appears only where changes would be discarded.

---

### User Story 5 - Every audit finding fixed and checked again (Priority: P2)

Every finding in `audit.md` is fixed, or for Medium and Low only, deferred with a written reason. After the fixes, the screens are reviewed again with the same skill and method, in light and dark mode, at default and largest accessibility text size, with VoiceOver, and the result is recorded in the same file.

**Why this priority**: The user asked for audit plus correction. Without the second pass there is no proof the fixes landed.

**Independent Test**: Read the re-audit section of `audit.md`: every finding has a status, there are zero open Critical or High findings, and the screen inventory is fully covered.

**Acceptance Scenarios**:

1. **Given** finding A-01, **When** the feature is complete, **Then** both charts say which mark is intake and which is the target without relying on colour, and VoiceOver reads a summary.
2. **Given** each High finding (A-01 … A-09), **When** the feature is complete, **Then** it is fixed and verified on the simulator.
3. **Given** a Medium or Low finding left open, **When** the re-audit is read, **Then** it has a written reason.

---

### User Story 6 - The whole app in English too (Priority: P2)

With the device in English, every screen, alert, notification, widget and shortcut is in English; with the device in Italian, everything is in Italian. Day names, dates, numbers and units follow the device locale.

**Why this priority**: 001 FR-030 requires both languages, and the audit found no English at all (A-08).

**Independent Test**: Switch the device language to English and walk the screen inventory: no Italian string remains. Repeat in Italian.

**Acceptance Scenarios**:

1. **Given** the device language is English, **When** any screen in the inventory is shown, **Then** no Italian text appears, except food names that come from data.
2. **Given** a recurring meal set for Monday and Thursday, **When** it is listed in either language, **Then** day names are in the device language.

---

### Edge Cases

- Very short queries (1 character): only saved foods are searched; online sources are queried from 2 characters on.
- The user types quickly: online sources are not queried for every keystroke, and answers to an older query are discarded.
- The user taps a result while online results are still arriving: the list doesn't move under the finger.
- Two online sources return the same product with different values: it is shown once. The Open Food Facts version is preferred (FR-008 tie-break), and the user can see the other values on the logging screen.
- A barcode found by both Open Food Facts and YAZIO with conflicting values: the Open Food Facts value is used, and the logging screen shows that the two sources disagree, with the YAZIO value available.
- A barcode found only by YAZIO while Open Food Facts doesn't answer in time: the YAZIO product is used and saved, and it is marked as YAZIO.
- A saved food comes back from its source with different values: the saved copy and past diary entries are unchanged, and the logging screen offers the update (FR-009a).
- An online source rate-limits or refuses requests: it is skipped for a cool-down period, and the other sources are unaffected.
- Undo after the user has left the diary or the app was closed: undo is offered only while the diary is still shown; after that the deletion is final.
- Several entries deleted one after another: each deletion can be undone, most recent first.
- Largest accessibility text size: the day header, meal headers with "+" and logging screen stay usable without truncating numbers; a symbol-only control shows its label again if needed.
- Reduced Motion, Increase Contrast, Reduce Transparency: no meaning is lost; state is never shown by colour alone.
- Long Italian labels and English labels of different length: labels wrap rather than clip.

## Requirements *(mandatory)*

### Functional Requirements

**Seamless search** (audit A-03, A-05)
- **FR-001**: Search MUST present one merged result list from the personal library and every online source, with no source sections, tabs or toggles.
- **FR-002**: Saved foods (own foods, favourites, recent foods) MUST be searched as the user types, appear within 0.5 seconds, come first, and work offline.
- **FR-003**: Online sources MUST be queried automatically, with no submit and no "search online" button, after the user pauses typing on a query of at least 2 characters (about 1 s for Open Food Facts, whose terms forbid per-keystroke search). Their results MUST be added below the saved foods as they arrive, without moving the row the user is looking at or touching.
- **FR-004**: Results MUST be deduplicated. Two results are the same product when their barcodes are equal, or when their names match (ignoring case, accents and spacing), their basis is the same and their energy per 100 g/100 ml differs by at most 3%. The saved version always wins, then Open Food Facts, then a verified YAZIO product.
- **FR-005**: Each online result MUST show its source (Open Food Facts or YAZIO), and each saved food a "saved" mark, with a compact marker that has an accessibility label.
- **FR-006**: A source that fails, times out (5 seconds) or rate-limits MUST NOT block, clear or delay the other results. The user sees at most one small, non-blocking note. Offline shows one compact note, not an error.
- **FR-007**: Responses to a superseded query MUST be discarded. More online results MUST load automatically when the user reaches the end of the list.
- **FR-008**: Online results from all sources MUST be ranked together, not grouped by source: exact and prefix name matches first, then products with complete nutrition values. On a tie, Open Food Facts comes before YAZIO.
- **FR-009**: Picking an online result MUST open the logging screen (FR-025) and, on logging, save the food to the personal library with its source (001 FR-010a).
- **FR-009a**: A food in the personal library MUST NOT change by itself when its source later returns different values. When a search or barcode lookup returns newer values for a saved food, its detail screen MUST show the difference and offer a one-tap update. The update applies only to entries logged afterwards; existing diary entries keep their values.
- **FR-010**: Searches and product lookups MUST send only the search text or product identifier, plus the country and language of the device locale and fixed constant parameters where a source requires them (YAZIO requires a `sex` value: a constant, never taken from the profile). No user identifier, account, profile or diary data is sent.

**Food sources**
- **FR-011**: Open Food Facts stays the online source, under the terms in 001 FR-010.
- **FR-012**: Text search MUST also query the YAZIO food catalogue described in `swagger/yazio-openapi.yaml` (product search and product detail), at the same time as Open Food Facts. Only the endpoints that answer without an account are used. Svotao MUST NOT sign in to YAZIO, create an account or send any user data. This amends 001 FR-010 and FR-027.
- **FR-012a**: The YAZIO source MUST be on by default, and the user MUST be able to turn it off in settings. When it is off, no request reaches YAZIO.
- **FR-012b**: Foods from YAZIO MUST be marked as YAZIO in the result list, on the detail screen and in the personal library, and the about screen MUST name YAZIO as an unofficial data source next to the Open Food Facts attribution.
- **FR-012c**: If the YAZIO source stops answering or changes its response format, search MUST keep working with the personal library and Open Food Facts (FR-006), and products already saved from YAZIO MUST stay usable offline.
- **FR-012d**: A barcode that is not in the personal library MUST be looked up in Open Food Facts and YAZIO at the same time. If both find it, the answers are merged into one product: the Open Food Facts values are preferred, and any nutrition value or serving size it lacks is filled in from YAZIO, with both sources recorded on the food. If only one finds it, that one is used. If neither finds it within 5 seconds, the label-scan flow from 001 FR-012 is offered. This amends 001 FR-011.
- **FR-012e**: The privacy text in the about screen MUST list both online sources and what each receives (audit A-09).

**Icon-first, short copy** (audit A-15, A-19, A-21)
- **FR-013**: On every screen in the inventory (FR-031), actions with a widely recognised meaning MUST use system symbols instead of text buttons: at least add, delete, edit, copy, duplicate, scan barcode, scan label, describe meal, search, favourite, share, close, settings and water.
- **FR-013a**: The bottom tab bar MUST keep an icon plus a one-word text label on every tab. The icon-first rule in FR-013 applies to actions inside screens, not to tab bar items.
- **FR-014**: Every symbol-only control MUST have an accessibility label in Italian and English, and MUST reveal its name on long press or at accessibility text sizes.
- **FR-015**: Actions without a widely recognised symbol MUST keep a text label of at most 3 words.
- **FR-016**: Helper text MUST be at most one line, or moved behind an info button. Text for consent, privacy, health permissions, erase-all confirmation and the "not medical advice" notice MUST stay in full.
- **FR-017**: The same action MUST use the same symbol and the same verb on every screen. Sheets without unsaved changes MUST close with the standard close control; "Annulla" is used only where changes would be discarded.
- **FR-018**: Tap targets MUST stay at least 44×44 points.

**Design audit and fixes** (audit A-01 … A-24)
- **FR-019**: Every finding in `audit.md` MUST end with a status: fixed, or (Medium and Low only) deferred with a written reason. Critical and High findings MUST be fixed.
- **FR-020**: After the fixes, the screen inventory MUST be reviewed again with the same method, in light and dark mode, at default and largest accessibility text size and with VoiceOver, and the result recorded in `audit.md`.

**Navigation and the Add entry point** (audit A-02, A-04)
- **FR-021**: The tab bar MUST NOT contain a tab that performs an action. The "Aggiungi" tab MUST be removed, leaving three tabs (Diario, Progressi, Impostazioni). Add MUST be reachable from the "+" in each meal section header (FR-027) and from a "+" in the diary's top bar, which adds to the meal for the current time. Barcode and label scans started from shortcuts or intents keep opening directly (001 FR-019).
- **FR-022**: Add MUST open directly on search (Story 1), with the field focused. Barcode scan, label scan and meal description MUST be icon actions next to the search field; manual entry and recipes MUST be reachable from the empty state and from a menu next to the field. The separate menu of 6 choices MUST be removed.
- **FR-023**: Add MUST know the target meal: the meal whose "+" was tapped, otherwise the meal for the current time (001 behaviour).
- **FR-024**: After logging, the user MUST return to the screen Add was opened from, showing the new entry.

**Logging screen** (audit A-06)
- **FR-025**: One logging screen MUST serve saved foods, online results, scanned barcodes and recipes: name and brand, quantity with unit or serving, meal, a live summary of kcal and macros, and a prominent "Registra". No second confirmation screen.
- **FR-026**: Nutrition values MUST be shown as a read-only summary when complete. Missing required values MUST be shown as fields to complete on the same screen; all values MUST be editable through an explicit "Modifica valori".

**Diary** (audit A-07, A-10, A-11, A-13, A-14, A-17, A-20)
- **FR-027**: Each meal section header MUST show the meal name, its kcal and a "+" that opens Add for that meal. Meal sections MUST NOT contain action rows.
- **FR-028**: Entries MUST offer, by swipe and by context menu: delete, duplicate, move to another meal or day, and edit quantity. Meals MUST offer "Copia da un altro giorno" from a header menu. Editing an entry MUST change only quantity, unit and meal; copy and move MUST be separate, named actions.
- **FR-029**: Deleting an entry, a recurring meal or a recipe MUST NOT ask for confirmation and MUST be undoable while the screen is shown, through a visible undo control, shown for at least 5 seconds after each deletion, and the system undo gesture, which works for as long as the screen is shown.
- **FR-030**: The diary MUST show a short title ("Oggi", "Ieri", or a short date). Previous-day and next-day arrows sit beside the title, each with an accessibility label; tapping the title opens a calendar; a "Oggi" control appears only when another day is shown. Horizontal swipes on the diary are reserved for entry swipe actions (FR-028) and do not change the day.
- **FR-030d**: The day header MUST be a set of progress rings in the spirit of activity rings: one ring for calories against the day's budget, with the remaining kcal as a large number in its centre, and three smaller rings for protein, carbohydrates and fat. Every ring MUST also show its value as text ("120 / 140 g"). Overruns MUST draw a second lap and show the overrun as a number with a symbol. The rings MUST use the app's own colours, one per nutrient and the same wherever that nutrient appears, and MUST NOT copy the Activity app's colours or its Move/Exercise/Stand labels. VoiceOver MUST read the header as one summary ("1.240 kcal rimanenti su 2.000; proteine 80 su 140 g; …"). At the largest accessibility text sizes the numbers MUST stay readable: the rings move above the values instead of the text shrinking.
- **FR-030a**: Suggestions and due recurring meals MUST be shown as one compact block that hides when empty; a tap logs or confirms, a swipe skips. No buttons inside rows.
- **FR-030b**: Macro progress MUST show overruns as a number and a symbol, not only by colour or a capped bar.
- **FR-030c**: Water MUST be logged with one tap for the default amount, with other amounts from a menu and a custom amount in a small sheet, not in an alert.

**Whole-app scope and feedback** (audit A-01, A-12, A-16, A-18, A-22, A-23, A-24)
- **FR-031**: The screen inventory covered by FR-013 … FR-020 is every user-facing screen: diary, entry edit, copy meal, add/search, logging, barcode scan and not-found, label scan and review, manual food form, assistant, recipes list/editor/log, recurring list/editor, progress, weight entry, target proposal, onboarding, settings, targets, reminders, health, data portability, erase all, about.
- **FR-032**: Validation errors MUST appear next to the field they concern; save failures MUST appear as non-blocking feedback near the action, not as text at the bottom of a form.
- **FR-033**: Each colour MUST carry one meaning across the app, and no information MUST rely on colour alone. Charts MUST have a legend or direct labels and an accessible summary.
- **FR-034**: Blur and glass materials MUST be used only on floating controls (bars, overlays), not on content cards.
- **FR-035**: Text and symbols MUST scale with Dynamic Type; no control or field MUST use a fixed size that clips at the largest accessibility size.
- **FR-036**: Empty states MUST state the next step as an action, not refer to a position on screen.

**Language** (audit A-08)
- **FR-037**: Every user-facing string MUST be available in Italian and English and follow the device language (001 FR-030), including alerts, notifications, widgets and shortcuts. Day names, dates, numbers and units MUST come from the device locale.

### Key Entities

- **Search Result**: one food shown in the merged list: name, brand, energy per 100 g/100 ml, source, completeness flag and, when present, a barcode used for deduplication.
- **Search Provider**: a place results come from (personal library, Open Food Facts, YAZIO), with its tie-break order, its timeout, whether the user turned it on, and whether it is cooling down after errors.
- **Food** (from 001): gains YAZIO as a possible source, keeps the source (or both sources, after a merged barcode lookup) and the source product identifier of an online pick, and the date its values were last taken from the source.
- **Audit Finding**: an id (A-nn), screen, file and line, guideline cited, severity (Critical, High, Medium, Low) and status (open, fixed, deferred with reason), kept in `audit.md`.
- **Undoable Action**: a deletion with what is needed to restore it exactly, available while its screen is shown.

## Success Criteria *(mandatory)*

### Measurable Outcomes

Baselines are counted from the current code in `audit.md › Baseline in tocchi`.

- **SC-001**: Logging a saved food found by search takes at most 3 taps plus typing from the diary (baseline 4).
- **SC-002**: Logging an online food found by search takes at most 3 taps plus typing, with no Return and no "search online" tap (baseline 6).
- **SC-003**: Logging a new product by barcode takes at most 3 taps from the diary, not counting framing the code (baseline 4).
- **SC-004**: Saved foods appear in under 0.5 seconds for 95% of searches; online results appear without any extra action in under 3 seconds for 90% of 20 test searches on a connection of at least 10 Mbit/s.
- **SC-005**: An empty diary day shows 0 action rows (baseline 8).
- **SC-006**: 100% of symbol-only controls have an accessibility label in both languages, checked by a VoiceOver pass over the whole screen inventory.
- **SC-007**: Across 20 test searches, no product appears twice ("the same product" as defined in FR-004), and with one online source unreachable 100% of searches still show the other results without a blocking error.
- **SC-008**: `audit.md` ends with 0 open Critical or High findings, and every deferred finding has a reason.
- **SC-009**: In a 6-task test (log by search, log by barcode, add to a chosen meal, copy yesterday's dinner, delete and undo an entry, log a custom water amount) the user completes every task on the first try, without wrong taps on a symbol they didn't recognise.
- **SC-010**: Network inspection over a full day of use shows only Open Food Facts and YAZIO lookups, none carrying data beyond a search text, a barcode or a product identifier, the device's country and language, and fixed constants (FR-010). With the YAZIO source off, no YAZIO request appears. (Replaces 001 SC-005.)
- **SC-011**: Across 20 test searches of common Italian foods, at least 90% return at least one online result with complete nutrition values.
- **SC-012**: With the device in English, a walk through the screen inventory shows no Italian interface text; in Italian, no English interface text.
- **SC-013**: At the largest accessibility text size, every screen in the inventory remains usable, with no clipped numbers in the day header, meal headers and logging screen.

## Assumptions

- **Scope**: the whole iPhone app (FR-031). Widgets, App Intents and notifications are in scope only for language (FR-037) and shared symbol choices; their layouts are not redesigned.
- **Audit method**: `audit.md` was produced from source code with the `apple-design` skill and the HIG pages it ships. Dynamic Type, dark mode and VoiceOver checks happen on the simulator during the fixes and the re-audit. The skill's eval script and its Brazilian Portuguese copy rules are not used.
- **Symbols**: Apple's system symbol set, so symbols match iOS and scale with Dynamic Type.
- **Identity**: the day header, drawn as progress rings in the spirit of activity rings (FR-030d), is the one place where the app spends visual emphasis (audit Craft notes); everything else stays system-standard and quiet. The four ring colours are the only new palette; no new typeface.
- **Search behaviour**: "seamless" means typing is the only action needed: no submit, no source choice, no paging button, no blocking errors. It doesn't mean results stay frozen while online sources answer.
- **YAZIO source**: Svotao runs only on the user's own device and is not distributed. The YAZIO API is private and undocumented; the user accepted the terms-of-service, database-rights and reliability risks. The query parameters (country and language) follow the device locale.
- **Undo**: undo lasts while the screen that performed the deletion is shown; there is no undo history across launches.
- **Unchanged from 001**: local-first storage, no account, no analytics, offline behaviour, label-scan and assistant behaviour, and the 5-second online timeout.
- **Out of scope**: new features beyond the flows above, iPad layouts, a new visual identity, and changes to how nutrition targets are computed.
