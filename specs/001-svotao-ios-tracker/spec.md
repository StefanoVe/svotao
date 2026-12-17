# Feature Specification: Svotao, a local-first calorie tracker for iPhone

**Feature Branch**: `001-svotao-ios-tracker`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "vorrei eliminare quel svotao-client e fare un app nativa iOS ispirata a yazio (e che usa il suo database) che è in grado di scansionare le tabelle nutrizionali di un alimento e inserirlo e in generale offre molti piu automatismi per la gestione del calorie tracker. l'app si chiamerà svotao e sarà local only. dovrà integrare inoltre la possiblità di linkare un abbonamento Claude Code da usare come asssistente. in assenza di ciò dovrà usare i modelli nativi LLM e image recognition del dispositivo iOS"

> **Scope note on the input**: The app takes inspiration from YAZIO's *features and flows* only: a food diary, daily goals, barcode lookup and progress views. It does not use YAZIO's name, branding or visual design. *(Amended by 002: YAZIO's food catalogue is queried online as a search source, see `specs/002-ui-simplify-food-search` FR-012.)* The installer file mentioned in the request is not an input to this spec, and nothing is taken from it. The food data comes from the public Open Food Facts service (queried online, nothing bundled), from the user's own scans, and from the user's own YAZIO data obtained through a GDPR data-access export (see FR-010 and FR-031). Linking Claude is deferred: v1 uses only on-device models.

## Clarifications

### Session 2026-12-16

- Q: How does the food database reach the phone, and how is it updated? → A: No local database. Barcodes and searches are looked up online through the public Open Food Facts service, together with the user's personal library. Offline, unknown barcodes are not found. *(Amended by 002 FR-012 and FR-012d: the YAZIO catalogue is also queried.)*
- Q: Should Svotao data be included in the phone's automatic backup (iCloud or computer)? → A: Yes, always included. Manual export remains available.
- Q: Without Claude, what should a photo of a plate do in v1? → A: Nothing: meal-photo recognition is out of v1. Logging is by label scan, barcode and free text.
- Q: Should Svotao exchange data with the iPhone Health app? → A: Yes: read weight and active energy (active energy adds to the daily budget only if the user turns it on), write meal calories and macros.
- Q: Which iPhone and iOS version will Svotao run on? → A: iPhone Air with iOS 27 (supports Apple Intelligence); iOS 27 is the minimum version.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Log a packaged food by scanning its nutrition label (Priority: P1)

The user points the camera at the nutrition facts table on a package. Svotao reads energy, fat, saturated fat, carbohydrates, sugars, fibre, protein and salt, per 100 g or 100 ml and per serving if shown. It pre-fills a new food entry. The user checks the values, picks the quantity eaten and the meal (breakfast, lunch, dinner, snack), and saves. The food is stored in the user's personal food library, so they can log it again without scanning.

**Why this priority**: Label scanning is the headline capability and the main time saver over manual entry. On its own, with a diary, it is already a usable calorie tracker.

**Independent Test**: Scan 10 real Italian and European nutrition labels on a supported device with no network. Check that each one produces an editable entry with the correct values, and that the day's totals update.

**Acceptance Scenarios**:

1. **Given** a clearly lit label in Italian or English, **When** the user scans it, **Then** the app shows every recognised nutrient with its value and unit, and highlights any field it could not read.
2. **Given** a label that gives values per 100 g only, **When** the user enters 35 g eaten, **Then** the entry stores values scaled to 35 g.
3. **Given** a label whose kcal and kJ values disagree with each other or with the macros by more than 15%, **When** the scan completes, **Then** the app flags the inconsistency before saving.
4. **Given** the device has no network, **When** the user scans a label, **Then** the scan and save work exactly as when online.

---

### User Story 2 - Daily diary, goals and progress (Priority: P1)

The user sets a profile (sex, age, height, weight, activity level, goal: lose, maintain or gain, with a weekly rate). Svotao computes a daily calorie target and a macro split, both of which the user can override. The home screen shows today's diary grouped by meal: calories eaten, calories remaining, macro progress and water. The user can browse past days, edit or delete entries, log weight, and see weekly and monthly trends.

**Why this priority**: Without a diary and goals there is nothing to track. Every other story feeds this one.

**Independent Test**: Create a profile, log foods by manual entry for 7 days, log 3 weight measurements, and check that the totals, remaining calories and trend charts are correct.

**Acceptance Scenarios**:

1. **Given** a completed profile, **When** the user finishes onboarding, **Then** a daily calorie target and macro targets are shown with a short explanation of how they were computed.
2. **Given** entries logged for today, **When** the user deletes one, **Then** the totals update immediately.
3. **Given** 4 or more weight entries over at least 2 weeks, **When** the user opens progress, **Then** a weight trend and the average daily intake for the period are shown.

---

### User Story 3 - Find foods by barcode or search (Priority: P2)

The user scans a product barcode or types a food name. Svotao looks it up first in the personal library, then online in Open Food Facts. If the product is found, it is ready to log, and it is saved to the personal library, so the next lookup works offline. If it is not found, the app offers to scan the nutrition label (Story 1) and links the result to that barcode, so the next scan finds it.

**Why this priority**: Barcode and search lookups are the fastest path for repeat and common foods. New products need a network connection.

**Independent Test**: Online, scan the barcodes of 20 common products sold in Italy and search 20 foods (e.g. "pasta", "mela"), and measure how many are found. Then go offline, scan the same barcodes again and check they are all found in the personal library, and check that a new barcode leads to the label-scan flow.

**Acceptance Scenarios**:

1. **Given** a network connection and a barcode known to Open Food Facts, **When** it is scanned, **Then** the product name and nutrition per 100 g appear, and the product is saved to the personal library.
4. **Given** no network and a barcode not in the personal library, **When** it is scanned, **Then** the app says the product cannot be looked up offline and offers the label scan.
2. **Given** an unknown barcode, **When** it is scanned, **Then** the user is offered a label scan, and the saved food is linked to that barcode.
3. **Given** a typed query, **When** results are shown, **Then** the user's own foods and recently used foods rank first.

---

### User Story 4 - Automations that reduce manual logging (Priority: P2)

Svotao learns the user's habits and does routine work for them:
- It suggests the meals the user usually eats at this time and on this day of the week, so they can log with one tap.
- The user can copy a previous meal or day.
- It offers recurring meals (e.g. "same breakfast every weekday"), which the user confirms with one tap.
- The user can save recipes and composite meals with per-serving totals.
- It sends smart reminders when a usual meal has not been logged.
- It adjusts targets based on the weight trend, with the user's confirmation.
- The user can log quickly from outside the app (home screen widget, shortcut, voice).

**Why this priority**: This is the main way Svotao differs from existing trackers ("molti più automatismi"). It needs Stories 1 to 3 to have data to learn from.

**Independent Test**: Seed 14 days of diary history with repeated breakfasts. Check that on day 15 the usual breakfast is suggested at the usual time and is logged with one tap.

**Acceptance Scenarios**:

1. **Given** the user logged the same breakfast on 5 of the last 7 weekdays, **When** they open the app on a weekday morning, **Then** that breakfast is the first suggestion.
2. **Given** the user usually logs lunch by 14:00 and has not done so, **When** it is 14:30, **Then** one reminder is sent, if reminders are enabled.
3. **Given** a recipe with 4 ingredients and 3 servings, **When** the user logs 1 serving, **Then** one third of the recipe totals is logged.
4. **Given** the weight trend differs from the goal rate for 3 weeks, **When** the user opens progress, **Then** the app proposes a new calorie target and applies it only if the user accepts.

---

### User Story 5 - AI assistant on the device (Priority: P2)

The user can use an assistant that runs entirely on the device:
- They can describe a meal in free text ("due uova strapazzate e una fetta di pane integrale") and have it turned into diary entries.
- They can ask questions about their own data ("quanta proteina ho mangiato questa settimana?").

The device's built-in language and image models are used when they are available. Every AI estimate is shown as a proposal for the user to edit before it is saved.

**Why this priority**: This lets every user have automatic logging without sending data anywhere, which keeps the app local-first.

**Independent Test**: In airplane mode, on a device with built-in language-model support, log 10 meals by free text and check that each produces editable proposals. On a device without that support, check that the label scan and manual entry still work and that the AI options are clearly marked unavailable.

**Acceptance Scenarios**:

1. **Given** a device with on-device language-model support and no network, **When** the user types a meal description, **Then** proposed entries with quantities and nutrition appear for confirmation.
2. **Given** a free-text meal description with quantities ("200 g di pasta"), **When** it is parsed, **Then** each proposed item shows that quantity, and the user can change it before saving.
3. **Given** a device without on-device language-model support, **When** the user opens the assistant, **Then** the app explains what is unavailable and offers label scan, barcode and manual entry instead.

---

### User Story 6 - Own and move your data (Priority: P3)

Because there is no Svotao account or server, the user can export the whole diary, food library, recipes and weight history to a file, and import it on a new device. They can also erase everything. They can also import the data export they requested from YAZIO under GDPR (their own diary, custom foods and weight history), so they start with their history and usual foods.

**Why this priority**: Local-first means that the device is the only copy, so a way to back up and move the data is needed before real use. It is not needed for a first demo.

**Independent Test**: Export, wipe the app, import, and check that all diary days, foods, recipes and settings are restored identically.

**Acceptance Scenarios**:

1. **Given** 90 days of data, **When** the user exports and then imports on a clean install, **Then** all records match.
2. **Given** the user chooses to erase all data, **When** they confirm, **Then** every record is deleted.
3. **Given** a GDPR data export file from YAZIO, **When** the user imports it, **Then** diary entries, custom foods and weight entries are added, records that could not be mapped are listed, and nothing already in Svotao is overwritten.

---

### Edge Cases

- A blurry, curved, glossy or partly hidden label: the app reads what it can, marks the missing fields, and lets the user retake the scan or type the values.
- A label in a language other than Italian or English, or with non-standard nutrient names: the app falls back to manual completion for the fields it could not match.
- Units given only in kJ, or only per serving with no serving weight: the app derives kcal from kJ, and asks for the serving weight before scaling.
- A device without on-device language-model support, or with it turned off: label scan (text recognition plus rule-based parsing), barcode, search and manual entry still work in full.
- The same barcode is in both the personal library and Open Food Facts with different values: the personal version wins, and the user can see both.
- A free-text description is vague ("un piatto di pasta"): the app proposes a typical portion, marks it as an estimate and never logs it silently.
- Time zone changes and logging after midnight: an entry belongs to the day the user chooses, which defaults to the local calendar day.
- A YAZIO export whose format is unknown or has changed: the import reports which records it skipped and imports the rest.
- Open Food Facts is unreachable, slow (no answer within 5 seconds) or refuses the request because of rate limits: the app says so and offers the label scan or manual entry. The user's input is not lost.
- An Open Food Facts product has missing or implausible nutrition values: the app shows what is missing and asks the user to complete or scan the label before logging.
- Storage is full during an export or a photo capture: the user is told, and no partial data is saved over existing data.

## Requirements *(mandatory)*

### Functional Requirements

**Profile, goals and diary**
- **FR-001**: Users MUST be able to create a profile (sex, birth date, height, weight, activity level, goal, weekly rate) without creating any account.
- **FR-002**: The system MUST compute a daily calorie target and macro targets from the profile using a published equation (Mifflin-St Jeor by default). The user MUST be able to override both.
- **FR-003**: Users MUST be able to log food entries into meals (breakfast, lunch, dinner, snack) for any day, and edit, move, copy or delete them.
- **FR-004**: The system MUST show for each day: calories eaten and remaining, protein, carbohydrates and fat against their targets, and water intake.
- **FR-005**: Users MUST be able to log body weight and water, and view daily, weekly and monthly trends of intake and weight.

**Nutrition label scanning**
- **FR-006**: The system MUST read a nutrition facts table from the camera or from a photo in the library and extract at least: energy (kcal and/or kJ), fat, saturated fat, carbohydrates, sugars, fibre, protein and salt, per 100 g/100 ml and per serving when present.
- **FR-007**: Label scanning MUST work on every supported device, with no network and without requiring an AI model.
- **FR-008**: The system MUST show the extracted values for review, mark fields it could not read or that are inconsistent (energy vs. macros), and let the user correct any value before saving.
- **FR-009**: A scanned food MUST be saved to the user's personal food library, optionally linked to a barcode and a product name.

**Food database, barcode and search**
- **FR-010**: The system MUST NOT bundle a food database. Barcode lookup and text search MUST query the public Open Food Facts service online, following its terms of use (app identification, rate limits, ODbL attribution shown in the app). *(Amended by 002 FR-012: text search also queries the YAZIO catalogue, on by default, without any account.)*
- **FR-010a**: Every product the user looks up and logs MUST be saved to the personal library, so it works offline from then on.
- **FR-011**: Users MUST be able to scan a product barcode and, if it is found, log the product *(amended by 002 FR-012d: unknown barcodes are looked up in Open Food Facts and YAZIO together)* with nutrition values per 100 g and the serving size.
- **FR-012**: When a barcode is not found, the system MUST offer the label-scan flow and link the result to that barcode.
- **FR-013**: Search MUST show the user's own foods, favourites and recent foods first, also offline, and online results from Open Food Facts after them.
- **FR-014**: Users MUST be able to create foods by hand, and create recipes or composite meals whose per-serving nutrition is computed from their ingredients.

**Automations**
- **FR-015**: The system MUST suggest likely meals based on the user's history by time of day and day of week, and log a suggestion with one tap.
- **FR-016**: Users MUST be able to copy a meal or a whole day to another day, and define recurring meals that appear for one-tap confirmation.
- **FR-017**: The system MUST offer optional reminders for meals, water and weigh-ins. Meal reminders adapt to the user's usual logging times and are skipped when the meal is already logged.
- **FR-018**: The system MUST propose an adjusted calorie target when the 3-week weight trend departs from the goal rate, and apply it only after the user accepts.
- **FR-019**: Users MUST be able to log water, a favourite food or a recent meal from outside the app (home screen widget, system shortcuts and voice assistant).

**Assistant (on-device by default)**
- **FR-020**: When the device supports it, the system MUST offer, using only on-device models: meal logging from free text and answers to questions about the user's own diary.
- **FR-021**: Every AI-generated entry MUST be presented as an editable proposal and MUST NOT be saved without the user's confirmation.
- **FR-022**: When on-device AI is unavailable, the system MUST hide or disable the AI features with an explanation, and keep every non-AI feature fully working.

*(FR-023 – FR-026 removed: the Claude link is deferred out of v1.)*

**Local-first and data ownership**
- **FR-027**: All user data MUST be stored only on the device. The only network traffic allowed is the Open Food Facts lookups in FR-010 and the YAZIO lookups in 002 FR-012, which carry only the barcode, the search text or a product identifier, plus the device's country and language and fixed constants (002 FR-010): no account, no identifier of the user, no diary data. No analytics or tracking.
- **FR-028**: Users MUST be able to export all their data to a single file and import it, with a full round-trip.
- **FR-029**: Users MUST be able to erase all data in one confirmed action. If Health is enabled, the confirmation MUST also ask whether to remove the meals and weights Svotao wrote to the Health app. Only if the user agrees are those samples deleted (matched by their sync identifiers). Data written by other apps is never touched.
- **FR-029a**: All user data MUST be included in the device's standard backup (iCloud or computer), so restoring a backup on a new or reset device restores Svotao data with no extra steps.
- **FR-030**: The interface MUST be available in Italian and English. Numbers and dates follow the device locale.
- **FR-031**: Users MUST be able to import their own YAZIO GDPR data export (diary entries, custom foods, weight history). The import MUST report the records it could not map and MUST NOT overwrite existing Svotao data.

**Health app**
- **FR-032**: With the user's permission, the system MUST read body weight and active energy from the device's health data store and show imported weights in the weight trend. Weights already logged in Svotao for the same day MUST NOT be duplicated.
- **FR-033**: Active energy MUST add to the day's calorie budget only when the user turns this option on (off by default).
- **FR-034**: With the user's permission, the system MUST write each logged meal's calories, protein, carbohydrates and fat to the device's health data store, and update or remove them when the entry is edited or deleted.
- **FR-035**: If health permissions are denied or revoked, every other feature MUST keep working, and weight is logged by hand.

### Key Entities

- **Profile**: personal data and goal used to compute targets. It holds the current calorie and macro targets and the history of target changes.
- **Food**: a named item with nutrition per 100 g/100 ml, optional serving sizes, an optional barcode and brand, and a source (Open Food Facts, label scan, manual, AI estimate, YAZIO import).
- **Recipe**: a named composition of foods with quantities and a number of servings. Its per-serving nutrition is derived from its ingredients.
- **Diary Entry**: a food or recipe, a quantity and unit, a meal, a day and the time logged, with its computed nutrition. Optionally linked to the label scan that produced it.
- **Body Log**: dated weight and water entries.
- **Habit Pattern**: learned regularities (meal, time of day, weekday, frequency) used for suggestions and reminders.
- **Assistant Settings**: which assistant features the user has turned on. Whether on-device AI is available is read at runtime and not stored.
- **Import Record**: one import run (Svotao backup or YAZIO export), with counts of imported and skipped records and the reasons for skipping.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On a set of 50 clear Italian and European nutrition labels, at least 90% of nutrient values are extracted correctly with no user correction.
- **SC-002**: A user can log a packaged food by label scan in under 20 seconds, and a repeated meal from suggestions in under 5 seconds.
- **SC-003**: Once the app has 2 weeks of history, at least 50% of logged entries come from suggestions, copies, recurring meals or barcodes rather than typed searches or manual entry.
- **SC-004**: With network access turned off, 100% of features work, except looking up products that are not yet in the personal library.
- **SC-005**: *(Replaced by 002 SC-010.)* Network inspection over a full day of use shows only Open Food Facts and YAZIO lookups, and none of them carries data beyond a barcode, a search text or a product identifier.
- **SC-006**: Export followed by import on a clean install, and a device backup restored on a reset device, each restore 100% of records.
- **SC-007**: Barcode lookups of products in the personal library return a result in under 1 second; online lookups in under 3 seconds on a 4G/5G or Wi-Fi connection of at least 10 Mbit/s (90th percentile over 20 lookups).
- **SC-008**: Users complete onboarding and log their first food in under 3 minutes.
- **SC-009**: Online, at least 70% of barcodes of common products bought in Italy are found.

## Assumptions

- **Platform**: Svotao is a native app for iPhone, single user, with no Svotao account or backend. iPad and Apple Watch are out of scope for v1. The target device is the user's iPhone Air, and iOS 27 is the minimum version. That device supports on-device AI, so the assistant (Story 5) is available on it. The fallbacks for devices without on-device AI (FR-022) stay in place, for when Apple Intelligence is turned off.
- **Repository**: The app lives in this repository next to the existing Nx projects. The old `apps/svotao-client` (an Angular app not related to the P2P share product) is removed. Its deletion is already staged in git and only needs to be committed. `svotao-p2p-share-client` and `svotao-share-api` are not affected.
- **Inspiration**: "Inspired by YAZIO" means a similar feature set and flows only. Svotao uses its own name and look. *(Amended by 002 FR-012: YAZIO's food catalogue is used as a search source.)*
- **Data**: Nutrition data is stored per 100 g/100 ml, following the EU labelling format (EU Regulation 1169/2011). Energy is shown in kcal by default, with kJ shown when available.
- **No sync**: There is no Svotao cloud and no sync between devices. Backup relies on the device's standard backup (FR-029a); manual export and import (FR-028) remain for moving data or keeping a separate copy.
- **Not medical advice**: The app does not give medical advice. Calorie targets are general estimates, and minimum calorie floors are applied (e.g. no target below 1,200 kcal without an explicit override).
- **Claude**: Linking Claude as the assistant is out of scope for v1. A Claude subscription is not a supported way for a third-party app to call Claude, and the user chose not to pay per use. It could come back later as a user-supplied API key.
- **YAZIO data**: Only the user's own data, from a GDPR export they request from YAZIO, is imported. YAZIO's food catalogue is queried for search as described in 002 FR-012; no YAZIO account is used.
- **Health data**: The device's health data store stays on the device (or in the user's own encrypted backup), so exchanging data with it keeps the app local-first.
- **Out of scope for v1**: recognising meals from a photo of a plate, health data beyond weight, active energy and meal nutrition (e.g. water, workouts, sleep), micronutrients beyond the label fields in FR-006, and social or sharing features.
