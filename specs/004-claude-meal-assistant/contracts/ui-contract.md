# Contract: add screen, assistant cards, unified camera and settings (UI)

**Feature**: 004 | **Spec**: [../spec.md](../spec.md) | **Research**: R6, R10, R17, R18, R21, R23, R24 | **Data model**: [../data-model.md](../data-model.md)

This contract covers screens, states, actions, strings (Italian source, English translation), VoiceOver labels and accessibility identifiers. It amends 002's `contracts/symbols.md` (section 8) and reuses 003's Diary visual language: cards on the inset-grouped background with `DiaryHeaderBackground`, the system blue as the only accent, SF Symbols, `SvotaoButton`/`SvotaoAction`, `InlineFeedback`, glass only on floating controls (FR-042).

## 1. Add screen modes

| Mode | Field prompt | Results while typing | Keyboard key | Content area |
|---|---|---|---|---|
| Normal search | "Cerca alimenti" | yes (`MergedSearch`) | system search key; never sends to Claude | `SearchResultsList` |
| Claude mode, composing | "Chiedi a Claude…" | **no** | "Invia" (`.submitLabel(.send)`); disabled effect when the text is empty | mode header + hint |
| Claude mode, request active | "Chiedi a Claude…" | no | "Invia" inactive | thinking, cards, error, multi-food recap or logged recap |

**Mode header** (Claude mode only), first row of the content area:

```text
┌──────────────────────────────────────────────────────┐
│ 💬 Chiedi a Claude                              (✕)  │
│ Scrivi cosa hai mangiato e premi Invia.              │
└──────────────────────────────────────────────────────┘
```

(✕) is the mode's close control: returns to normal search with the text (FR-003).

## 2. Bottom bar

Leading group, in this order (FR-001). The trailing search field, the flexible spacer, the top-leading "more" menu (manual entry, recipes) and the close button are unchanged.

| Assistant availability | Mode / state | Meal menu | Message | Camera |
|---|---|---|---|---|
| off or not configured | any | shown | **hidden** | shown |
| available | normal search | shown | shown, not selected | shown |
| available | Claude mode, composing | shown | shown, **selected** (filled symbol, value "Attivo") | shown |
| available | request active | shown | shown, **disabled** | **disabled** |
| available | multi-food recap or logged recap | shown | shown, selected | shown |

While the search field is focused and the bar is minimised, the message action is mirrored in the keyboard toolbar with the same behaviour (R17).

## 3. Thinking state

```text
┌──────────────────────────────────────────────────────┐
│ ◌  Capisco la richiesta…                    Annulla  │
└──────────────────────────────────────────────────────┘
```

Stage labels in research R6. With Reduce Motion the indicator does not animate (static symbol `ellipsis`). Annulla returns to Claude mode with the typed text immediately, saves nothing (FR-011, SC-009).

## 4. Cards

### Proposal card (one food)

```text
┌──────────────────────────────────────────────────────┐
│ Soffio alla granella di pistacchio                   │
│ Marca · [YAZIO]                                      │
│ 1 porzione (30 g) ›      Porzione ipotizzata         │
│ 156 kcal   P 2 g   C 17 g   G 8 g                    │
│ Cena · Ieri, 17 dic ›                                │
│ [ No ]                                    [ OK ]     │
└──────────────────────────────────────────────────────┘
```

- Source badge: "Libreria", "YAZIO" or "OFF". For an AI-estimate library food, the Stima badge replaces the source badge.
- The portion row opens an inline quantity editor (stepper and number field with unit); values update live (FR-009).
- The meal and day row is a menu (meals) and a compact date picker limited to today and earlier. The day part is shown only when it differs from the Diary day (FR-009).
- Below the buttons, a secondary row: "Stima comunque" (always present, FR-016).

### Alternatives (after No)

```text
┌──────────────────────────────────────────────────────┐
│ Altre proposte per "Soffio alla granella…"           │
│ ○ Soffio pistacchio · Lindt · [OFF]     148 kcal  ›  │
│ ○ Soffio al pistacchio · [Libreria]     160 kcal  ›  │
│ ○ Snack soffiato pistacchio · [YAZIO]   151 kcal  ›  │
│ [ Cerca ancora ]  [ Stima comunque ]  [ Cerca a mano ]│
└──────────────────────────────────────────────────────┘
```

Tapping a row: single food → logs it at once and shows the logged recap; multi-food recap → replaces the row's product. "Cerca ancora" reveals a one-line text field "Precisa (facoltativo)" and a "Cerca" button. Fewer than 3 alternatives: the list shows what exists and the note "Nessun'altra proposta".

### Estimate card

Same layout as the proposal card, with the Stima badge instead of the source badge, and when automatic the line "Non trovato su YAZIO né Open Food Facts: valori stimati" (or "Non trovato su Open Food Facts: valori stimati" when YAZIO was not asked) (FR-018).

### Error card (per food)

"Una fonte non ha risposto: niente stima automatica." with Riprova, Stima comunque, Cerca a mano (FR-017).

### Multi-food recap (before logging)

```text
┌──────────────────────────────────────────────────────┐
│ 2 alimenti · 296 kcal                                │
├──────────────────────────────────────────────────────┤
│ Soffio alla granella di pistacchio  [YAZIO]  156 kcal│
│ 1 porzione (30 g) › · Cena · Ieri ›   [No] [Rimuovi] │
├──────────────────────────────────────────────────────┤
│ Mela  [Libreria]                             140 kcal│
│ 1 mela (180 g) › · Cena · Ieri ›      [No] [Rimuovi] │
├──────────────────────────────────────────────────────┤
│                                   [ OK, registra 2 ] │
└──────────────────────────────────────────────────────┘
```

One OK logs every remaining row (FR-008). There is no per-row OK and no "OK a tutti". OK is disabled while any row is in alternatives, busy or error. A removed row collapses to "Rimosso · Ripristina".

### Logged recap (after logging)

```text
┌──────────────────────────────────────────────────────┐
│ ✓ Registrato in Cena · Ieri                          │
│ Soffio alla granella di pistacchio · 30 g  [YAZIO]   │
│ 156 kcal   P 2 g   C 17 g   G 8 g                    │
│ Restano 1140 kcal per ieri                           │
│ [ Annulla ]          [ Aggiungi altro ]   [ Fatto ]  │
└──────────────────────────────────────────────────────┘
```

"Restano … kcal" uses the day of the entries; with entries on several days, one line per day. No target set → "Obiettivo non impostato". Annulla removes the entries just logged (and reverts estimate food upserts, R20) and returns to Claude mode with the original request text. Aggiungi altro returns to Claude mode with an empty field. Fatto closes the sheet (FR-012).

## 5. Inline notes (InlineFeedback, never alerts)

Each note keeps Claude mode and the text, offers Riprova and Cerca a mano, and has a dismiss control "Chiudi" (`assistant.note.dismiss`) that clears the note and returns to Claude mode with the typed text (FR-028).

| Case | Italian | English |
|---|---|---|
| 401 | Password del bridge non valida | Bridge password not accepted |
| timeout, offline, unreachable, budget used up | Assistente non raggiungibile | Assistant not reachable |
| server failure, `is_error`, invalid answer twice | Assistente non riuscito | Assistant failed |
| no food in the request | Nessun alimento riconosciuto | No food recognised |
| camera, neither barcode nor table, assistant unavailable | Non riconosciuto: inquadra il codice a barre o la tabella | Not recognised: frame the barcode or the nutrition table |
| Claude saw a barcode without readable digits | Inquadra il codice a barre | Frame the barcode |

## 6. Unified camera

```text
┌──────────────────────────────────────────────────────┐
│ (✕)                 Fotocamera                       │
│                                                      │
│             live camera (DataScanner)                │
│                                                      │
│ Inquadra un codice a barre, una tabella o un piatto  │
│ [ Importa foto ]          ( ◉ )                      │
└──────────────────────────────────────────────────────┘
```

- Barcode in the live view → lookup without shutter → proposal card in the add screen (R24).
- Shutter or import → "Analizzo la foto…" → route (R10).
- Camera unavailable → `ContentUnavailableView` "Fotocamera non disponibile" with "Importa foto".
- Forced-Claude mode (from "Chiedi a Claude con una foto"): the hint reads "Fotografa la confezione".

## 7. Settings › Assistente Claude

```text
Assistente Claude
  [ Usa Claude                                   ( ○) ]
  Indirizzo del server   https://…
  Password               ••••••••   (Password salvata · Cambia)
  [ Verifica ]           ✓ Connessione riuscita
  Il testo e le foto delle richieste vengono inviati al tuo server
  e da lì ad Anthropic (Claude). Le foto non vengono salvate.
```

- The address field shows `FieldError` next to it for an invalid address (FR-024).
- Verifica shows its result inline under the button, with a progress indicator while running.
- The section sits after "Cerca anche su YAZIO".

## 8. Symbols (amends 002 `contracts/symbols.md`)

| Action | Symbol | Title (it) | Title (en) |
|---|---|---|---|
| `.message` (new) | `text.bubble` / selected `text.bubble.fill` | Chiedi a Claude | Ask Claude |
| `.camera` (new) | `camera` | Fotocamera | Camera |
| `.scanBarcode`, `.scanLabel`, `.describeMeal` | removed | | |
| Stima badge (new component) | `questionmark.diamond` | Stima | Estimate |

## 9. Strings

| Key (Italian source) | English |
|---|---|
| Chiedi a Claude | Ask Claude |
| Chiedi a Claude… | Ask Claude… |
| Scrivi cosa hai mangiato e premi Invia. | Type what you ate and press Send. |
| Esci da Chiedi a Claude | Leave Ask Claude |
| Fotocamera | Camera |
| Capisco la richiesta… | Understanding your request… |
| Guardo la foto… | Looking at the photo… |
| Cerco su YAZIO e Open Food Facts… | Searching YAZIO and Open Food Facts… |
| Cerco su Open Food Facts… | Searching Open Food Facts… |
| Scelgo il prodotto… | Choosing the product… |
| Preparo la stima… | Preparing the estimate… |
| Annulla | Cancel |
| OK | OK |
| No | No |
| Rimuovi | Remove |
| Rimosso | Removed |
| Ripristina | Restore |
| OK, registra %lld | OK, log %lld |
| %lld alimenti · %lld kcal | %lld foods · %lld kcal |
| Porzione ipotizzata | Assumed portion |
| Altre proposte per "%@" | Other matches for "%@" |
| Nessun'altra proposta | No other matches |
| Cerca ancora | Search again |
| Precisa (facoltativo) | Refine (optional) |
| Cerca | Search |
| Stima comunque | Estimate anyway |
| Cerca a mano | Search manually |
| Riprova | Retry |
| Stima | Estimate |
| Stima: valori stimati da Claude | Estimate: values estimated by Claude |
| Non trovato su YAZIO né Open Food Facts: valori stimati | Not found on YAZIO or Open Food Facts: estimated values |
| Non trovato su Open Food Facts: valori stimati | Not found on Open Food Facts: estimated values |
| Una fonte non ha risposto: niente stima automatica. | A source did not answer: no automatic estimate. |
| Libreria | Library |
| Registrato in %@ · %@ | Logged in %@ · %@ |
| Restano %lld kcal per %@ | %lld kcal left for %@ |
| Oltre di %lld kcal per %@ | %lld kcal over for %@ |
| Obiettivo non impostato | No target set |
| Chiudi | Close |
| Aggiungi altro | Add more |
| Fatto | Done |
| Password del bridge non valida | Bridge password not accepted |
| Assistente non raggiungibile | Assistant not reachable |
| Assistente non riuscito | Assistant failed |
| Nessun alimento riconosciuto | No food recognised |
| Non riconosciuto: inquadra il codice a barre o la tabella | Not recognised: frame the barcode or the nutrition table |
| Inquadra il codice a barre | Frame the barcode |
| Inquadra un codice a barre, una tabella o un piatto | Frame a barcode, a nutrition table or a plate |
| Fotografa la confezione | Take a photo of the package |
| Analizzo la foto… | Analysing the photo… |
| Importa foto | Import photo |
| Scatta foto | Take photo |
| Fotocamera non disponibile | Camera not available |
| Chiedi a Claude con una foto | Ask Claude with a photo |
| Assistente Claude | Claude assistant |
| Usa Claude | Use Claude |
| Indirizzo del server | Server address |
| Password | Password |
| Password salvata | Password saved |
| Cambia | Change |
| Verifica | Check |
| Connessione riuscita | Connection successful |
| L'indirizzo deve iniziare con https:// | The address must start with https:// |
| Indirizzo non valido | Invalid address |
| Il testo e le foto delle richieste vengono inviati al tuo server e da lì ad Anthropic (Claude). Le foto non vengono salvate. | The text and photos of your requests are sent to your server and from there to Anthropic (Claude). Photos are not stored. |
| Apri la fotocamera | Open the camera |
| Apre Svotao sulla fotocamera per codici a barre, etichette e piatti. | Opens Svotao on the camera for barcodes, labels and plates. |
| Sostituisci alimento | Replace food |
| porzione stimata | estimated portion |
| Attivo | On |

"Modifica valori" already exists (`SvotaoAction.editValues`).

## 10. VoiceOver and accessibility identifiers

| Element | Accessibility label | Identifier |
|---|---|---|
| Message action | Chiedi a Claude (value "Attivo" when selected) | `addFood.message` (keyboard mirror: `addFood.message.keyboard`) |
| Camera action | Fotocamera | `addFood.camera` |
| Meal menu | Pasto: <meal> (existing) | `addFood.meal` |
| Mode header close | Esci da Chiedi a Claude | `assistant.mode.close` |
| Thinking | <stage label> | `assistant.thinking` |
| Thinking cancel | Annulla | `assistant.cancel` |
| Card *n* | "<name>, <source or Stima>, <portion>, <kcal> kcal" (combined) | `assistant.card.<n>` |
| Card OK / No | OK / No | `assistant.card.<n>.ok`, `assistant.card.<n>.no` |
| Portion | Porzione: <portion>, modifica | `assistant.card.<n>.portion` |
| Meal and day | Pasto e giorno: <meal>, <day> | `assistant.card.<n>.when` |
| Remove / Restore | Rimuovi / Ripristina | `assistant.card.<n>.remove`, `assistant.card.<n>.restore` |
| Stima comunque | Stima comunque | `assistant.card.<n>.estimate` |
| Cerca ancora | Cerca ancora | `assistant.card.<n>.searchAgain` |
| Cerca a mano | Cerca a mano | `assistant.card.<n>.manual` |
| Riprova | Riprova | `assistant.retry` (per card: `assistant.card.<n>.retry`) |
| Alternative *m* of card *n* | "<name>, <source>, <kcal> kcal" | `assistant.card.<n>.alt.<m>` |
| Multi-food OK | OK, registra <count> | `assistant.multi.ok` |
| Logged recap | combined summary | `assistant.recap` |
| Logged recap actions | Annulla / Aggiungi altro / Fatto | `assistant.recap.undo`, `assistant.recap.addMore`, `assistant.recap.done` |
| Inline note | message text (announced) | `assistant.note` |
| Inline note dismiss | Chiudi | `assistant.note.dismiss` |
| Source badge | Fonte: Libreria / YAZIO / Open Food Facts | `badge.source` |
| Stima badge | Stima: valori stimati da Claude | `badge.estimate` |
| Camera shutter / import / close | Scatta foto / Importa foto / Chiudi | `camera.shutter`, `camera.import`, `camera.close` |
| Settings switch / address / password / verify | Usa Claude / Indirizzo del server / Password / Verifica | `settings.assistant.enabled`, `.address`, `.password`, `.verify` |
| Entry editor actions | Modifica valori / Sostituisci alimento | `entryEdit.editValues`, `entryEdit.replaceFood` |

**Accessibility rules** (FR-043): every card stacks vertically at accessibility text sizes and numbers never truncate (they wrap; macro values move to a second line); tap targets ≥ 44 × 44 pt; Reduce Motion removes card transitions and the thinking animation; the Stima and source badges always carry text or a label, never colour alone; light and dark appearance with system colours only; inline notes are announced (`InlineFeedback` already posts an announcement).
