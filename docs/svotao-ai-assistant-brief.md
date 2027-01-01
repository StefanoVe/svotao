# Feature brief: Claude meal assistant and one camera button (Svotao iOS)

**Status**: Brief, input for `/speckit-specify`. Not a spec. Nothing under `specs/` is changed by it.
**Created**: 2026-12-18 · **Revised**: 2026-12-18 (all open questions answered; bridge contract and limits probed live)
**Original request (Italian, summarised)**: "Also for photos, not of the barcode or the table but of a plate or a box, anything generic, Claude should extract the information and search YAZIO or Open Food Facts. Only if it finds nothing, in both cases (text and photo), may it invent the values. Also unify all the inputs: no barcode button, table button and plate-photo button, but one camera button. Depending on what is framed, the local assistant or a deterministic script decides whether to handle it on the iPhone or offload it to Claude." Earlier in the same conversation: text requests ("aggiungimi una porzione di soffio alla granella di pistacchio") go to Claude through the user's VPS bridge instead of the on-device model, and Claude proposes a product ("I found this, is it OK?").

> **Relation to 001/002/003**: This feature brings back the Claude link that 001 deferred ("Linking Claude is deferred: v1 uses only on-device models"; FR-023 – FR-026 removed). It **removes** 001's on-device assistant (FR-020, FR-022 and Story 5: free-text logging and diary questions). It amends 001's "no backend" assumption: the bridge is the user's own server, used only after opt-in. It changes `AddFoodSheet`'s bottom bar, which spec 002 owns, and reuses 002's merged search, barcode lookup and logging screen without changing their behaviour. It reuses 003's Diary visual language. The specify step must record these amendments.

## User decisions (2026-12-18)

| # | Decision |
|---|---|
| D1 | The bridge is used over **HTTPS only**. No ATS exception. |
| D2 | **Keep the current add screen** (`AddFoodSheet`, opened by the tab-bar add bubble and the meal "+"). The leading group of its bottom bar holds **only** meal selection, **message** (text request to Claude) and **camera** (unified). There is no separate assistant screen. |
| D3 | The current `isEstimate` handling does not work. Estimates are **redesigned from scratch**: a clean model, a badge, and migration of existing data. |
| D4 | Add a **"Stima comunque"** action, available even when candidates were found. |
| D5 | **Claude decides** whether a request is one food or several. The flow supports several items per request, each confirmed on its own or all at once. |
| D6 | **The photo is not kept** after the request. |
| D7 | **"Chiedi" (diary questions) is no longer needed.** The whole on-device assistant goes, together with "Registra". |
| D8 | The bridge may be queried, with the password from the repo's `.env` (`BRIDGE_PASSWORD`). The contract in section 7 is the one observed. |
| D9 | **Mixed models**: `haiku` for text requests (interpreting the text and choosing among candidates), `sonnet` for generic plate or box photos. |
| D10 | Estimated foods **are saved to the personal library** with the estimate badge, so they show up in future searches. |
| D11 | When the assistant is off or the bridge is not configured, the **message button is hidden**. The bottom bar then shows only meal and camera, and the camera still handles barcodes and labels on device. |
| D12 | The bridge limits were **measured** (section 7, "Limits"), and the client limits are set from them. The public `/openapi.json` and `/docs` stay as they are: this is only a note. |

---

## 1. Summary

Svotao's add screen gets two new actions next to the meal menu: **message** and **camera**. A message or a generic photo (plate, box, package) goes to Claude through the user's own HTTPS bridge on the VPS, which runs Claude Code on the user's subscription. Claude never invents nutrition values when the food exists in the library, YAZIO or Open Food Facts. It proposes real products, and the user confirms with one tap or rejects them and gets alternatives. Estimated values appear only when nothing is found, or when the user explicitly asks with "Stima comunque". They are stored and shown as estimates with a redesigned model. The single camera button replaces the barcode, label and describe buttons. A barcode goes to the existing barcode lookup, a nutrition table to the existing on-device label parser, and anything else to Claude. The on-device Foundation Models assistant is removed. Without the bridge the app works as today, local-first.

## 2. Current state (code read on 2026-12-18)

**On-device assistant (to be removed entirely)**
- `apps/svotao-ios/Svotao/Features/Assistant/`:
  - `AssistantView.swift`: a `Form` with "Registra" (free text to proposals) and "Chiedi" (diary questions).
  - `MealDraftParser.swift`: Foundation Models `@Generable MealDraft`.
  - `MealDraftResolver.swift`: matches only against the personal library and logs with `origin: .freeText`.
  - `DiaryTools.swift`: the tools for "Chiedi".
  - `AssistantAvailability.swift`: availability through `SystemLanguageModel`.
- Tests: `apps/svotao-ios/SvotaoTests/AssistantEvalTests.swift`.
- Settings model: `AssistantSettings` (`freeTextEnabled`, `diaryQuestionsEnabled`) in `Svotao/Persistence/Models/Models.swift`, listed in `SvotaoSchema.models`.
- Backup: `AssistantSettingsDTO` in `SvotaoKit/Sources/Portability/SvotaoBackup.swift`, plus `Importer.swift`, `MergePlan.swift`, `Svotao/Features/Settings/BackupMapper.swift` (export, restore, `hasAssistantSettings`) and `SvotaoKit/Tests/PortabilityTests/ExportRoundTripTests.swift`.
- Action: `SvotaoAction.describeMeal` (`Svotao/DesignSystem/SvotaoAction.swift`).
- Entry point: the `.describeMeal` button in `AddFoodSheet`.

**Add screen**
- `Svotao/Features/FoodSearch/AddFoodSheet.swift`: searchable list over library, OFF and YAZIO (`MergedSearch`). The navigation title is the meal name. The top-leading "more" menu holds manual entry and recipes. The **bottom bar** has `mealMenu`, `.scanBarcode`, `.scanLabel` and `.describeMeal`, then a flexible spacer and the search field (`searchToolbarBehavior(.minimize)`).
- It is opened by the add bubble in `Svotao/DesignSystem/SvotaoTabBar.swift` (via `Features/Diary/RootView.swift`) and by the meal-card "+" (`Features/Diary/MealCardView.swift`, `DiaryDayContent.swift`).
- Barcode: `Features/BarcodeScan/BarcodeScanView.swift` (`AVCaptureSession` metadata output: EAN-13/8, UPC-E, ITF-14), `BarcodeResultView.swift`, and `SvotaoKit/Sources/FoodLookup/BarcodeLookup.swift` (OFF and YAZIO in parallel, merged). When a barcode is not found, the label scan is offered.
- Label: `Features/LabelScan/LabelScanFlow.swift`, `LabelScanView.swift` (live `AVCaptureSession` preview plus `PhotosPicker`), `LabelOCR.swift` (`RecognizeTextRequest`) and `LabelReviewView.swift`. The parser is `SvotaoKit/Sources/LabelParser/LabelParser.swift` (`ParsedLabel` with per-nutrient `confidence`) and `NutrientSynonyms.swift`.
- There is no plate-photo route today.
- Shortcuts: `Svotao/Intents/OpenScannerIntent.swift` (`ScanMode.label` / `.barcode`), consumed in `RootView`.
- Logging: `Features/FoodSearch/LogFoodScreen.swift` (quantity, meal, live summary, "Registra"). Online picks are saved by `OnlineFoodSaver.swift`.

**Search (SvotaoKit)**
- `FoodLookup/MergedSearch.swift` is an `@Observable` driver built for typing: debounce, 5 s timeout, cooldowns, `loadMore`. **There is no one-shot `await search(query) -> [SearchCandidate]` API.** The assistant needs one, built on the same providers.
- `YazioClient.swift` sends only the search text or barcode, country/language and `sex=male`.
- OFF allows about 10 searches/min (`RateLimiting.swift`).
- Wiring: `Svotao/App/Dependencies.swift`, with App Group defaults keys `search.yazioEnabled` (default on) and `tracker.waterEnabled`.

**Estimates today (broken, see D3)**
- `DiaryEntry.isEstimate` is set only by `MealDraftResolver`, and it means **"quantity was defaulted"**, not "nutrition estimated".
- `DiaryRepository.update` (`Svotao/Persistence/Repositories/Repositories.swift`) sets it back to `false` on **any** edit.
- `FoodSource.aiEstimate` exists but is never written.
- The diary row badge (`EntryRow` in `Features/Diary/DiaryDayView.swift`: orange `questionmark.circle`, accessibility label "Stima") therefore never shows anything meaningful.
- The backup carries `isEstimate` on entries (`SvotaoBackup.swift`).

**Design system**: `Svotao/DesignSystem/` (SvotaoAction/SvotaoButton, InlineFeedback, UndoBanner, DayRings, GaugeRing, MealSlotStyle, FoodCategoryIconView). Spec 003's Diary uses cards, a light system-blue header tint and system blue.

## 3. Goals / non-goals

**Goals**
- G1. Log one or several foods from one sentence via Claude, with values taken from the library, YAZIO or OFF whenever the food exists there.
- G2. The same from a generic photo.
- G3. Estimates only when nothing is found or the user asks for one with "Stima comunque", always visibly marked, before and after saving, and still marked after edits.
- G4. One camera button. Routing is automatic.
- G5. Everything happens inside the existing add screen, with an explicit tap budget (section 5).
- G6. The bridge is optional. With it off or unreachable, everything else keeps working.
- G7. Remove the on-device assistant and its settings without breaking old backups.

**Non-goals**
- Chat or diary questions (D7).
- Calling the Anthropic API directly or keeping an Anthropic key in the app.
- Changing merged-search ranking, barcode merge rules or label parsing.
- Changing the bridge server. The app uses the contract as observed (section 7).
- Multiple users or a shared bridge. This is personal use only.

## 4. User flows

**F1 – Message, happy path.** Tap the add bubble. The search field is focused, as today. Type "una porzione di soffio alla granella di pistacchio". Local and online search results appear as usual while typing. Tap **message** in the bottom bar (or the keyboard's send key, see section 5). The thinking state appears, with **Annulla**.
1. The bridge returns an intent: one or more items, each with search queries, quantity, unit and optionally the meal. Claude decides how many items there are (D5).
2. The app searches library, OFF and YAZIO for each item.
3. Claude (or the app's own ranking, when the match is unambiguous) picks the best candidate for each item.
4. One **proposal card** per item replaces the result list: name, brand, source badge (Libreria/YAZIO/OFF), portion, kcal and P/C/F, with **OK** / **No**. With two or more cards there is also **OK a tutti**.
5. OK logs the item and shows the recap.

**F2 – Rejection → alternatives.** **No** on a card turns it into 3–5 alternatives for that item, from all sources, with source badges. Tapping one confirms it. The card also offers:
- **Cerca ancora**: another round, optionally refined by a short text the user types.
- **Stima comunque** (D4).
- **Cerca a mano**: returns to the normal result list with the item's query in the search field.

Candidates already rejected never come back. Other cards keep their state while one item is being resolved.

**F3 – Nothing found → estimate.** When library, OFF and YAZIO **all answer with no usable candidate** for an item's queries, Claude returns estimated per-100 g values and a portion. The card shows the **Stima** badge and the line "Non trovato su YAZIO né Open Food Facts: valori stimati". If any source **failed** (offline, timeout, rate limit) instead of answering empty, no automatic estimate is made. The card shows the error with **Riprova** and **Stima comunque**.

**F4 – "Stima comunque" (D4).** Available on every proposal and alternatives card. It asks Claude for an estimate of that item (with the photo description if the request came from a photo), and shows it with the Stima badge. Confirming saves it as an estimate (section 6).

**F5 – Camera (one button).** Tap **camera**. A live camera view opens, with a shutter and a photo-library import. Routing:
- **Barcode detected** in the live frames, with no shutter needed → existing `BarcodeLookup` → a proposal card for the product. When not found → the label route, as today, or "Chiedi a Claude" with the photo.
- **Nutrition table** after the shutter → existing OCR, `LabelParser` and `LabelReviewView`. The review is kept as it is (the user did not ask to change it).
- **Anything else** after the shutter → the photo goes to the bridge → Claude describes it (product or dish, brand if readable, estimated portion, one or several items) → the same loop as F1–F4.
- The barcode and table routes work offline and without the bridge. The "anything else" route without the bridge shows "Assistente non disponibile" and offers manual search.

**F6 – Bridge off or unavailable.** The setting is off by default. In that state the **message** button is hidden and the camera handles only barcodes and tables. A photo that is neither shows "Non riconosciuto: inquadra il codice a barre o la tabella". With the setting on but the bridge down, timing out or rejecting the token, one `InlineFeedback` line appears ("Assistente non raggiungibile" or "Password del bridge non valida"), the typed text stays in the field and the normal results stay visible. There are no blocking alerts.

## 5. UX requirements

- **Where**: the existing `AddFoodSheet` (D2), not a new screen. Proposal, alternatives, estimate and recap use cards in 003's Diary visual language (cards, system blue, SF Symbols, `DesignSystem/` components). They are shown in place of the result list while an assistant request is active, and the list comes back on "Cerca a mano" or when the request is closed.
- **Bottom bar, leading group**: **only** `mealMenu`, **message** and **camera**, in that order. The trailing search field stays where it is. `.scanBarcode`, `.scanLabel` and `.describeMeal` are removed. The top-leading "more" menu (manual entry, recipes) is unchanged.
- **Message action**: sends the current search text to Claude. It is disabled when the field is empty. While the keyboard is up, the bottom bar may be minimised by `searchToolbarBehavior(.minimize)`. The plan must make sending reachable without dismissing the keyboard, for example with the keyboard submit key acting as "send to Claude" when the bridge is on. The happy path must not need an extra tap to dismiss the keyboard.
- **Tap budget**, counted from the Diary and excluding typing:
  - Message, one item accepted: **add bubble → send → OK = 3**.
  - Message, n items accepted: add bubble → send → **OK a tutti = 3**.
  - Photo accepted: **add bubble → camera → shutter → OK = 4**.
  - Barcode (auto-detected): **add bubble → camera → OK = 3**.
  - Rejection plus picking an alternative: **+2**. "Stima comunque" then OK: **+2**.
  - Changing the quantity is optional and never required: tap the portion on the card for an inline editor.
- **States** (each designed and testable):
  1. *Thinking*: the stage label ("Capisco la richiesta…", "Cerco su YAZIO e Open Food Facts…", "Scelgo il prodotto…") and **Annulla**.
  2. *Proposal*: one card per item.
  3. *Alternatives*.
  4. *Estimate*: the Stima badge.
  5. *Error*: an inline message with Riprova / Cerca a mano.
  6. *Recap*.
- **Recap ("l'epilogo della scheda")**: after OK, a card shows what was logged: name, meal, portion with grams, kcal, macros, source or Stima, and the kcal left in the day. Actions are **Fatto** (closes the sheet), **Annulla** (undo, `UndoBanner` pattern) and **Aggiungi altro** (back to the search field). The entry is already saved when the recap appears, so the recap adds no required tap.
- **Accessibility and strings**: Dynamic Type, VoiceOver labels for the source and Stima badges, Reduce Motion, and the estimate never shown by colour alone. Italian strings go in `Localizable.xcstrings`.

## 6. Data, estimates and privacy

**Estimate model (redesign, D3)**
- **What it means**: nutrition values that come from Claude, not from a database, the user or a label.
- **Truth on the food**: `Food.source == .aiEstimate` (the case already exists). Such foods are saved to the library like other foods, so reuse is possible. In library search and on the detail screen they carry the same Stima badge.
- **Truth on the entry**: a new, explicit `DiaryEntry` property, for example `nutritionSource` or `nutritionEstimated`. It is set when the entry is created from an `.aiEstimate` food. It **survives edits** to quantity, meal or day. It is cleared only when the user replaces the values, through "Modifica valori" or by switching to a database food. The current reset in `DiaryRepository.update` is removed.
- **The old meaning goes**: the "quantity defaulted" meaning disappears together with `MealDraftResolver`. If Claude assumes a portion, the card shows it and the user can change it before OK. That is not an estimate flag.
- **Badge**: one shared design-system component, used on the proposal card, the recap, the diary `EntryRow`, the Daily Breakdown rows and the food detail. It uses a symbol plus a text or accessibility label ("Stima"), never colour alone.
- **Migration**: existing `isEstimate == true` entries were produced only by the old quantity default, on library foods with real values. They migrate to **not estimated**. Entries whose food is `.aiEstimate` (none exist today) migrate to estimated.
- **Backup**: export writes the new field. Import of old files maps `isEstimate` the same way as the migration. Bump `SvotaoBackupCodec.currentSchemaVersion` if the DTO shape changes. Old files must still import (round-trip tests in `ExportRoundTripTests`).

**Removing the on-device assistant (D7)**
- Delete `Features/Assistant/` (all five files), `AssistantEvalTests.swift`, `SvotaoAction.describeMeal` and the `FoundationModels` imports and links.
- Delete the `AssistantSettings` model and its entry in `SvotaoSchema.models`. The plan must check that SwiftData drops the entity cleanly on existing stores, or add a migration stage.
- Backup: export no longer writes assistant settings. Import of old files **ignores** `AssistantSettingsDTO` without error. Update `BackupMapper` (`hasAssistantSettings`), `Importer`, `MergePlan` and the round-trip tests.
- Remove the 001 FR-022 fallback texts.
- `EntryOrigin.freeText` stays readable for old entries. New assistant entries use a new origin, `.assistant`.

**Settings**
- A section "Assistente Claude" in `SettingsView` contains:
  - A toggle, **off by default**, in App Group defaults like `search.yazioEnabled` (proposed key `assistant.claudeEnabled`). It is not part of the backup.
  - The bridge URL, defaulting to `https://bridge.example`. Only `https://` is accepted (D1). It is stored in App Group defaults.
  - The password (`BRIDGE_PASSWORD`), stored **only in the Keychain**, never in defaults, the backup, logs or UI tests.
  - A "Verifica" button that calls `GET /auth/status`.
  - The privacy text: "Il testo e le foto delle richieste vengono inviati al tuo server e da lì ad Anthropic (Claude). Le foto non vengono salvate."

**What leaves the device**
- To the user's bridge, and from there to Anthropic: the request text, the photo (when the camera route is "anything else"), and the candidate lists (names, brands, nutrients, source ids).
- Never: profile, weight, targets, diary history or HealthKit data.
- YAZIO and OFF are called only from the device, with the same data as today (spec 002 rule unchanged).

**Photos (D6)**
- Downscale on device to **1280 px on the long side**, re-encode as **JPEG at quality 0.7** (a typical photo comes out at 150–400 KB), and strip EXIF/GPS. If the result is still over **1 MB**, re-encode at a lower quality before sending.
- Keep the photo only in memory for the request, then discard it. Later rounds of the same request send the text description, not the photo again.

## 7. Bridge contract (observed on 2026-12-18)

Probed at `https://bridge.example` with a few small requests. The bridge publishes its own OpenAPI 3.1 document at `GET /openapi.json` (and `/docs`), and that document is the reference.

- **Transport**: HTTPS works (HTTP/2, nginx). Plain HTTP also answers, but the app uses HTTPS only.
- **Auth**: `Authorization: Bearer <BRIDGE_PASSWORD>` or `x-api-key: <BRIDGE_PASSWORD>`. A wrong or missing password gets `401 {"error":"unauthorized"}`.
  - Unauthenticated: `GET /health` → `{"ok":true}`. `/openapi.json` and `/docs` are also readable without a password.
- **Endpoints**:
  - `GET /health`.
  - `GET /auth/status`: output of `claude auth status --json`. Useful for the settings "Verifica" button.
  - `POST /chat`.
  - `WS /ws?token=…` (not used, see below).
- **`POST /chat` request** (JSON or `multipart/form-data`):
  - `prompt` (required; an empty prompt → `400 {"error":"prompt vuoto"}`).
  - `system` (system prompt).
  - `model` (`haiku` / `sonnet` / `opus` or a full model name).
  - `effort` (`low`…`max`).
  - `session_id` (UUID, continues a conversation).
  - `stream` (bool, or `?stream=true`).
  - `images` (≤ 10 items). In JSON, each is `{ data: base64 or data URL, media_type?: image/png|jpeg|gif|webp }` or `{ url }`. In multipart, each is a file part `images`.
- **Response**: `200 { text, session_id, is_error, cost_usd, usage, duration_ms }`.
  - Claude-side failures can come back as **HTTP 200 with `is_error: true` and empty `text`**. This was observed with an unknown `session_id`, so the client must check `is_error`, not only the status.
  - Documented error statuses: 400 invalid request, 401 wrong password, 500 CLI error, 502 Claude error.
- **Streaming**: with `stream: true`, SSE events `delta {text}` (repeated), then `done` (same fields as the response) or `error {error}`. The WebSocket offers the same, plus `cancel` by request id.
- **Structured output**: there is **no JSON-schema parameter**. The JSON shape has to be requested through `system` and `prompt`. In the probe, Haiku and Sonnet both returned bare, valid JSON for an item-extraction prompt, and both split "una porzione di soffio alla granella di pistacchio e una mela" into two items. The app must still validate the result against its own schema. On invalid JSON it retries once, then shows an error.
- **Images**: verified both ways: base64 in JSON and a multipart file. A tiny PNG was described correctly.
- **Sessions**: `session_id` from one reply continued the conversation correctly in the next call.
- **Latency** (small prompts, warm server): about **1.7–2.6 s** end to end. Server `duration_ms` was 0.6–1.5 s. Haiku was about 1.7–2.1 s and Sonnet about 2.6 s. This is much lower than the "several seconds of `claude -p` startup" assumed earlier.
- **Cost**: `cost_usd` is reported as the API-equivalent cost. The subscription is what pays.

**Implications for the app**
- Use `POST /chat` with JSON and base64 images: one request type for text and photos.
- Use `stream: true` only if the plan wants live stage labels. Otherwise use plain JSON. Cancel by cancelling the URL task. The WebSocket `cancel` is not needed.
- Client limits, from the measurements below:
  - **One bridge request at a time** per app. Steps of one request are sequential anyway, and parallel calls showed queuing.
  - **Timeouts**: 20 s per text call, 30 s per photo call (about 10× the measured time, to cover a cold server and a slow cellular upload), and 60 s for a whole assistant request across all rounds.
  - **No automatic retry** on timeout. The user taps Riprova.
  - **One image per request**, encoded as described in section 6 (1280 px, JPEG 0.7, ≤ 1 MB).
- Send `system` with the app's fixed instructions and JSON schema, `effort: low`, and `model` per D9:
  - `haiku` for interpreting text and for choosing among candidates.
  - `sonnet` for the first step of a generic photo (describing what it shows).
  - Estimates: `haiku` for estimates from text, `sonnet` for estimates from a photo. The photo itself is never sent again; Sonnet works from the photo description. The plan may change the model for estimates, but not the D9 split.
- Treat `401` as "password non valida", `400`, `5xx`, `is_error` or invalid JSON as "assistente non riuscito", and a timeout as "non raggiungibile".

**Limits (measured on 2026-12-18, 7 requests)**
- **Concurrency**: three small `haiku` requests sent at the same moment all succeeded with correct answers.
  - Two finished in about 2.2 s and the third in about 4.1 s, although each one's server `duration_ms` was only 0.8–0.9 s.
  - So the bridge accepts parallel requests but seems to run about two at a time and queue the rest (inferred, not documented).
  - There was no error, so a parallel request is safe but not faster.
- **Image size**, all as base64 JSON and all HTTP 200 with a correct description:
  - A 1280×960 JPEG at quality 0.7 (60 KB, 80 KB body): Haiku about 2.1 s, Sonnet about 2.7 s.
  - A 2400×1800 JPEG of about 3.9 MB (5.3 MB body): Sonnet about 2.7 s.
  - A JPEG of about 5.2 MB (6.9 MB body): Haiku about 2.8 s.
- **What the size results mean**: no size limit was reached, and the bridge's nginx accepted a 6.9 MB body. Server time did not grow with image size, so the image is probably reduced before the model sees it. Large uploads only cost upload time on cellular, which is why the client downscales (section 6). The real upper limit is unknown and is not needed, since the client sends ≤ 1 MB.
- **Cost**: `cost_usd` per image call was about $0.0005–0.0009 with Haiku and about $0.016–0.018 with Sonnet (API-equivalent; the subscription pays).

**Notes about the bridge** (no action requested)
- `/openapi.json` and `/docs` can be read without the password. The user chose to leave this as it is.
- `usage.server_tool_use` suggests the bridge's Claude Code could use web tools. That matters only if option (B) is ever reconsidered.
- When `system` is omitted, the bridge uses its own default system prompt. The app always sends `system`, so this does not affect it.

## 8. Architecture

**Who calls YAZIO and OFF: (A) the app (recommended) or (B) Claude on the VPS.**

**(A) The app owns search.**
- Round 1: the bridge turns the text or photo into an intent: items, queries and alternative queries, quantity, unit, meal and a description.
- The app runs library, OFF and YAZIO on the device through a new one-shot search API built on the existing providers.
- Round 2, only when the app's own ranking (`SearchRanking`) is not decisive: the app sends compact top candidates (≤ 10 per item) to Claude to choose.
- Round 3, only when nothing is found or the user taps "Stima comunque": the estimate.
- Pros:
  - The spec 002 YAZIO privacy rule holds as it is.
  - It reuses tested clients, rate limiting, cooldowns and the barcode merge.
  - Nutrition values always come from the sources, so "never invent" is guaranteed by code.
  - The bridge is used as it is (`/chat` with a prompt).
- Cons: 2–3 round-trips. At the measured ~2 s each (about 2.7 s for Sonnet with a photo), a request takes about 4–8 s plus the searches, which is acceptable with a progress state. The OFF budget is shared with manual search: the assistant should prefer the library and YAZIO, and use OFF only when they don't give a confident match.

**(B) Claude on the VPS calls YAZIO and OFF itself.**
- Pros: one round-trip.
- Cons:
  - The bridge is a plain prompt proxy with no YAZIO/OFF tools, so this needs server changes (B2).
  - It duplicates an unofficial client.
  - The privacy rule moves off device.
  - "Never invent" rests on the prompt alone.

**Recommendation: (A).** The measured latency removes (B)'s main advantage.

**Conversation state: stateless.**
- Each call sends what it needs: the original text, the photo description from round 1 (not the photo again), the candidates and the rejected ids.
- `session_id` works and is an optional optimisation, but stateless calls survive bridge restarts and keep the app as the source of truth.

**Camera routing: deterministic on device** (decision kept for the plan).
1. Barcode detection on the live frames (`AVCaptureSession` metadata output, as today) goes straight to the barcode route.
2. On the shutter: text recognition (`LabelOCR`) plus a label heuristic. The heuristic counts nutrient keywords from `NutrientSynonyms` ("energia", "kcal", "grassi", "carboidrati", "proteine", "per 100 g") and the density of numbers and units. If it passes and `LabelParser` gives kcal plus at least 3 macros, use the label route.
3. Everything else goes to Claude.

Why: it is fast, works offline, can be tested with fixture images and reuses existing code. Since the on-device assistant is removed (D7), routing must not depend on Foundation Models. Claude may also report "this is a barcode or a label" for a photo that was misrouted. The app then switches route.

**Shortcuts.** `OpenScannerIntent` (`ScanMode.label` / `.barcode`) should open the unified camera. Whether to keep the mode parameter for compatibility is a plan decision.

## 9. Constraints for implementation

- **No comments in code** (`CLAUDE.md`, "No comments in code"): none in any file the feature touches or adds, and any comment in a touched line is deleted. Tool-required lines are the only exception. Every implementation subagent prompt must state this rule.
- Pure logic goes in SvotaoKit and is unit-tested with `swift test`: routing heuristic, intent/estimate JSON decoding and validation, candidate selection, estimate-flag migration and backup mapping. Use a stubbed bridge, and no live bridge in default test runs (an opt-in env flag, like `YAZIO_LIVE_TESTS`).
- One UI flow test per story (lean UI tests, from memory notes), with a stubbed bridge.
- Never log or commit the bridge password. Tests use a fake value.

## 10. Acceptance criteria (testable)

1. With the setting on and a stubbed bridge, "una porzione di soffio alla granella di pistacchio" → send shows one card whose nutrients **equal** a library/YAZIO/OFF candidate's values. OK logs it in ≤ 3 taps from the Diary.
2. A request the stub splits into two items shows two cards. "OK a tutti" logs both with one tap. OK on one card logs only that item.
3. "No" shows ≥ 3 alternatives when the sources have them. Rejected candidates never come back in later rounds.
4. When every source returns empty for an item, the item becomes an estimate: Stima badge on the card. The saved food has `source == .aiEstimate`, the entry is flagged as estimated, and the diary row shows the badge.
5. When a source failed (timeout, offline, rate limit), no automatic estimate is made. Riprova and Stima comunque are offered.
6. "Stima comunque" on a card with a found candidate produces an estimate that is saved and shown as an estimate.
7. Editing the quantity, meal or day of an estimated entry keeps the badge. Replacing the values with "Modifica valori" or with a database food clears it.
8. After migration, old entries with `isEstimate == true` from the quantity default show **no** badge. Old `.svotao` backups (with `isEstimate` and `AssistantSettingsDTO`) still import, and the round-trip tests pass.
9. The `AddFoodSheet` bottom bar's leading group contains exactly meal, message and camera. No barcode, label or describe buttons remain. `Features/Assistant/` and `AssistantSettings` are gone, and no `FoundationModels` import is left.
10. Routing unit tests: a barcode fixture goes to `BarcodeLookup`, a nutrition-table fixture goes to `LabelParser`/review, and a plate fixture goes to the bridge.
11. With the setting off (default), the message button is hidden and no request reaches the bridge (recording stub). Barcode and table still work.
12. Bridge `401` → "password non valida". Bridge down or timeout → an inline note within the configured timeout. `200` with `is_error: true` → handled as an error, not as an empty result. In every case the typed text and the result list stay.
13. Annulla during thinking stops the request within 1 s and leaves no entry.
14. The password is read only from the Keychain. It is absent from defaults, the backup and logs. A non-`https` URL is rejected in settings.
15. Uploaded photos carry no EXIF/GPS, respect the size cap, and are not stored anywhere after the request.
16. YAZIO requests made by the assistant flow contain only search text or barcode, country/language and `sex=male`.
17. The recap shows name, portion, kcal, macros, source or Stima, and the kcal left for the day. Undo removes the entry.
18. No code comments in changed files (reviewable with a grep in CI or review).

## 11. Open questions

None. Every question has an answer: D1–D8 (first round) and D9–D12 (second round). The choices left to the plan are:
- the shape of the one-shot search API;
- the label heuristic thresholds;
- the exact name of the new estimate field;
- whether `OpenScannerIntent` keeps its mode parameter;
- whether to use streaming for the stage labels.
