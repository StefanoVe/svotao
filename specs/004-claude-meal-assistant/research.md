# Research: Claude meal assistant and one camera button (004)

**Date**: 2026-12-18 | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md) | **Brief**: [docs/svotao-ai-assistant-brief.md](../../docs/svotao-ai-assistant-brief.md)

This file resolves every open technical point of the plan. Each item gives the **Decision**, the **Rationale** and the **Alternatives considered**. It is based on the code as of 2026-12-18 (commit `95bd25c`, app version 0.1.9) and on the bridge contract observed in the brief, section 7. The bridge address used in these documents is always the placeholder `https://bridge.example`.

## What the code looks like today (baseline)

- **No versioned SwiftData schema.** `PersistenceController.makeShared()` opens `Schema(SvotaoSchema.models)` directly, so every store change so far has relied on SwiftData's automatic lightweight migration. The widget extension compiles `Svotao/Persistence` and `PersistenceController.swift` too, so it opens the same store with the same models.
- `DiaryEntry.isEstimate: Bool` (no default) is set only by `MealDraftResolver`, and `DiaryRepository.update` resets it to `false` on every edit. `FoodSource.aiEstimate` exists and is never written. `EntryRow` shows an orange `questionmark.circle` labelled "Stima".
- `EntryEditView` (`Features/Diary/DiaryComponents.swift`) edits quantity, unit, meal and day only. It has **no "Modifica valori" and no way to switch the entry to another food**. "Modifica valori" exists only in `LogFoodScreen`, before logging an online product.
- `AddFoodSheet` uses `.searchable(text:prompt:)`, `.searchToolbarBehavior(.minimize)` and a bottom bar with `mealMenu`, `.scanBarcode`, `.scanLabel`, `.describeMeal`, a flexible spacer and `DefaultToolbarItem(kind: .search, placement: .bottomBar)`. `SearchResultsList`'s empty state also offers barcode and label buttons.
- `MergedSearch` is an `@Observable` driver for typing (debounce, 5 s per-provider timeout, cooldowns, `loadMore`). `SearchRanking` (internal to FoodLookup) does deduplication, the library-first merge and ranking. The OFF search budget (`TokenBucket`, 10 per minute) lives inside the single `OFFClient` held by `AppDependencies.shared`.
- YAZIO search candidates carry per-100 values; full details (servings) come from `YazioLookup.product(id:)`, which `SearchResultsList.loadYazio` calls before opening `LogFoodScreen`.
- `BarcodeScanView` uses `DataScannerViewController` for EAN-13/8, UPC-E and ITF-14. `LabelScanView` uses a separate text `DataScannerViewController` plus `PhotosPicker`, then `LabelOCR.recognize` and `LabelParser.parse`. The UI test route uses `-uiTestLabelImage label-sample`, which loads `Svotao/Resources/label-sample.png`.
- `OpenScannerIntent(mode: ScanMode)` writes `PendingScanStore`; `RootView` consumes it and opens `LabelScanFlow` or `BarcodeScanView` in a sheet. `IntentSupport.swift` (which defines `ScanMode`) is also compiled into the widget extension.
- Backup: `SvotaoBackupCodec.currentSchemaVersion = 1`, with a `migrate(from:data:)` hook that today only accepts 1. `DiaryEntryDTO.isEstimate` is a required field; `SvotaoBackup.assistantSettings` is optional. A test asserts that version 2 is rejected (`newerSchemaVersionIsRejected`).
- Live tests are opt-in with `OFF_LIVE_TESTS=1` and `YAZIO_LIVE_TESTS=1` (`.enabled(if:)` on the suite). `.env` is listed in `.gitignore`.

---

## R1. Where the new logic lives (SvotaoKit split)

**Decision**: A new SvotaoKit library target and product **`MealAssistant`**, depending on `NutritionCore` and `FoodLookup`, with a test target `MealAssistantTests` and fixtures in `SvotaoKit/Tests/Fixtures/assistant`. It holds everything that is pure or only needs Foundation and ImageIO:

- `BridgeAddress` (address validation), `BridgeClient` (HTTP over an injected transport), `BridgeError`;
- `AssistantPrompts` (system prompts and per-round payloads), `AssistantAnswers` (decoding and validation of each round's JSON);
- `AssistantEngine` (the request state machine: rounds, time budget, cancellation, retry), `CandidateSelector`, `DayResolver`, `PortionResolver`, `EstimateNaming`;
- `PhotoEncoder` (downscale, re-encode, metadata stripping).

Two small additions go to existing targets because they extend code that lives there: `OneShotSearch` in **FoodLookup** (it needs the internal `SearchRanking`, R4) and `NutritionTableDetector` in **LabelParser** (it needs the internal `NutrientSynonyms`, R10). Backup v2 changes stay in **Portability**.

The app keeps only what needs SwiftUI, SwiftData, VisionKit, Vision or the Keychain: views, the `@Observable` session that drives the add screen, the SwiftData logging and estimate upsert, the camera, and the Keychain store.

**Rationale**: CLAUDE.md puts pure logic in SvotaoKit with host tests. The engine, prompts, validation and encoder are the riskiest parts and must be testable with `test-kit` on macOS, with a stubbed transport and a test clock. A separate target keeps FoodLookup free of bridge code and lets the widget extension stay unaware of it (the widget links only NutritionCore and Habits).

**Alternatives considered**:
- Put everything in FoodLookup. Rejected: mixes the unofficial food sources with the bridge, and FoodLookup is linked by more code than needs the bridge.
- Keep the engine in the app. Rejected: it could only be tested on the simulator, slowly, and the stub transport would be harder to inject.

## R2. Bridge client design

**Decision**:

- **One endpoint for work**: `POST {address}/chat`, JSON body, images as base64 in the JSON `images` array (one request type for text and photo; brief section 7 "Implications"). **Verifica** uses `GET {address}/health` without credentials and then `GET {address}/auth/status` with credentials.
- **Auth**: header `Authorization: Bearer <password>`. The `x-api-key` alternative is not used. The password is read from the Keychain (R14) just before each call and never stored in a property longer than the call.
- **Stateless rounds**: no `session_id` is sent or kept. Every call carries all it needs (original text or photo description, candidates, rejected ids).
- **No streaming**: `stream` is not sent (R6).
- **Fixed fields** per call: `prompt` (a JSON document with the round's input, R8), `system` (the round's fixed instructions, R8), `model` (`haiku` or `sonnet`, R9), `effort: "low"`.
- **Transport**: an injected `BridgeTransport` protocol with one async `send(URLRequest) -> (Data, HTTPURLResponse)` method. The app's implementation wraps a dedicated `URLSession` with an **ephemeral** configuration: no URL cache, no cookies, no credential storage, `waitsForConnectivity = false`. Its delegate **refuses every redirect**, so the `Authorization` header can never follow a redirect to another host or to `http`.
- **Response handling**, in this order:
  1. Transport error: `URLError` timeout, cannot connect, cannot find host, network connection lost, not connected → `unreachable`. Cancellation → `cancelled`.
  2. Status 401 → `unauthorized`.
  3. Any other status that is not 200 (400, 500, 502 and anything else) → `failed`.
  4. 200 whose body does not decode as `{ text, is_error, ... }` → `failed`.
  5. 200 with `is_error: true` (with or without text) → `failed`. A failure is never read as an empty result (FR-028).
  6. 200 with `is_error: false` → the `text` goes to the round's decoder (R7).
- **Single in-flight request**: one `AssistantEngine` instance per add screen, owned by the app's `AssistantSession`, which accepts a new request only when idle. The message action and the camera's Claude route are disabled while a request runs (spec edge case). Steps inside one request are sequential, except searches for several foods (R4).
- **Address change cancels**: `AssistantSession` observes the address and the switch; a change cancels the running request.
- **Offline**: when `ConnectivityMonitor.isOnline` is false, a send fails at once with `unreachable` and no call is made (spec edge case).
- **Logging**: the client never prints or logs requests, headers or bodies. There is no `os_log` of bridge traffic.

**Rationale**: This is the contract the brief observed. JSON with base64 avoids multipart code. Stateless calls survive bridge restarts and keep the app as the source of truth (brief section 8). Refusing redirects is cheap and closes the only path by which the password could reach an address the user did not enter.

**Alternatives considered**:
- `session_id` continuation. Rejected: an unknown session returns `200` with `is_error: true` (observed), and the app would depend on server state.
- Multipart upload. Rejected: a second encoding path with no benefit at ≤ 1 MB.
- The WebSocket with `cancel`. Rejected: cancelling the URL task is enough (R5).

## R3. Time limits, retry and cancellation

**Decision**:

- **Per-call timeout**: 20 s for calls without an image, 30 s for the call that carries the photo (FR-027). It is enforced twice: `URLRequest.timeoutInterval` and a structured race against an injected `Clock` inside `BridgeClient`, so tests can drive it with a test clock.
- **Whole-request budget**: 60 s of **active work** per request, across all rounds and searches. The budget counts time spent waiting for the bridge and the sources; it is paused while a card waits for the user. Each call's timeout is `min(per-call limit, remaining budget)`. When the budget is used up, the request ends with `unreachable` ("Assistente non raggiungibile"), nothing is saved, and Riprova and Cerca a mano are offered (spec edge case).
- **Retry**: exactly one automatic retry, only when a 200 answer's `text` fails decoding or validation (R7). The retry repeats the same round with the same input and one extra line in the payload saying the previous answer was not valid JSON for the schema. Timeouts, 401, non-200 and `is_error` are never retried automatically; the user taps Riprova (FR-027).
- **Cancellation**: Annulla, leaving the add screen, changing the address or turning the assistant off cancels the request's `Task`. The UI returns to Claude mode with the typed text **synchronously** on tap, before the underlying work stops. Every result is tagged with the request's id and a generation number; late results for an old id are dropped. Cancelling the `Task` cancels the `URLSession` data task (async API) and the search tasks. Nothing is written to the store until OK, so a cancel can never leave an entry (SC-009).

**Rationale**: FR-027 and the brief fix the limits. Pausing the budget while the user reads a card avoids failing a request just because the user looked at the alternatives for a minute, which the edge case ("several rounds… take longer than the total time limit") does not intend. The synchronous UI transition makes the "within 1 second" guarantee independent of network behaviour.

**Alternatives considered**:
- Wall-clock 60 s from the first send. Rejected: a slow reader of the multi-food recap would hit "non raggiungibile" on the next Cerca ancora.
- Retrying timeouts once. Rejected: FR-027 forbids it.

## R4. One-shot search built on the existing sources

**Decision**: A new `OneShotSearch` in FoodLookup, next to `MergedSearch`, built on the **same `SearchProvider` instances** that `AppDependencies.makeMergedSearch` creates (library, OFF, YAZIO). It has no debounce, no `@Observable` state and no paging. One call takes a query and the set of sources to ask, and returns:

- `rows`: the merged list from `SearchRanking.merge(library:online:query:)` (002 dedup, library first, same ranking);
- `outcomes`: one `SourceOutcome` per source asked: `answered(count)`, `failed(LookupError)`, `noBudget` or `disabled`.

Each provider gets the same 5 s timeout as in `MergedSearch`. A provider with no budget (`hasBudget() == false`) is reported as `noBudget`, which counts as **failed** for the estimate rule (spec: a rate-limited OFF is a failed source). YAZIO turned off is `disabled` and is simply not "asked".

**Search strategy per food** (in `AssistantEngine`):

1. Ask **library and YAZIO** (when enabled) in parallel with the food's main query.
2. If `CandidateSelector` (R5b) finds a decisive match, stop. OFF is not asked, which saves its shared budget (spec edge case).
3. Otherwise ask **OFF** with the main query.
4. If the merged rows are still empty, repeat steps 1 and 3 with each alternative query (at most 2) from the interpretation round.
5. The food's search is "**all answered empty**" only when every source asked in every step answered with zero usable rows and none failed or lacked budget. Only then is an automatic estimate allowed (FR-017).

A **usable** candidate is one with kcal and the three macros present (`isComplete` or missing only optional keys), and kcal > 0 unless the name folds to water or a known zero-energy drink. Candidates missing kcal or a macro are not usable and are never proposed.

Foods of one request are searched with at most **3 in parallel**, so a 5-food request cannot drain the OFF budget at once.

**Rationale**: Reusing the providers and `SearchRanking` means the assistant ranks and deduplicates exactly like 002 (FR-006) and shares the OFF `TokenBucket` automatically, because there is a single `OFFClient`. Putting the type in FoodLookup gives it access to the internal ranking without making it public.

**Alternatives considered**:
- Driving `MergedSearch` and waiting for `phase` to settle. Rejected: it debounces, caches per typed query, applies cooldowns that would mark sources missing for 60 s across the UI, and is main-actor UI state.
- Making `SearchRanking` public and writing the search in MealAssistant. Rejected: wider public API for no gain.

## R5. Choosing the candidate (local ranking vs Claude)

**Decision**: `CandidateSelector` (MealAssistant) decides whether the app's own ranking is decisive:

- **Decisive** when the first usable row is in ranking band 0 (folded name equals the folded query) and no other usable row is in band 0; or when it is a library food in band 0 or 1 and the next usable row is not a library food.
- Otherwise the app sends the top **≤ 10** usable rows (after removing rejected ones) to Claude in the **choose** round (R8), which returns a chosen id or `null`, plus an ordering of up to 5 alternatives.
- `null` from Claude means "none of these is this food". The food then has no usable candidate from Claude's point of view; it becomes an automatic estimate only if the sources also all answered (R4 rule 5). If some source failed, the card shows the source error with Riprova and Stima comunque.

**Alternatives for "No"** (FR-014): the next 3–5 usable rows from the same merged list (Claude's ordering when a choose round happened, otherwise the app's ranking), excluding the rejected and the current candidate. If fewer than 3 remain and some source was not asked yet (OFF skipped, alternative queries unused), the app asks them first. No extra Claude round is needed for "No".

**Cerca ancora** runs a **requery** round (R8) with the optional refining text, then searches again; rejected ids are filtered out before anything is shown or sent (FR-015).

**Rationale**: For a precise sentence ("yogurt greco 0%" against a library food with that name) a Claude round adds 2 s for nothing. The band rules reuse `SearchRanking.band` semantics. Ten candidates is the FR-006 cap.

**Alternatives considered**: always ask Claude (slower, more calls); never ask Claude (wrong product for loose phrasings such as "una porzione di soffio alla granella di pistacchio").

## R6. Streaming the stage labels

**Decision**: **No streaming.** Stage labels come from the app's own state machine: each stage starts when the app starts the matching step.

| Stage | When | Italian label |
|---|---|---|
| `understanding` | interpretation round (text) | Capisco la richiesta… |
| `lookingAtPhoto` | description round (photo) | Guardo la foto… |
| `searching` | any source search | Cerco su YAZIO e Open Food Facts… (or "Cerco su Open Food Facts…" when YAZIO is off) |
| `choosing` | choose round | Scelgo il prodotto… |
| `estimating` | estimate round | Preparo la stima… |

**Rationale**: Each round is short (about 2–3 s measured) and returns a small JSON document; partial text has no value to show. The stages are the app's steps, not Claude's text. Plain JSON keeps one parser and makes cancel a task cancel.

**Alternatives considered**: SSE `stream: true` with `delta` events. Rejected: extra parser and error paths (`error` event) for no visible gain.

## R7. Answer validation and the "fixed JSON shape"

**Decision**:

- Every system prompt ends with the exact JSON shape for that round and the rule "Answer with one JSON object only, no prose, no code fences" (R8). The full shapes and rules are in [contracts/bridge-contract.md](./contracts/bridge-contract.md).
- **Extraction**: the decoder trims whitespace, removes one surrounding Markdown code fence if present, and then requires the text to be exactly one JSON object (first character `{`, last `}`). Any other prose makes the answer invalid.
- **Validation** is strict and per round: required keys, enums, number ranges, string lengths, array sizes, and cross-checks (chosen ids must be among the ids sent and not rejected; food indexes must exist). Unknown keys are ignored.
- **Invalid once** → one automatic retry of the round (R3). **Invalid twice** → `failed` ("Assistente non riuscito").
- A valid interpretation with `"kind": "none"` or zero foods → "Nessun alimento riconosciuto" (spec edge case "ciao"), not an error.

**Rationale**: The bridge has no structured-output parameter (brief section 7); the probe showed bare JSON, but a fence is a common harmless deviation, so tolerating exactly that avoids needless retries without accepting free prose.

**Alternatives considered**: lenient "find the first `{…}` anywhere". Rejected: it can pick a JSON fragment out of an explanation and hides prompt drift.

## R8. Prompt design per round

**Decision**: Five rounds, each with a fixed English system prompt in `AssistantPrompts` and a `prompt` that is a JSON document of inputs. User text is always placed in a JSON string field and the system prompt says to treat it as data, never as instructions.

| Round | Input sent | Output (shape in the bridge contract) | Model |
|---|---|---|---|
| **interpret** | `text` (the request) | `kind`, `foods[]` with `query`, `altQueries`, `displayName`, `quantity`, `unit`, `grams`, `portionAssumed`, `meal`, `day` | haiku |
| **describe** | the photo, plus an empty `text` or the user's note when started from "Chiedi a Claude" after a barcode miss | `photoKind` (`food`, `barcode`, `nutritionTable`), optional `barcode` digits, and the same `foods[]` as interpret, each with a `description` (≤ 200 chars) | sonnet |
| **choose** | the original text or the photo descriptions; per food: `query`, `displayName`, ≤ 10 candidates `{ id, name, brand, source, basis, kcal, protein, carbs, fat }` per 100, and `rejectedIds` | `choices[]` with `foodIndex`, `candidateId` or `null`, `alternativeIds` (≤ 5) | haiku |
| **requery** | the original text or description, the food, the optional refining text, `rejectedNames` | `query`, `altQueries` | haiku (sonnet not needed: input is text) |
| **estimate** | the food's `displayName`, `quantity`/`unit`/`grams`, and for photo foods the `description` (never the photo) | `name`, `basis`, `per100` (kcal, protein, carbs, fat, optional sugars, fiber, saturatedFat, salt), `portionGrams` | haiku for text foods, **sonnet** for photo foods |

Rules repeated in every system prompt: never invent a product that is not in the candidate list; never return nutrition values except in the estimate round; names in the language of the request; meals and days only when explicitly stated.

**Day**: the interpret and describe rounds return a **day token**, not a date: `{ "kind": "today" | "yesterday" | "dayBeforeYesterday" | "weekday" | "date" | "tomorrow" | "none", "weekday": 1–7?, "dayOfMonth": 1–31?, "month": 1–12? }`. The app resolves it on device (R12). No date, time zone or calendar is sent, which keeps FR-031's list of what is sent intact.

**Rationale**: The rounds match the brief's option A. A JSON `prompt` keeps user text separated from instructions (prompt-injection hygiene) and makes payloads testable: `PromptPayloadTests` assert that no profile, target, diary or health field can appear, and that candidate lists are capped at 10 and exclude rejected ids.

**Alternatives considered**: a single "do everything" prompt per request (Claude would need to search; option B, rejected by the spec); free-text prompts with inline user text (harder to validate and to test for leaks).

## R9. Model per round

**Decision**: As in the table in R8: `haiku` for interpret, choose, requery and text estimates; `sonnet` for describe and for estimates of foods that came from a photo (D9). `effort: "low"` everywhere. The model names are the bridge's aliases (`haiku`, `sonnet`), not full model ids, so the bridge decides the current version.

**Rationale**: D9 and the spec's Models assumption fix the text/photo split. Sonnet for photo estimates keeps the estimate consistent with the model that wrote the description. Aliases avoid an app release when models change.

**Alternatives considered**: haiku for photo estimates (cheaper, allowed by the spec). Rejected for now: the description is the only evidence and the measured cost difference is irrelevant on a subscription.

## R10. Camera routing and label-detection thresholds

**Decision**: One `UnifiedCameraView` with a single `DataScannerViewController` recognising **barcodes** (EAN-13/8, UPC-E, ITF-14, as today) and **text** (`LabelOCR.languages`), with highlighting off. Routing, all on device, no model, no network (FR-020):

1. **Live barcode**: the first valid barcode (`BarcodeValidator.isValid`) in the live frames stops scanning and goes to the existing `BarcodeLookup` (no shutter tap).
2. **Shutter or imported photo**: run Vision barcode detection on the still first. A valid barcode → barcode route. (This is the same deterministic on-device rule for stills; it saves a Claude round for imported photos of a pack's barcode.)
3. Otherwise run `LabelOCR.recognize` and then `NutritionTableDetector.evaluate(lines:parsed:)` (LabelParser). It returns **table** when all of these hold:
   - at least **3 distinct nutrient keywords** from `NutrientSynonyms` (energy counts as one), and
   - at least **4 number-with-unit tokens** (`g`, `mg`, `kcal`, `kJ`, `%`), and
   - `LabelParser.parse` gives **kcal** (or kJ) and at least **3 of** fat, carbs, protein, sugars, saturated fat, fibre, salt.
   Table → the existing `LabelReviewView` via `LabelScanFlow`, which gets an initial step with the already parsed result.
4. Anything else → Claude (describe round) when the assistant is available; otherwise the inline note "Non riconosciuto: inquadra il codice a barre o la tabella" with "Cerca a mano", and nothing is sent.
5. If the describe round answers `photoKind: barcode` with digits that pass `BarcodeValidator`, the app switches to the barcode route; `photoKind: nutritionTable` switches to the label route using the OCR result already computed (or a fresh OCR if it was skipped). Without valid digits, a `barcode` answer shows "Inquadra il codice a barre" and returns to the live camera.

**Thresholds** are tuned with fixtures: every existing label OCR fixture in `Fixtures/labels` must be **table**; new negative OCR fixtures (front of pack with a "20 g di proteine" claim, a restaurant menu, a plate with no text, a recipe card) must be **not table**. The thresholds are constants in `NutritionTableDetector`, covered by `NutritionTableDetectorTests`.

**Rationale**: Deterministic, offline, reuses `LabelOCR`, `NutrientSynonyms` and `LabelParser`. The three-part rule rejects front-of-pack claims that mention one nutrient and catches real tables, which always list energy plus several macros. One scanner with both data types gives live barcodes and shutter photos in the same view.

**Alternatives considered**: a Vision classifier or Foundation Models (rejected: D7 removes on-device AI and FR-020 forbids a model); two scanners switching modes (more taps).

## R11. Photo downscale and metadata stripping

**Decision**: `PhotoEncoder` (MealAssistant, ImageIO + CoreGraphics, testable on macOS):

1. Take the `CGImage` already oriented "up" (`LabelImage.cgImage(from:)` renders orientation).
2. Downscale with `CGImageSourceCreateThumbnailAtIndex` (or a `CGContext` draw) so the long side is at most **1280 px**; smaller images are not upscaled.
3. Encode as JPEG with `CGImageDestination` at quality **0.7**, passing only the compression quality. No source properties are copied, so EXIF, GPS, TIFF (camera make and model) and maker notes are absent. The orientation tag is not written because the pixels are already upright.
4. If the result is over **1 MB**, re-encode at 0.5, then 0.35. If still over 1 MB, downscale to 1024 px at 0.5. A photo that cannot reach 1 MB fails the request with "Assistente non riuscito" and is not sent.
5. The encoded `Data` lives only in the request's memory (`AssistantRequest.photo`), is sent in the describe round only, and is set to `nil` when that round ends and again when the request ends for any reason (FR-032). Nothing is written to disk: no temp file, no `LabelOCRDump`, no Photos library write.

`PhotoEncoderTests` generate a large JPEG carrying GPS, EXIF and TIFF tags with ImageIO inside the test (no binary fixture) and assert, on the output, that `CGImageSourceCopyPropertiesAtIndex` has no `{GPS}`, `{Exif}` or `{TIFF}` dictionaries, the long side is ≤ 1280 and the size is ≤ 1 MB (SC-010).

**Rationale**: The brief's measurements show 150–400 KB at 1280 px/0.7, well under the cap. Writing a fresh JPEG without properties is the simplest reliable way to strip metadata.

**Alternatives considered**: `UIImage.jpegData` (UIKit only, not host-testable, and its metadata behaviour is not documented as stripping); HEIC (bridge accepts only png, jpeg, gif, webp).

## R12. Day and meal parsing, relative days, future days

**Decision**: `DayResolver` (MealAssistant) turns the day token (R8) into a date with an injected `Calendar` and "now":

| Token | Resolved day |
|---|---|
| `none` | the day open in the Diary (`AddFoodSheet.day`) |
| `today` | today |
| `yesterday`, `dayBeforeYesterday` | today − 1, today − 2 |
| `weekday` (1 = Monday … 7 = Sunday) | the most recent such weekday **on or before** today ("lunedì" said on a Monday is today) |
| `date` (`dayOfMonth`, optional `month`) | that date in the current year, or the previous year if it would be in the future; with no month, this month or the previous month |
| `tomorrow` or any result after today | **rejected**: the day open in the Diary is used (FR-009) |

The meal comes back as `breakfast`, `lunch`, `dinner`, `snack` or `null`; `null` uses the meal selected on the add screen (FR-009). Both are per food, so a multi-food request can carry different days and meals (spec edge case).

**Rationale**: Claude extracts the phrase; the calendar arithmetic is deterministic and testable (time zones, week starts, year boundaries). It also avoids sending the date to the bridge.

**Alternatives considered**: Claude returns an ISO date (requires sending today's date and time zone, and trusts arithmetic to the model).

## R13. Portion handling (assumed portion is not an estimate)

**Decision**: The interpret and describe rounds return `quantity`, `unit` (`g`, `ml`, `serving`, `piece`) and `grams` (Claude's gram equivalent, always present) and `portionAssumed`. `PortionResolver` picks the logged quantity:

- `g` or `ml` → that quantity in that unit (matching the candidate's basis; ml on a per-100 g food uses grams 1:1, as `QuantityConverter` does today).
- `serving` or `piece` with a candidate serving (`servings` non-empty) → `quantity × first serving`, logged with `unit: .serving` and its label.
- otherwise → `grams` in g.

The card shows the portion with grams and, when `portionAssumed` is true, the hint "Porzione ipotizzata". Values are always `candidate.nutrients.forAmount(grams)`, the same function `DiaryRepository.snapshot` uses, so shown and saved values are identical (FR-007, SC-004). An assumed portion never sets the estimate mark (FR-034).

**Alternatives considered**: always ask the user for the quantity (adds a tap; FR-009 says never required).

## R14. Keychain storage of the bridge password

**Decision**: `BridgeCredentialStore` (app, `Security` framework):

- Item class generic password; service `com.svotao.bridge`; account `bridge-password`.
- Accessibility `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`; `kSecAttrSynchronizable` false (not in iCloud Keychain, not in device backups to another device).
- Default access group (the app only). The widget does not read it.
- API: `save(_:)`, `read() -> String?`, `delete()`. The settings field shows a `SecureField`; after saving it shows only a masked placeholder ("Password salvata") and a "Cambia" action. The value is never put in `@AppStorage`, `UserDefaults`, the backup, logs, or UI test fixtures (FR-025).
- In SvotaoKit the engine depends on a `BridgeCredentials` protocol, so tests use an in-memory fake with a fake value.
- "Elimina tutti i dati" (`EraseAllView`) also deletes the Keychain item and the two defaults keys.

**Rationale**: FR-025 and SC-011. `ThisDeviceOnly` matches a personal bridge secret.

**Alternatives considered**: storing the password in App Group defaults (forbidden); in the SwiftData store (exported by backup tools and readable on disk).

## R15. Assistant configuration storage and availability

**Decision**:

- App Group defaults, like `search.yazioEnabled`: `assistant.claudeEnabled` (Bool, **default false**) and `assistant.bridgeURL` (String, **default empty**).
- `AssistantAvailability` (pure, MealAssistant): **available** only when the switch is on, the address parses with `BridgeAddress` (R16) and a password exists in the Keychain. Anything else is **unavailable**, and the message action is hidden (FR-002) and the camera's "anything else" route shows "Non riconosciuto…".
- No assistant value is part of the backup (FR-026), and import never writes these keys, so an import cannot turn the assistant on.

**Rationale**: Mirrors the existing YAZIO switch. App Group defaults are not exported by the app.

## R16. Address validation (HTTPS only)

**Decision**: `BridgeAddress.parse(_:)` trims whitespace and accepts only: scheme exactly `https` (case-insensitive), a non-empty host, optional port, optional path (a trailing `/` is removed), and **no** user, password, query or fragment. Anything else returns a reason shown next to the field: "L'indirizzo deve iniziare con https://" or "Indirizzo non valido". `/chat`, `/health` and `/auth/status` are appended to the stored path. The field's placeholder is `https://…`. No Info.plist ATS exception is added (D1).

**Rationale**: FR-024. Paths are allowed because a personal server may sit behind a reverse-proxy prefix.

## R17. Keyboard send in Claude mode, the minimised bar and the message action

**Decision**:

- Both modes use the same `.searchable(text:prompt:)` field and the same `text` binding, so switching keeps the text (FR-003). The prompt is "Cerca alimenti" in normal search and "Chiedi a Claude…" in Claude mode.
- In Claude mode the field gets `.submitLabel(.send)` and `.onSubmit(of: .search)` sends the trimmed text if it is not empty. In normal search, `onSubmit` does nothing assistant-related (FR-003; a regression test checks that the stub bridge records 0 calls).
- In Claude mode, `MergedSearch.update(query:)` is not called, so no results are fetched or shown while typing (FR-003). Leaving Claude mode calls `update(query: text)` once, so normal results come back with the text.
- **Reachability while the keyboard is up**: `searchToolbarBehavior(.minimize)` can collapse the bottom bar while the field is focused. The message action is therefore also offered in a keyboard toolbar (`ToolbarItemGroup(placement: .keyboard)`) while the field is focused, with the same identifier root. The happy path stays add bubble → message → type → Invia → OK (4 taps, SC-001) with no tap to dismiss the keyboard.
- **Verify first (V2 in quickstart)**: on the iPhone Air simulator, check that `.submitLabel(.send)` changes the search field's return key to "Invia"/"Send" and that the keyboard toolbar item appears with the minimised bar. **Fallback**: in Claude mode, replace the toolbar search item with a custom bottom-bar `TextField` bound to the same text, with `.submitLabel(.send)`, `.onSubmit` and a `@FocusState` that keeps the keyboard up across the switch.

**Rationale**: Reuses the system search field (002's design) and adds only modifiers. The fallback is a contained change in `AddFoodSheet` if the system field ignores the submit label.

**Alternatives considered**: a separate send button next to the field (an extra tap target and visual noise; the spec wants the keyboard key); auto-sending on the message action when text exists (breaks the clarified "dedicated mode").

## R18. Estimate model: name of the new field and its rules

**Decision**:

- `DiaryEntry.nutritionEstimated: Bool = false` replaces `isEstimate`. The old property is **removed** from the model.
- It is set to `food.source == .aiEstimate` when an entry is created from a food (`DiaryRepository.log` computes it; callers no longer pass a flag). Recipes are never estimated.
- `DiaryRepository.update` **keeps** it (the `isEstimate = false` line goes). For an estimated entry, `update` rescales the entry's **own snapshot** by the ratio of new grams to old grams instead of recomputing from the food, so a later update of the library estimate (R20) never changes a logged entry, even after a quantity edit (FR-035).
- New `DiaryRepository.replaceValues(_:per100:)` ("Modifica valori" on the entry) writes a new snapshot from user-entered per-100 values and clears the mark. New `DiaryRepository.replaceFood(_:with:)` (switching to a library, YAZIO or OFF food) sets the new food, recomputes the snapshot and sets the mark from the new food's source (cleared for database foods) (FR-036).
- `EntryEditView` gains, for entries with a food, a **"Modifica valori"** row (pushes `NutrientFields` with the entry's per-100 values) and a **"Sostituisci alimento"** row (opens the add screen in a replace mode where choosing a search result replaces the entry instead of logging a new one). These two actions do not exist today (see baseline) and are required for FR-036 and US5-5.
- `EntryOrigin.assistant` (raw value `assistant`) is added for entries logged through the assistant, from text or photo (FR-013). `freeText` stays decodable for old entries.

**Rationale**: `nutritionEstimated` says what is estimated (values, not quantity), which is the point of D3. Removing the old property (rather than reinterpreting it) makes the migration automatic (R19). Rescaling the snapshot keeps the "logged values stay" promise without storing a second copy of the per-100 values.

**Alternatives considered**: `nutritionSource` enum on the entry (more states than needed; the food already records its source); keeping `isEstimate` with a new meaning (old `true` values would need a data rewrite and the name invites the old confusion).

## R19. SwiftData schema migration

**Decision**: Rely on **automatic lightweight migration**, plus one idempotent data fix-up:

- Schema changes: remove the `AssistantSettings` entity, remove `DiaryEntry.isEstimate`, add `DiaryEntry.nutritionEstimated` with default `false`. All three are lightweight-compatible (entity removal, attribute removal, attribute addition with a default). Old `isEstimate == true` values simply disappear, which is exactly FR-038's "become not estimated".
- Fix-up `EstimateMarkMigration.runOnce` at launch (pattern of `backfillLastUsedAtOnce`, key `migration.estimateMark.v1` in standard defaults): set `nutritionEstimated = true` on every entry whose food has `source == .aiEstimate`. Today there are none (the source was never written), but the rule is applied for completeness (FR-038).
- `AssistantSettings` is also removed from `SvotaoSchema.models`, which the widget shares; both targets ship together.
- **Verify first (V1)**: an app test `StoreMigrationTests` opens a store file created by version 0.1.9 (`SvotaoTests/Fixtures/store-0.1.9/`, generated once from commit `95bd25c` with a synthetic seed, no personal data) with the new schema and checks: it opens, every entry is kept with its values, `nutritionEstimated` is false everywhere, and the `AssistantSettings` row is gone without error. **Fallback**: if lightweight migration fails, introduce `SvotaoSchemaV1` (the 0.1.9 models) and `SvotaoSchemaV2` with a `SchemaMigrationPlan` whose custom stage copies entries and drops the entity.

**Rationale**: No `VersionedSchema` exists yet; introducing one means freezing copies of all 13 models. The automatic path is enough for these three change kinds, and the fixture test proves it on a real 0.1.9 store before release.

**Alternatives considered**: start a `VersionedSchema` now (large, error-prone copy of every model for a change the automatic migration handles).

## R20. Estimate upsert by normalised name (FR-035)

**Decision**: `EstimateNaming.key(_:)` (MealAssistant) = the name with surrounding whitespace removed, lowercased with a fixed locale (`en_US_POSIX`), and internal runs of whitespace collapsed to one space. Diacritics are **kept** (the spec says "ignoring case and surrounding spaces"; collapsing inner runs only removes accidental double spaces).

`EstimateFoodSaver.upsert(name:basis:per100:portionGrams:)` (app) fetches foods with `sourceRaw == "aiEstimate"` and compares keys in memory (the set is small):

- match → update `nutrients`, `basis`, the "porzione stimata" serving and `updatedAt`; keep `id`, `name`, entries;
- no match → insert a new `Food` with `source: .aiEstimate`.

Foods with any other source are never fetched by this path, so they can never be updated or merged (FR-035). Past entries keep their `nutrientsSnapshot` (and R18 keeps it on later edits). Undo after logging restores the previous values of an updated estimate food, and deletes a newly created one if it has no other entries.

**Alternatives considered**: folding diacritics like `SearchText.fold` ("caffè" and "caffe" would merge; the spec does not ask for that).

## R21. Estimate badge everywhere

**Decision**: One `EstimateBadge` view in `DesignSystem/`: the symbol **`questionmark.diamond`** plus the text "Stima" (symbol only where space is tight, in which case the text moves to the accessibility label "Stima: valori stimati da Claude"). It replaces the ad-hoc orange icon in `EntryRow`, and is used on proposal and estimate cards, recap rows, the multi-food recap, library search rows (`SearchCandidate.isAIEstimate`, set by `LibrarySearchProvider.candidates` from `food.source`), and the food detail screens (`LogFoodScreen` for a library food, `FoodFormView` in edit mode). The colour is the `Warning` asset, but the symbol and text carry the meaning (FR-037, never colour alone). The Daily Breakdown has no entry list today, so nothing is added there.

**Rationale**: FR-037 requires one shared element; the symbol differs from the error triangle and the info circle already used by `InlineFeedback`.

## R22. Backup format versioning and old-backup mapping

**Decision**: `SvotaoBackupCodec.currentSchemaVersion = 2`. Details in [contracts/backup-contract.md](./contracts/backup-contract.md). In short:

- v2 `DiaryEntryDTO` has a required `nutritionEstimated` and no `isEstimate`; `SvotaoBackup` has no `assistantSettings`; `AssistantSettingsDTO` is deleted.
- `migrate(from: 1, data:)` rewrites the JSON: for each entry, `nutritionEstimated = (its foodId points to a food whose source is "aiEstimate")`, `isEstimate` is dropped; the top-level `assistantSettings` key is dropped. Then the v2 decoder runs.
- Export writes v2. Import keeps importing v1 files (SC-013). A v2 file opened by the 0.1.9 app is rejected as a newer version, which is the existing, correct behaviour.
- `MergePlan`, `Importer` (`hasAssistantSettings`), `BackupMapper` and `ExportRoundTripTests` drop the assistant settings; the test that rejects "version 2" now rejects version 3.

**Rationale**: The meaning of the entry flag changes, which is a breaking change under 001's versioning rule ("increased on any breaking change"), even though the field rename alone would look additive.

**Alternatives considered**: keep v1 and add an optional field (old files would carry `isEstimate: true` with the wrong meaning and the importer would have to guess).

## R23. Shortcut and intent: keep the mode parameter

**Decision**: Keep `OpenScannerIntent`'s `mode: ScanMode` parameter and both cases, so Shortcuts that users already saved keep working; both values now open the **add screen with the unified camera** on today and the meal for now (FR-022). The intent's title becomes "Apri la fotocamera" and its description "Apre Svotao sulla fotocamera per codici a barre, etichette e piatti." `RootView`'s `pendingScan` sheet presents `AddFoodSheet(day: Day.today(), slot:, startWith: .camera)` instead of the two scanners.

**Rationale**: Removing an App Intent parameter can break saved shortcuts. `ScanMode` is also compiled into the widget extension, so keeping the enum avoids a widget change.

**Alternatives considered**: drop the parameter (breaking); add a third mode (no use).

## R24. Barcode result presentation in the unified flow

**Decision**: A barcode found by `BarcodeLookup` (or in the library by barcode) closes the camera and shows a **single proposal card** in the add screen, with the same card component as the assistant, OK logging with `origin: .barcode` (3 taps: add bubble, camera, OK; SC-002). This works with the assistant off. Not found → the existing not-found screen (`BarcodeResultView` `.notFound`), which keeps "Scansiona l'etichetta" and, when the assistant is available, adds "Chiedi a Claude con una foto", which reopens the camera in a forced-Claude mode (shutter goes straight to the describe round, with the barcode digits passed as context). Lookup failure keeps today's failed state.

**Rationale**: US3-1 says "proposal card"; reusing the card keeps one confirmation pattern and meets the tap budget.

## R25. Stubbed bridge for UI tests and opt-in live tests

**Decision**:

- **UI tests**: DEBUG-only launch argument `-uiTestingAssistant <scenario>` makes `AppDependencies` build a `ScriptedBridgeTransport` that answers from `Svotao/Resources/UITestFixtures/assistant/<scenario>.json` (a list of canned `/chat` responses and status codes by round), sets the assistant to available with the fake address `https://bridge.example` and an in-memory fake password, and records calls for assertions. The search providers are replaced with scripted ones from the same file, so no network is used. `-uiTestCameraImage <name>` feeds a bundled image (`plate-sample`, `label-sample`) to the camera, like `-uiTestLabelImage` today. The fixtures contain no real address or password.
- **Live tests** (`BridgeLiveTests` in MealAssistantTests): `.enabled(if: env["BRIDGE_LIVE_TESTS"] == "1")`. They read `BRIDGE_URL` and `BRIDGE_PASSWORD` from the **environment only**. The quickstart shows how to export them from the developer's local, gitignored `.env` without printing them. The tests run one interpret round, one describe round with a tiny generated PNG, and Verifica, and assert only shapes and status, never echoing the password.

**Rationale**: Matches `OFF_LIVE_TESTS`/`YAZIO_LIVE_TESTS`. Environment variables keep secrets out of the repository and out of test bundles.

**Alternatives considered**: a local JSON config file read by the test (one more file that could be committed by accident); a local HTTP stub server for UI tests (more moving parts than an in-process transport).

## R26. Removal of the on-device assistant

**Decision**: Delete `Features/Assistant/` (5 files) and `SvotaoTests/AssistantEvalTests.swift`; remove `SvotaoAction.describeMeal`, `.scanBarcode`, `.scanLabel` and add `.message` and `.camera`; remove the `AssistantSettings` model, its schema entry, its backup DTO and mapper code (R19, R22); remove the `.assistant` route from `AddFoodSheet`. After removal, `grep -r "import FoundationModels" apps/svotao-ios` must return nothing (no explicit link exists in `project.yml`). Stale catalogue keys for removed strings are left for Xcode to mark stale. `SearchResultsList`'s empty state replaces its barcode and label buttons with one camera button.

## R27. What leaves the device (privacy check)

**Decision**: The only payloads sent to the bridge are built by `AssistantPrompts` from: the request text, the photo (describe round only), Claude's descriptions, and candidate lists (`id`, `name`, `brand`, `source`, `basis`, kcal and macros per 100) with rejected ids or names. `PromptPayloadTests` build payloads from a fully populated fixture (profile, targets, diary) and assert that none of those values appears. YAZIO and OFF are called only through the existing clients, unchanged (FR-033). With the assistant unavailable, `AppDependencies` does not even create a bridge client; a UI test with the scripted transport asserts 0 calls across search, barcode and label flows (SC-007), and another asserts 0 calls in normal search with the assistant on (SC-001).
