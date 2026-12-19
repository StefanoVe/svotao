# Feature Specification: Claude meal assistant and one camera button

**Feature Branch**: `004-claude-meal-assistant` (no git branch is created; the spec directory is `specs/004-claude-meal-assistant`)

**Created**: 2026-12-18

**Status**: Draft

**Input**: User description: the feature brief `docs/svotao-ai-assistant-brief.md` (2026-12-18, decisions D1–D12). Original request, summarised from Italian: "Also for photos, not of the barcode or the table but of a plate or a box, anything generic, Claude should extract the information and search YAZIO or Open Food Facts. Only if it finds nothing, in both cases (text and photo), may it invent the values. Also unify all the inputs: no barcode button, table button and plate-photo button, but one camera button." Text requests ("aggiungimi una porzione di soffio alla granella di pistacchio") go to Claude through the user's own server instead of the on-device model, and Claude proposes a product ("I found this, is it OK?").

> **Relation to earlier specs**: This feature changes the Svotao app specified in `specs/001-svotao-ios-tracker/spec.md`, `specs/002-ui-simplify-food-search/spec.md` and `specs/003-diary-ui-redesign/spec.md`. Every requirement of those specs stays in force unless the list below says otherwise.
>
> **Amends 001**
> - **Removes** User Story 5 ("AI assistant on the device"), **FR-020** (on-device free-text logging and diary questions) and **FR-022** (on-device AI availability fallbacks and their explanation texts). The on-device assistant, with its "Registra" (free text) and "Chiedi" (diary questions) parts, is removed (D7). 001's edge cases about devices without on-device AI and about vague free-text descriptions, and the **Assistant Settings** entity, go with it.
> - **Brings back the Claude link** that 001 deferred (scope note: "Linking Claude is deferred: v1 uses only on-device models"; FR-023 – FR-026 removed; "Claude" assumption). The link is defined here by new requirements; the removed numbers FR-023 – FR-026 are not reused.
> - **Amends the "no backend" assumption** ("Platform") and **FR-027**: besides Open Food Facts and YAZIO, the app may now talk to one more party, the user's own server (the "bridge"), and from there to Anthropic (Claude). This happens only after the user opts in, and only with the data listed in FR-030 – FR-033. There is still no Svotao account, no Svotao cloud and no analytics.
> - **Amends the clarification** "Without Claude, what should a photo of a plate do in v1? → Nothing" and the "Out of scope for v1: recognising meals from a photo of a plate" assumption: with the assistant on, a generic photo is described by Claude (User Story 3).
> - **Keeps FR-021**: every assistant proposal is editable and never saved without the user's confirmation; this feature applies it to Claude.
> - **Redefines the estimate marker**: the meaning of "estimate" on diary entries is replaced by the model in FR-016 – FR-018 and FR-034 – FR-039 (D3).
>
> **Amends 002**
> - **FR-022**: the barcode-scan, label-scan and describe-meal actions next to the search field are replaced. The leading group of the add screen's bottom bar holds only meal selection, **message** and **camera** (FR-001). Manual entry and recipes stay where 002 put them.
> - **FR-013**: in its list of symbol actions, "scan barcode, scan label, describe meal" become "message" and "camera".
> - **FR-021** (last sentence): scans started from shortcuts or intents now open the unified camera (FR-022 of this spec).
> - **FR-031**: the "assistant" screen leaves the screen inventory; the unified camera replaces "barcode scan" and "label scan" as entry screens (the barcode not-found and label review screens stay).
> - **"Unchanged from 001" assumption**: "assistant behaviour" no longer applies; the assistant is the one defined here.
> - **Add screen, replace mode**: the add screen gains a replace mode, opened from the diary entry editor (FR-045). In it, choosing a result replaces the entry's food instead of logging a new entry, and neither Claude mode nor the camera is offered.
> - **Reused without behaviour change**: merged search, ranking and deduplication (FR-001 – FR-012c), the barcode lookup and its merge rules (FR-012d), the privacy rule for online sources (FR-010), and the logging screen (FR-025, FR-026). The assistant uses them as they are.
>
> **Relation to 003**
> - **Reuses 003's visual language** (cards, the system blue, system symbols, the app's shared components) for the proposal, alternatives, estimate, multi-food recap and logged recap cards. No 003 requirement is amended and no 003 screen is restyled.
> - 003 FR-020 keeps "the estimate marker on AI-estimated entries"; what counts as an estimate is now defined by FR-034 – FR-039 of this spec, so the marker finally shows meaningful information.

## Clarifications

### Session 2026-12-18

- Q: Should the server address field in settings start empty, or come pre-filled with the user's bridge address? → A: Empty, with a generic `https://…` placeholder; the user enters the real address once. The real bridge address never appears in the public source code or in builds.
- Q: When Claude proposes two or more foods, how are they confirmed and when does the recap appear? → A: The multi-food recap appears before confirmation, listing every proposed food; a single OK on it approves and logs all of them. There are no per-food OK buttons and no "OK a tutti".
- Q: If the request names a day ("ieri a cena…"), which day are the entries logged on? → A: The day stated in the request; the card shows it and the user can change it before OK. With no day stated, the day open in the Diary is used.
- Q: How does the user send text to Claude, and does the keyboard's send key send it? → A: Asking Claude is a dedicated mode, "Chiedi a Claude", entered with the message action. Normal search only searches the library, YAZIO and Open Food Facts and never sends anything to Claude. In Claude mode the field's text goes only to Claude, and the keyboard's send key sends it.
- Q: If an estimated food with the same name is already in the personal library, does a new estimate create a second food or update it? → A: It updates that estimated food's values; diary entries already logged keep their own values, and foods from the databases or made by the user are never touched.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Log foods by sending a sentence to Claude (Priority: P1)

The user opens the add screen as today (the add bubble in the tab bar or a meal's "+"). The search field is focused and normal search works as today: it only searches the library, YAZIO and Open Food Facts and never involves Claude. The user taps **message**, which switches the add screen to the dedicated **"Chiedi a Claude"** mode: the field shows a Claude prompt, no search results appear while typing, and any text already typed is kept. The user types "una porzione di soffio alla granella di pistacchio" and sends it with the keyboard's send key ("Invia"). A thinking state shows what is happening ("Capisco la richiesta…", "Cerco su YAZIO e Open Food Facts…", "Scelgo il prodotto…") with **Annulla**. Claude works out what the user ate, as one or several foods (D5). For each food the app searches the personal library, YAZIO and Open Food Facts, and a real product is chosen. For one food, a proposal card replaces the result list: name, brand, source (Libreria, YAZIO or OFF), portion, kcal, protein, carbohydrates and fat, with **OK** and **No**. For two or more foods, the **multi-food recap** appears before anything is logged: one row per food with the same details, each row with its own **No** and portion editing, and the total kcal; one **OK** logs all of them. After OK, a **logged recap** card shows what was logged and how many kcal are left for the day, with **Fatto**, **Annulla** (undo) and **Aggiungi altro**.

**Why this priority**: This is the core of the request: logging by describing a meal, with nutrition values taken from real products and not invented.

**Independent Test**: With the assistant turned on and a stubbed bridge, send 10 one-food and 5 two-food sentences. Check that each card's values equal the chosen candidate's values, count taps from the Diary, and check that OK, the multi-food recap, the logged recap and undo behave as described.

**Acceptance Scenarios**:

1. **Given** the assistant is on and the library, YAZIO or Open Food Facts has a matching product, **When** the user sends "una porzione di soffio alla granella di pistacchio", **Then** one proposal card appears whose nutrition values equal that product's values, with its source shown.
2. **Given** a proposal card, **When** the user taps OK, **Then** the entry is saved in the meal shown on the card and the logged recap appears, in at most 4 taps from the Diary, not counting typing (add bubble, message, Invia, OK).
3. **Given** Claude splits the request into two foods, **When** the proposals are ready, **Then** one multi-food recap lists both foods, with nothing logged yet, and a single OK; tapping OK logs both with one tap. There is no per-food OK.
4. **Given** a proposal card, **When** the user taps its portion, **Then** an inline editor lets them change the quantity before OK, and the card's kcal and macros update; changing the quantity is never required.
5. **Given** the logged recap is shown, **When** the user taps Annulla, **Then** the logged entries are removed and Claude mode returns with the original request text; **When** the user taps Aggiungi altro, **Then** Claude mode returns with an empty field; **When** the user taps Fatto, **Then** the add screen closes and the Diary shows the new entries.
6. **Given** the thinking state, **When** the user taps Annulla, **Then** the request stops within 1 second, no entry is saved, and Claude mode is shown again with the typed text.
7. **Given** Claude mode with an empty field, **When** the user taps the keyboard's send key, **Then** nothing is sent.
8. **Given** normal search, **When** the user types and presses the keyboard's send key, **Then** nothing is sent to Claude; only the library, YAZIO and Open Food Facts are searched.
9. **Given** Claude mode, **When** the user taps message again or the mode's close control, **Then** normal search returns with the typed text and its results.

---

### User Story 2 - Turn the assistant on, and keep the app working when it is off or failing (Priority: P1)

In settings, a section "Assistente Claude" lets the user turn the assistant on (it is off by default), enter the address of their own server and its password, and check the connection with **Verifica**. A short privacy text explains what is sent. When the assistant is off or not configured, the add screen hides the message action, and everything else works as today, on the device. When the assistant is on but the server is down, slow or rejects the password, one short inline note explains it, Claude mode and the typed text stay, "Cerca a mano" leads back to normal search, and nothing blocks the user.

**Why this priority**: The assistant cannot be used without this setup, and the app must stay fully usable, local-first, without it. It also carries the privacy guarantees.

**Independent Test**: With the setting off, use search, barcode and label scanning while recording all network traffic to the bridge address: no request must reach it and the message action must be hidden. Then turn it on with a stubbed bridge that answers normally, rejects the password, times out, or reports a failure, and check each message and that Claude mode and the typed text stay.

**Acceptance Scenarios**:

1. **Given** a fresh install, **When** the user opens the add screen, **Then** the bottom bar's leading group shows only the meal menu and the camera, and no request is ever sent to any bridge.
2. **Given** the settings section, **When** the user enters an address that does not start with `https://`, **Then** it is rejected with a message next to the field.
3. **Given** a valid address and password, **When** the user taps Verifica, **Then** the app reports whether the server is reachable and the password is accepted.
4. **Given** the assistant is on and the server rejects the password, **When** the user sends a request, **Then** an inline note says "Password del bridge non valida", and Claude mode stays with the typed text.
5. **Given** the assistant is on and the server does not answer in time, **When** the user sends a request, **Then** an inline note says "Assistente non raggiungibile" within the time limit of FR-027, with Riprova and Cerca a mano.
6. **Given** the server answers but reports a failure, or its answer cannot be understood even after one automatic retry, **When** the request ends, **Then** it is shown as an error ("Assistente non riuscito"), never as "nothing found".
7. **Given** the password was saved, **When** the user exports their data or reads the app's settings storage or logs, **Then** the password appears nowhere.

---

### User Story 3 - One camera button that understands what it sees (Priority: P1)

The bottom bar has one **camera** action instead of separate barcode, label and describe actions. It opens a live camera with a shutter and a photo-library import. A barcode is recognised in the live view with no shutter tap and goes to the existing barcode lookup, which shows a proposal card for the product. A photo of a nutrition table goes to the existing on-device label reading and review. Any other photo (a plate, a box, a package) goes to Claude when the assistant is on: Claude describes the food (product or dish, brand if readable, estimated portion, one or several foods), and the same proposal loop as in User Story 1 follows. The barcode and table routes work offline and without the assistant.

**Why this priority**: Unifying the inputs was explicitly requested, and the photo route is the second way of logging through Claude.

**Independent Test**: Use fixture images and live framing: a barcode, a nutrition table and a plate. Check that each reaches the right route, with the assistant on and off, online and offline, and count taps from the Diary.

**Acceptance Scenarios**:

1. **Given** the camera is open, **When** a known barcode is framed, **Then** the product's proposal card appears without a shutter tap, and OK logs it in 3 taps from the Diary (add bubble, camera, OK).
2. **Given** a barcode not found by the barcode lookup, **When** the lookup ends, **Then** the label scan is offered as today, and, when the assistant is on, also "Chiedi a Claude" with a photo.
3. **Given** a photo of a nutrition table, **When** the shutter is tapped, **Then** the existing label review opens, unchanged, also offline and with the assistant off.
4. **Given** the assistant is on, **When** the user photographs a plate and taps the shutter, **Then** proposal cards appear for the foods Claude recognises, and accepting one logs it in 4 taps from the Diary (add bubble, camera, shutter, OK).
5. **Given** the assistant is off or not configured, **When** the user photographs something that is neither a barcode nor a table, **Then** the app says "Non riconosciuto: inquadra il codice a barre o la tabella" and offers manual search, and nothing is sent anywhere.
6. **Given** a photo sent to Claude that Claude reports as a barcode or a nutrition table, **When** its answer arrives, **Then** the app switches to the barcode or label route.
7. **Given** a photo was sent to Claude, **When** the request ends (accepted, rejected, cancelled or failed), **Then** the photo is not kept anywhere on the device or in the app's data.
8. **Given** the add screen, **When** the user looks at the bottom bar, **Then** there are no separate barcode, label or describe actions.

---

### User Story 4 - Say no and pick another product (Priority: P2)

When a proposed product is wrong, **No** turns its card into 3 to 5 alternatives for that food, from all sources, each with its source. Tapping one confirms it. The card also offers **Cerca ancora** (another round, optionally refined with a short text), **Stima comunque** (User Story 5) and **Cerca a mano** (back to the normal result list with that food's search text in the field). In the multi-food recap, No works on one row the same way, and that row can also be removed with **Rimuovi** so OK does not log it. Rejected products never come back, and the other rows keep their state.

**Why this priority**: Picking the right product on the first try will not always work. Without a quick correction path the user would fall back to manual search every time.

**Independent Test**: With a stubbed bridge and sources holding several similar products, reject proposals, refine with text, and pick alternatives. Check that rejected products never reappear and that other rows of a multi-food recap are unaffected.

**Acceptance Scenarios**:

1. **Given** a proposal card and sources with at least 3 other matches, **When** the user taps No, **Then** at least 3 alternatives appear with their sources, and tapping one logs it (2 taps more than the happy path).
2. **Given** alternatives are shown, **When** the user taps Cerca ancora with or without a refining text, **Then** a new set of candidates appears, containing none of the products already rejected.
3. **Given** alternatives are shown, **When** the user taps Cerca a mano, **Then** the normal result list returns with that food's search text in the field.
4. **Given** a multi-food recap with two foods, **When** the user picks an alternative for one row, **Then** that row shows the chosen product, nothing is logged yet, and the other row keeps its proposal and state; **When** the user removes a row with Rimuovi and taps OK, **Then** only the remaining foods are logged.

---

### User Story 5 - Estimates only when needed, and always marked (Priority: P2)

Claude provides estimated nutrition values only when the library, YAZIO and Open Food Facts all answered and none had a usable match, or when the user explicitly asks with **Stima comunque**, which is available on every proposal and alternatives card, even when products were found (D4). An estimate card shows the **Stima** badge and, when nothing was found, the line "Non trovato su YAZIO né Open Food Facts: valori stimati". If a source failed instead of answering empty, no estimate is made automatically. A confirmed estimate is saved as a food in the personal library with the badge (D10), so it shows up in future searches, and the diary entry is marked as estimated. The mark survives edits to quantity, meal or day, and disappears only when the user replaces the values with "Modifica valori" or switches the entry to a food whose values did not come from Claude. The old, broken estimate marker is replaced from scratch, and existing data is migrated (D3).

**Why this priority**: Without this, "never invent" cannot be trusted, and today's estimate marker shows nothing meaningful. It depends on the request loop of User Stories 1 and 3.

**Independent Test**: With a stubbed bridge and sources that answer empty, fail, or have matches, check when estimates are made, that the badge appears on the card, the multi-food recap, the logged recap, the diary row and the food detail, and that it survives or clears on the right edits. Migrate a store and import an old backup holding the old marker, and check the result.

**Acceptance Scenarios**:

1. **Given** every source answers with no usable candidate for a food, **When** the request completes, **Then** the card shows estimated values with the Stima badge and the "Non trovato…" line.
2. **Given** a source failed (offline, timeout or rate limit) for a food, **When** the request completes, **Then** no estimate is made, and the card shows the error with Riprova and Stima comunque.
3. **Given** a card with a found product, **When** the user taps Stima comunque and then OK, **Then** the entry is saved as an estimate and shown with the badge (2 taps more than the happy path).
4. **Given** a confirmed estimate, **When** the user later searches for it, **Then** it appears in the personal library results with the Stima badge.
5. **Given** an estimated entry, **When** the user changes its quantity, meal or day, **Then** the badge stays; **When** the user replaces its values through "Modifica valori" or switches the entry to any food whose values did not come from Claude (database, label or manual), **Then** the badge goes.
6. **Given** entries marked as estimates by the old app (the defaulted-quantity marker), **When** the app is updated or an old backup is imported, **Then** those entries show no badge.

---

### Edge Cases

- The request names a meal ("a pranzo…") different from the one the add screen was opened for: the card shows the meal from the request, and the user can change it before OK.
- The request names a day ("ieri a cena…"): the entries go on that day, the card shows it, and the user can change it before OK. The logged recap's "kcal left" refers to the day the entries were logged on. When a multi-food request names different days for different foods, each row shows its own day.
- Claude assumes a portion the user did not state: the card shows that portion and the user can change it; an assumed portion alone does not make the entry an estimate.
- The same food appears in the library and online: the library version wins, as in 002 FR-004.
- Open Food Facts' search budget (about 10 searches a minute) is shared with manual search: the assistant prefers the library and YAZIO, and queries Open Food Facts only when they do not give a confident match (research R4, R5). If Open Food Facts is rate-limited, that counts as a failed source, not an empty answer.
- YAZIO is turned off in settings: the assistant searches only the library and Open Food Facts, and the "nothing found" line names only the sources that were asked.
- The user sends a second request while one is running: only one assistant request runs at a time; the message action is unavailable until the current one ends or is cancelled.
- Several rounds (No, Cerca ancora, Stima comunque) use up the 60 seconds of active work: the request ends with "Assistente non raggiungibile", nothing is saved, and Riprova and Cerca a mano are offered.
- A request contains no food at all ("ciao"): the app shows an inline note that no food was recognised and keeps the typed text.
- A photo comes from the photo library with location data: the location and camera data are removed before it is sent.
- The device is offline with the assistant on: sending in Claude mode reports "Assistente non raggiungibile" immediately; barcode and label routes still work.
- The bridge address is changed while a request is running: the running request is cancelled.
- An old backup contains the removed assistant settings: they are ignored without error and everything else imports.
- An old diary entry created by the removed free-text assistant: it stays readable and editable.
- The user estimates a food already estimated before (same name): the existing estimated food in the library is updated, past diary entries keep their values, and the library holds only one "Stima" food with that name.
- The user leaves the add screen during a request: the request is cancelled and nothing is saved.

## Requirements *(mandatory)*

### Functional Requirements

**Add screen and entry points**
- **FR-001**: The add screen MUST stay the one that exists today, opened by the tab-bar add bubble and by each meal's "+" (D2). There MUST be no separate assistant screen. The leading group of its bottom bar MUST hold only, in this order: meal selection, **message** and **camera**. The search field, the "more" menu (manual entry, recipes) and the merged search behaviour stay as 002 defines them.
- **FR-002**: When the assistant is off or not configured, the message action MUST be hidden (D11).
- **FR-003**: Asking Claude MUST be a dedicated mode, **"Chiedi a Claude"**, separate from normal search. The message action MUST switch the add screen into Claude mode, keeping any text already typed; tapping it again, or the mode's close control, MUST return to normal search with the text. Normal search MUST only search the library, YAZIO and Open Food Facts and MUST NEVER send anything to Claude, whatever key or action the user presses. In Claude mode the field MUST show a prompt that makes the mode evident (for example "Chiedi a Claude…"), MUST NOT show or run search results while typing, and the keyboard's send key, labelled "Invia", MUST send the text to Claude; sending MUST be impossible with an empty field. The happy path MUST NOT need a tap only to dismiss the keyboard.
- **FR-004**: While an assistant request is active, its cards (thinking, proposal, alternatives, estimate, error, multi-food recap, logged recap) MUST be shown in place of the result list. "Cerca a mano" MUST leave Claude mode and return to normal search with the relevant text in the field. Annulla on the thinking state, dismissing an error and Aggiungi altro MUST return to Claude mode (Aggiungi altro with an empty field). The logged recap's Annulla MUST remove the entries just logged and return to Claude mode with the original request text.

**Request loop (text and photo)**
- **FR-005**: For each request, Claude MUST decide whether it describes one food or several (D5), and for each food produce what to search for, the quantity and unit, and, when stated, the meal and the day (for example "ieri", "lunedì").
- **FR-006**: For each food, the app MUST search the personal library, YAZIO (when enabled) and Open Food Facts with the same sources, deduplication and ranking as 002, and MUST choose a candidate either by its own ranking when the best match is unambiguous (research R4, R5) or by asking Claude to choose among at most 10 candidates per food.
- **FR-007**: When a food has at least one usable candidate, the values shown and saved MUST be exactly those of the chosen candidate (scaled to the portion). Claude MUST NOT provide nutrition values for it unless the user asks for an estimate (FR-016).
- **FR-008**: Each food MUST be shown as one proposal card with name, brand, source (Libreria, YAZIO or OFF), portion with grams, kcal, protein, carbohydrates and fat, and OK and No actions. With two or more foods, the foods MUST instead be shown together, before anything is logged, in one **multi-food recap**: one row per food with the same details, its own No (alternatives, FR-014) and Rimuovi, tappable portion (FR-009), and the total kcal. One OK on the multi-food recap MUST log every remaining row; there MUST be no per-food OK. While a row shows alternatives, the multi-food recap's OK MUST be unavailable until that row has a chosen product or is removed.
- **FR-009**: Tapping the portion on a card MUST open an inline quantity editor; the card's values MUST update live. Changing the quantity MUST NOT be required. The meal on the card MUST default to the meal named in the request, otherwise the meal selected on the add screen, and MUST be changeable before OK. The day MUST default to the day named in the request, otherwise the day open in the Diary; a day other than the one open in the Diary MUST be shown on the card, and the day MUST be changeable before OK. A named day in the future MUST NOT be used; the day open in the Diary is used instead.
- **FR-010**: Nothing MUST be saved without the user tapping OK or, for a single food, an alternative (001 FR-021). In a multi-food recap, picking an alternative only replaces that row's product; the foods are saved only by OK.
- **FR-011**: While a request is in progress, a thinking state MUST show the current stage in words ("Capisco la richiesta…", "Cerco su YAZIO e Open Food Facts…", "Scelgo il prodotto…") and an Annulla action that stops the request within 1 second and saves nothing.
- **FR-012**: After OK, the entries MUST already be saved, and a logged recap card MUST show, for each logged food: name, meal, portion with grams, kcal, macros, and source or the Stima badge; and the kcal left for the day the entries were logged on. The logged recap MUST offer **Fatto** (closes the add screen), **Annulla** (removes the entries just logged and returns to Claude mode with the original request text) and **Aggiungi altro** (back to Claude mode with an empty field). The logged recap MUST NOT add a required tap.
- **FR-013**: New entries logged through the assistant MUST record that they came from the assistant. Entries created by the removed free-text assistant MUST stay readable and editable.

**Rejection and alternatives**
- **FR-014**: "No" on a card MUST turn it into 3 to 5 alternatives for that food, from all sources, each with its source, whenever the sources have that many; tapping one MUST log it. The card MUST also offer "Cerca ancora" (a new round, optionally refined by a short text), "Stima comunque" and "Cerca a mano" (the normal result list with that food's search text in the field).
- **FR-015**: Candidates the user rejected MUST NOT be proposed again within the same request. Resolving or removing one row of a multi-food recap MUST NOT change the state of the other rows.

**Estimates**
- **FR-016**: A **Stima comunque** action MUST be available on every proposal and alternatives card, even when candidates were found (D4). It MUST produce estimated values for that food; for a food that came from a photo, the estimate MUST be based on Claude's description of the photo, not on the photo itself.
- **FR-017**: An estimate MUST be made automatically only when every source asked for that food answered and none returned a usable candidate. When any source failed (offline, timeout, rate limit), no automatic estimate MUST be made, and the card MUST show the error with Riprova and Stima comunque.
- **FR-018**: An estimate card MUST show the Stima badge and, when made automatically, the line "Non trovato su YAZIO né Open Food Facts: valori stimati" (naming only the sources that were asked).

**Camera**
- **FR-019**: One camera action MUST replace the separate barcode, label and describe actions. It MUST open a live camera with a shutter and an import from the photo library.
- **FR-020**: Routing MUST be decided on the device, without any AI model and without a network: a barcode recognised in the live view MUST go to the existing barcode lookup (002 FR-012d) with no shutter tap and show a proposal card; a shutter photo or imported photo that reads as a nutrition table MUST go to the existing label reading and review (001 FR-006 – FR-009), unchanged; anything else MUST go to Claude when the assistant is on.
- **FR-021**: The barcode and table routes MUST work offline and with the assistant off. With the assistant off or not configured, a photo that is neither MUST show "Non riconosciuto: inquadra il codice a barre o la tabella" and offer manual search, and MUST NOT be sent anywhere. When a barcode is not found, the label scan MUST be offered as today and, with the assistant on, "Chiedi a Claude" with a photo. When Claude reports that a photo shows a barcode or a nutrition table, the app MUST switch to that route.
- **FR-022**: Shortcuts and intents that open a barcode or label scan today MUST open the unified camera.

**Settings, availability and errors**
- **FR-023**: Settings MUST have an "Assistente Claude" section with: an on/off switch, **off by default**; the address of the user's server, **empty by default** with a generic `https://…` placeholder; its password; a "Verifica" action that reports whether the server is reachable and accepts the password; and the privacy text "Il testo e le foto delle richieste vengono inviati al tuo server e da lì ad Anthropic (Claude). Le foto non vengono salvate."
- **FR-024**: Only addresses that start with `https://` MUST be accepted (D1); any other address MUST be rejected next to the field. The app MUST NOT talk to the bridge over an unencrypted connection.
- **FR-025**: The password MUST be stored only in the device's secure credential storage. It MUST NOT appear in the app's ordinary settings storage, in data exports, in logs, in the interface after entry (beyond a masked field) or in UI test fixtures.
- **FR-026**: The assistant switch, address and password MUST NOT be part of the data export, and importing a backup MUST NOT turn the assistant on.
- **FR-027**: Only one assistant request MUST run at a time. Each call to the bridge MUST time out after 20 seconds for text and 30 seconds for a photo, and a whole request, across all its rounds, MUST be limited to 60 seconds of active work (bridge calls and searches); the time a card waits for the user (reading, editing, choosing) is not counted and pauses the limit. A timeout MUST NOT be retried automatically; the user retries with Riprova.
- **FR-028**: Errors MUST be shown as one non-blocking inline note, never a blocking alert: a rejected password as "Password del bridge non valida"; a timeout or unreachable server as "Assistente non raggiungibile"; a failure reported by the server, a server error, or an answer that is still not in the expected form after one automatic retry as "Assistente non riuscito". A failure MUST NOT be treated as an empty result. In every case Claude mode and the typed text MUST stay, Riprova and Cerca a mano MUST be offered, and the note MUST have a dismiss control ("Chiudi") that returns to Claude mode with the typed text.
- **FR-029**: With the assistant off, not configured or failing, every other feature (search, barcode, label scan, manual entry, recipes, logging) MUST work exactly as before.

**Privacy: what leaves the device**
- **FR-030**: No data MUST be sent to the bridge until the user has turned the assistant on and configured it. With the assistant off, no request of any kind MUST reach the bridge.
- **FR-031**: With the assistant on, only these MUST be sent, only to the address the user configured, and from there to Anthropic (Claude): the request text the user sent; the photo, only for the "anything else" camera route; Claude's own description of that photo in later rounds; and the candidate lists for the foods of the request (names, brands, nutrition values, source identifiers) with the identifiers of rejected candidates. The profile, weight, targets, diary history, other entries and health data MUST NEVER be sent.
- **FR-032**: Before sending, a photo MUST be reduced to at most 1280 pixels on its long side and at most 1 MB, and stripped of location, camera and other metadata. At most one photo MUST be sent per request, and only in its first round. The photo MUST be held only in memory for the request and discarded when the request ends, whatever the outcome (D6).
- **FR-033**: YAZIO and Open Food Facts MUST be called only from the device, with the same data as today (002 FR-010): search text or barcode, country and language, and fixed constants.

**Estimate model (replaces the old marker, D3)**
- **FR-034**: "Estimate" MUST mean only: nutrition values that come from Claude, not from a database, a label or the user. A defaulted or assumed quantity MUST NOT make an entry an estimate.
- **FR-035**: A confirmed estimate MUST be saved as a food in the personal library marked as an AI estimate (D10), and MUST appear in later searches and on its detail screen with the Stima badge. When the library already holds an AI-estimate food with the same name (ignoring case and surrounding spaces), confirming a new estimate MUST update that food's values instead of creating a second one. Diary entries already logged from it MUST keep the values they were logged with. Foods from a database, from a label or made by the user MUST NEVER be updated or merged by an estimate.
- **FR-036**: A diary entry created from an AI-estimate food MUST be marked as estimated. The mark MUST survive changes to quantity, unit, meal or day, and MUST be cleared only when the user replaces the values with "Modifica valori" or switches the entry to any food whose values did not come from Claude (a food from a database, from a label or made by hand); both actions are defined in FR-045.
- **FR-037**: The Stima badge MUST be one shared design element, shown on proposal and estimate cards, the multi-food recap, the logged recap, diary entry rows, library and search result rows, the food detail and the entry edit screen. It MUST combine a symbol with a text or accessibility label ("Stima") and MUST NOT rely on colour alone.
- **FR-038**: On update, existing entries carrying the old estimate marker MUST become not estimated (they came only from the old defaulted quantity on foods with real values), and entries whose food is an AI estimate MUST become estimated.
- **FR-039**: Data export MUST include the new estimate mark. Importing an old backup MUST map the old marker the same way as FR-038. Old backups MUST keep importing, and a backup exported after this feature MUST round-trip with no loss.

**Removal of the on-device assistant (D7)**
- **FR-040**: The on-device assistant MUST be removed entirely: free-text logging ("Registra"), diary questions ("Chiedi"), its availability checks and explanations, and its settings. No feature MUST depend on on-device AI models any more.
- **FR-041**: Data export MUST no longer write the removed assistant settings. Importing an old backup that contains them MUST ignore them without error and import everything else. Existing stores MUST open after the update without data loss.

**Look, accessibility and language**
- **FR-042**: Proposal, alternatives, estimate, error, multi-food recap and logged recap cards MUST use 003's Diary visual language (cards, the system blue, system symbols, the app's shared components), with glass only on floating controls (002 FR-034).
- **FR-043**: Every new screen state MUST support Dynamic Type up to the largest accessibility size without clipped numbers, Reduce Motion, light and dark appearance, and tap targets of at least 44 × 44 points. Source and Stima badges, the message and camera actions and every symbol-only control MUST have a screen-reader label.
- **FR-044**: Every new string MUST be available in Italian and English and follow the device language (002 FR-037).

**Entry editor**
- **FR-045**: For a diary entry that has a food, the entry editor MUST offer two new actions. **"Modifica valori"** MUST let the user replace the entry's nutrition values by hand. **"Sostituisci alimento"** MUST switch the entry to another food, chosen through the add screen in a **replace mode**: choosing a result replaces the entry's food instead of logging a new entry, and that mode MUST NOT offer Claude mode or the camera. The effect of both actions on the estimate mark is defined in FR-036.

### Key Entities *(include if feature involves data)*

- **Assistant Request**: one message or photo sent by the user, with its stage, its foods, the rounds made so far and the time used against the limit. It lives only while the request is active; its photo is never stored.
- **Requested Food**: one food Claude found in a request: what to search for, quantity and unit, optional meal, optional day, an optional description (for photos), its candidates, the rejected candidates and its state (proposed, alternatives, estimate, error, removed, logged).
- **Candidate**: a product from the personal library, YAZIO or Open Food Facts, as returned by the existing search or barcode lookup, with its source and nutrition values.
- **Estimate**: nutrition values per 100 g or per 100 ml and a portion provided by Claude for a food, when nothing was found or the user asked.
- **Food** (from 001 and 002): a food whose source is "AI estimate" is saved to the personal library like any other food and carries the Stima badge.
- **Diary Entry** (from 001): gains an explicit estimated mark with the rules of FR-036, and an origin that records entries logged through the assistant. The old "quantity defaulted" meaning is gone.
- **Assistant Configuration**: on/off switch (off by default), server address (HTTPS only) and password (secure storage only). Not part of the data export. Replaces 001's **Assistant Settings**, which is removed.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Logging one food from a sentence takes at most 4 taps from the Diary, not counting typing (add bubble, message, Invia, OK); logging several foods from one sentence also takes at most 4 (one OK on the multi-food recap). Across a recorded session of normal search, 0 requests reach the bridge, even with the assistant on.
- **SC-002**: Logging a food from a generic photo takes at most 4 taps from the Diary (add bubble, camera, shutter, OK); logging by barcode takes at most 3 (add bubble, camera, OK).
- **SC-003**: Rejecting a proposal and picking an alternative adds at most 2 taps; "Stima comunque" followed by OK adds at most 2 taps.
- **SC-004**: Across 20 test requests whose foods exist in the library, YAZIO or Open Food Facts, 100% of logged nutrition values equal the chosen product's values, and none is marked as an estimate.
- **SC-005**: Across test requests where every source answers empty, 100% end in an estimate with the Stima badge; where any source failed, 0% end in an automatic estimate.
- **SC-006**: With a reachable server, at least 90% of 20 text requests show proposal cards within 10 seconds of sending, and at least 90% of 10 photo requests within 15 seconds of the shutter.
- **SC-007**: With the assistant off (the default), a recorded session of searching, scanning and logging shows 0 requests to the bridge, and the message action is never visible.
- **SC-008**: Every failure case (wrong password, server down, timeout, failure reported by the server, unreadable answer) shows its inline note within the time limit of FR-027, and in 100% of cases Claude mode and the typed text are still there.
- **SC-009**: Annulla during the thinking state stops the request within 1 second, with 0 entries saved.
- **SC-010**: 100% of photos received by a recording stub carry no location or camera metadata and are at most 1 MB and 1280 pixels on the long side, and after the request no copy of the photo exists in the app's storage.
- **SC-011**: The password is found 0 times in the app's ordinary settings storage, data exports and logs.
- **SC-012**: After the update, 100% of entries that carried the old estimate marker show no badge; 100% of entries from AI-estimate foods show it, before and after edits to quantity, meal or day.
- **SC-013**: 100% of backup files from earlier versions (including ones with the removed assistant settings and the old estimate marker) import without error, and a new export round-trips with no loss.
- **SC-014**: The add screen's bottom bar shows exactly meal, message and camera (or meal and camera with the assistant off), and the app contains no on-device assistant screen or setting.
- **SC-015**: Routing fixtures go to the right route in 100% of cases: barcode to the barcode lookup, nutrition table to the label review, plate to Claude.

## Assumptions

- **The bridge**: the user runs their own server on their own VPS that forwards requests to Claude Code on the user's own Claude subscription. Svotao uses it as it is; changing the server is out of scope. It accepts a text prompt with optional instructions and one or more images, authenticates with a password, and answers with text. It may report a Claude-side failure inside an otherwise successful answer, which the app treats as an error (FR-028). It has no structured-output option, so the app asks for a fixed answer shape in its instructions and validates every answer itself. Its observed contract and measured limits are recorded in the brief (section 7) and its own published description is the reference for the plan.
- **No default address**: the server address in settings starts empty, because the repository and its builds are public. The user's real bridge address MUST NOT appear in the source code, project files, builds or UI test fixtures; live tests read it from local, uncommitted configuration.
- **Personal use only**: one user, one bridge, no shared or multi-user server. Calling Anthropic directly or storing an Anthropic key in the app is out of scope.
- **Who searches**: the app, not Claude, queries the library, YAZIO and Open Food Facts (brief option A). This keeps 002's privacy rule unchanged, reuses the tested search and barcode lookup, and guarantees by construction that found values are never invented. Each bridge call is self-contained: the app sends what each round needs instead of relying on a server-side conversation.
- **Models** (D9): a lighter Claude model (Haiku) interprets text requests, chooses among candidates and estimates foods from text; a more capable one (Sonnet) describes generic photos and estimates foods that came from a photo, working from the description. The plan may change the model for estimates but not this text/photo split.
- **Latency**: measured round trips to the bridge were about 2–3 seconds, so a request of 2–3 rounds plus searches takes about 4–8 seconds. SC-006's targets and FR-027's time limits (about 10 times the measured time) are derived from those measurements.
- **Label review**: the label reading and review screen is kept as it is; the user did not ask to change it.
- **Cost**: the user's subscription pays for Claude; the app shows no cost.
- **Out of scope**: chat and diary questions (D7), changing merged-search ranking, barcode merge rules or label parsing, changes to the bridge server, and the bridge's publicly readable description pages (D12, left as they are).
- **Constitution**: `.specify/memory/constitution.md` is still the unfilled template, so there are no ratified principles to check. The project rules in `CLAUDE.md` (local-first, no code comments, lean UI tests) apply.
- **Choices left to the plan**: the shape of a one-shot search built on the existing sources, the label-detection thresholds, the name of the new estimate field, whether the scanner shortcut keeps its mode parameter, how sending from the keyboard is wired, and whether to stream the stage labels.
