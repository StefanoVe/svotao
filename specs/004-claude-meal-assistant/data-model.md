# Data model: Claude meal assistant and one camera button (004)

**Date**: 2026-12-18 | **Plan**: [plan.md](./plan.md) | **Research**: [research.md](./research.md)

This feature has three kinds of data:

- **Persisted** (SwiftData store and backup): changes to `DiaryEntry`, `Food` (use of an existing source), `EntryOrigin`, and the removal of `AssistantSettings`.
- **Configuration** (App Group defaults and Keychain): the assistant switch, the address and the password. Never in the backup.
- **Transient** (memory only, per request): the assistant request, its foods, candidates and estimates, and the photo.

## 1. Persisted entities

### DiaryEntry (changed, `Svotao/Persistence/Models/Models.swift`)

| Field | Type | Change | Rule |
|---|---|---|---|
| `isEstimate` | Bool | **removed** | Its old meaning ("quantity defaulted") is gone (FR-034). Removing it is what migrates old `true` values to "not estimated" (FR-038, research R19). |
| `nutritionEstimated` | Bool, default `false` | **new** | True only when the entry's values come from Claude, that is, when it was created from a food with `source == .aiEstimate`. |
| `originRaw` | String | new allowed value `assistant` | Set for every entry logged through the assistant, from text or photo (FR-013). `freeText` stays readable for old entries. |
| `nutrientsSnapshot` | Nutrients | unchanged type, new rule | For an estimated entry, quantity edits rescale this snapshot by grams instead of recomputing from the food (R18). |

**Rules for `nutritionEstimated`** (FR-036):

| Event | Effect |
|---|---|
| `log(food:)` with `food.source == .aiEstimate` | set to true |
| `log(food:)` with any other source, or `log(recipe:)` | false |
| `update` of quantity, unit, serving, meal or day | **unchanged** |
| `replaceValues` ("Modifica valori" on the entry) | false |
| `replaceFood(with:)` | set from the new food's source (false for library, YAZIO, OFF, label or manual foods) |
| `copy` to another day or meal | copied from the source **entry's own mark** (not from its food), so the copy of an estimated entry is estimated |
| store migration from 0.1.9 | false for all, then true for entries of `.aiEstimate` foods (none exist today) |
| backup import v1 | same mapping as the store migration (backup contract) |

### Food (unchanged schema, new use)

| Field | Rule in this feature |
|---|---|
| `sourceRaw = "aiEstimate"` | Written for the first time: foods created by a confirmed estimate (FR-035, D10). |
| `name` | For an AI-estimate food, unique by `EstimateNaming.key(name)` among AI-estimate foods (R20). Not enforced by the store; enforced by `EstimateFoodSaver.upsert`. |
| `nutrients`, `basis` | Claude's per-100 values. An upsert overwrites them; entries keep their snapshot. |
| `servings` | One serving labelled "porzione stimata" with Claude's `portionGrams`, replaced on upsert. |
| `barcode`, `sourceProductId` | nil for AI-estimate foods. |

**Validation of an estimate before it becomes a food**: kcal 0–900 per 100; fat, carbs, protein each 0–100; their sum ≤ 105; optional keys 0–100 (salt 0–100); `NutrientValidation.validate` must have no errors (a consistency warning is allowed and stored in `consistencyWarning`); `portionGrams` 1–2000; `name` 1–80 characters after trimming.

### EntryOrigin (changed)

Adds `assistant`. Full list: `manual`, `search`, `barcode`, `labelScan`, `suggestion`, `copy`, `recurring`, `freeText` (legacy, read only), `intent`, `import`, `assistant`. Barcode results confirmed from the unified camera keep `barcode`; label results keep `labelScan`.

### AssistantSettings (removed)

The `@Model` class and its entry in `SvotaoSchema.models` are deleted. The entity is dropped by lightweight migration (R19). Its backup DTO is deleted (backup contract).

### SearchCandidate (FoodLookup, transient but shared)

Adds `isAIEstimate: Bool = false`, set by `LibrarySearchProvider.candidates` when `food.source == .aiEstimate`. Used to show the Stima badge in library results and on cards.

## 2. Configuration

### Assistant Configuration (replaces 001's Assistant Settings)

| Item | Storage | Default | Validation |
|---|---|---|---|
| Switch | App Group defaults `assistant.claudeEnabled` | `false` | none |
| Address | App Group defaults `assistant.bridgeURL` | empty | `BridgeAddress.parse`: `https` only, host required, no user info, query or fragment (R16) |
| Password | Keychain, service `com.svotao.bridge`, account `bridge-password`, `AfterFirstUnlockThisDeviceOnly`, not synchronizable | absent | non-empty after trimming |

**Availability** (`AssistantAvailability`): `available` when switch on AND address valid AND password present; otherwise `off` (switch off) or `notConfigured`. Only `available` shows the message action and enables the camera's Claude route. None of these items is exported or imported (FR-026).

## 3. Transient entities (memory only)

### Assistant Request

| Field | Type | Notes |
|---|---|---|
| `id` | UUID | Tags every async result; stale results are dropped. |
| `input` | `text(String)` or `photo(EncodedPhoto, note: String?)` | `EncodedPhoto` is JPEG `Data` ≤ 1 MB, ≤ 1280 px, no metadata. Set to nil after the describe round and at the end. |
| `stage` | `RequestStage` | see the state machine below |
| `foods` | [RequestedFood] | 1–8, in Claude's order |
| `diaryDay` | Date | the day open in the Diary when the request started |
| `screenMeal` | MealSlot | the meal selected on the add screen |
| `budgetUsed` | Duration | active work time; limit 60 s (R3) |
| `failure` | `AssistantFailure?` | `unauthorized`, `unreachable`, `failed`, `noFood` |
| `loggedEntryIds` | [UUID] | filled after OK, used by the recap's Annulla |
| `estimateUndo` | [EstimateUndo] | for each upserted food: created or previous values |

### Requested Food

| Field | Type | Notes |
|---|---|---|
| `index` | Int | position in the request |
| `query`, `altQueries` | String, [String] (≤ 2) | from interpret, describe or requery |
| `displayName` | String | Claude's name for the food, in the request's language |
| `portion` | `quantity`, `unit` (g, ml, serving, piece), `grams`, `portionAssumed` | resolved by `PortionResolver` (R13); user edits replace it |
| `meal` | MealSlot | request meal or the add screen's meal; editable |
| `day` | Date | `DayResolver` result or the Diary day; editable; never in the future |
| `description` | String? | photo foods only; used by the estimate round |
| `origin` | `text` or `photo` | decides the estimate model (R9) |
| `candidates` | [Candidate] | merged rows, usable only |
| `sourceOutcomes` | [ProviderID: SourceOutcome] | per source asked |
| `chosen` | Candidate? | current proposal |
| `alternativeOrder` | [Candidate.ID] | Claude's order when a choose round ran |
| `rejectedIds` | Set<Candidate.ID> | never shown or sent as candidates again within the request (FR-015) |
| `estimate` | Estimate? | when the card is an estimate |
| `state` | FoodCardState | see below |

### Candidate

A `SearchCandidate` from the personal library, YAZIO or Open Food Facts, plus, for YAZIO, the detail fetched before it is shown so that its values equal what will be saved. Identity is `SearchCandidate.id` (`<provider>:<productId>`). Shown fields: name, brand, source, portion with grams, kcal, protein, carbohydrates, fat (`forAmount(grams)`).

### Estimate

| Field | Type | Rule |
|---|---|---|
| `name` | String | 1–80 chars |
| `basis` | Basis | per100g or per100ml |
| `per100` | Nutrients | validation as for an AI-estimate food (section 1) |
| `portionGrams` | Double | 1–2000 |
| `automatic` | Bool | true when made because all sources answered empty; drives the "Non trovato su …" line (FR-018) |
| `sourcesAsked` | Set<ProviderID> | names only the sources asked in that line |

## 4. State machines

### Add screen mode

```text
normalSearch ──message──▶ claudeComposing ──Invia (non-empty)──▶ claudeRequest
     ▲                         │   ▲                                   │
     │◀──message / close───────┘   │◀── Annulla (thinking), error dismissed,
     │                             │    Aggiungi altro (empty field) ───┤
     │◀──────────── Cerca a mano (text = food query or typed text) ─────┤
     │                                                                  │
     └◀──────────────────────────── Fatto closes the sheet ─────────────┘
camera (from any mode) ──barcode found──▶ claudeRequest-like single card (assistant not required)
camera ──photo, assistant available──▶ claudeRequest (photo)
camera ──photo, table──▶ label review (existing)
```

- `normalSearch`: `MergedSearch` runs on every text change; nothing goes to the bridge.
- `claudeComposing`: no search runs; the keyboard key is "Invia"; empty text sends nothing.
- `claudeRequest`: cards replace the result list; the message action is disabled.
- The barcode card uses the same card view but no bridge; when it is dismissed the screen returns to the mode it came from.

### Request stage

```text
idle → understanding | lookingAtPhoto → searching → (choosing) → proposals
proposals → searching | choosing | estimating (per food actions) → proposals
proposals → logging → recap
any active stage → failed(unauthorized | unreachable | failed | noFood)
any stage → cancelled → idle (Claude mode with the typed text)
recap → idle (Aggiungi altro) | closed (Fatto) | idle after undo (Annulla)
```

`estimating` is entered automatically for a food only when all asked sources answered empty and Claude's choice (if asked) was `null`, or by Stima comunque.

### Food card state

| State | Shows | Actions | Next |
|---|---|---|---|
| `proposed` | chosen candidate, source badge | OK (single) · No · portion · meal · day · Rimuovi (multi) | `logged`, `alternatives`, `removed` |
| `alternatives` | 3–5 candidates with sources | tap one · Cerca ancora (optional text) · Stima comunque · Cerca a mano · Rimuovi (multi) | `proposed` (multi) or `logged` (single, tap logs) · `busy` · `removed` |
| `busy` | inline progress in the card | Annulla (whole request) | `alternatives`, `estimate`, `error` |
| `estimate` | estimated values, Stima badge, optional "Non trovato su …" line | OK (single) · No · portion · meal · day · Rimuovi (multi) | `logged`, `alternatives`, `removed` |
| `error` | source failure or round failure note | Riprova · Stima comunque · Cerca a mano · Rimuovi (multi) | `busy`, `removed` |
| `removed` | collapsed row "Rimosso" with Ripristina | Ripristina | previous state |
| `logged` | in the recap | none | final |

**Multi-food recap OK** is enabled only when every non-removed row is `proposed` or `estimate` and at least one row is not removed (FR-008). Resolving or removing a row never changes another row (FR-015).

## 5. Migration mapping

| Source | Field or record | Result |
|---|---|---|
| Store 0.1.9 | `DiaryEntry.isEstimate` (any value) | dropped; `nutritionEstimated = false` |
| Store 0.1.9 | entries whose food has `sourceRaw == "aiEstimate"` | `nutritionEstimated = true` (fix-up, idempotent) |
| Store 0.1.9 | `AssistantSettings` row | dropped with the entity |
| Store 0.1.9 | entries with `originRaw == "freeText"` | unchanged, readable and editable |
| Backup v1 | `diaryEntries[].isEstimate` | dropped; `nutritionEstimated` computed as above |
| Backup v1 | `assistantSettings` | ignored, counted nowhere, no error |
| Backup v2 | `diaryEntries[].nutritionEstimated` | imported as is |
