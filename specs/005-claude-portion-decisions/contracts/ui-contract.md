# Contract: portion states on the assistant cards (UI)

**Feature**: 005 | **Spec**: [../spec.md](../spec.md) | **Research**: R5, R8, R9, R11 | **Base contract**: [004 UI contract](../../004-claude-meal-assistant/contracts/ui-contract.md)

Reuses 004's card styling: inset cards, system blue as the only accent, SF Symbols, `SvotaoButton` and `InlineFeedback`. No new screen. Italian is the source language, English is the translation. Existing identifiers (`assistant.card.<i>`, `.portion`, `.estimate`, `.error`, `.retry`, `.manual`, `.when`) are unchanged.

## 1. Thinking state

New stage label while Claude decides portions:

| Stage | Italian | English |
|---|---|---|
| `decidingPortions` | Decido le porzioni… | Working out portions… |

Same row layout and Annulla as 004 section 3. With Reduce Motion the indicator is static.

## 2. Card portion states

| State | Portion row | Assumed marker | Reason line | Calories and macros | OK |
|---|---|---|---|---|---|
| Decided from a serving | "2 fette (14 g)" | none | shown | for 14 g | enabled |
| Decided, estimated weight | "1 pezzo (300 g)" | "Porzione ipotizzata" | shown | for 300 g | enabled |
| Stated by the user | "80 g" | none | none | for 80 g | enabled |
| Busy (single-food decision after an alternative pick) | spinner and "Calcolo la porzione…" | none | none | "—" | disabled |
| Portion to set | "Porzione da impostare" | none | fallback note | "—" | disabled |
| After the user edits | "250 g" | none | none | for 250 g | enabled |

The portion row is the existing editor button; it opens the editor in every state, including portion to set (FR-010). The portion section, including the portion-to-set control and its weight field, appears only for a food in the proposed or estimate state with no portion; in the alternatives state, and in busy or error states without a chosen record, no portion section is shown, and after an alternative is picked the busy row and then the decided portion or the portion-to-set control take its place. In portion to set the editor opens expanded the first time the card appears, with the weight field focused and no prefilled value; the autofocus happens only in that state, which is never shown for a food in the alternatives state, so the refine field of the same food is never covered.

### Reason line

```text
┌──────────────────────────────────────────────────────┐
│ Panino kebab                           yazio         │
│ 1 pezzo (300 g)                                   ›  │
│ Porzione ipotizzata                                  │
│ un panino kebab medio, circa 300 g                   │
│ 645 kcal   P 33   C 72   G 24                        │
└──────────────────────────────────────────────────────┘
```

- Text style `.caption`, secondary color, up to 3 lines, shown below the assumed marker (or below the portion row when not assumed).
- Language is the one Claude answered in; the app does not translate it.
- Hidden after the user edits the portion.

### Portion to set note

| Fallback | Italian | English |
|---|---|---|
| `bridgeUnavailable` | Non ho potuto chiedere la porzione a Claude. Inserisci tu il peso. | I could not ask Claude for the portion. Enter the weight yourself. |
| `invalidAnswer` | Claude non ha dato una porzione valida. Inserisci tu il peso. | Claude did not give a valid portion. Enter the weight yourself. |
| none (no decision yet) | Inserisci il peso della porzione. | Enter the weight of the portion. |

Shown with `InlineFeedback` at the reason line's position.

## 3. Multi-food recap

Each row uses the same states in compact form: portion text, assumed marker (caption), reason (caption, 2 lines) and a "Porzione da impostare" row in the warning style. The OK button of the recap is disabled while any kept row needs a portion or is busy. Removing such a row (Rimuovi) re-enables OK. Estimate rows follow the same rows.

## 4. Editing

- Units offered: g, ml, and serving only when the chosen record declares servings, as in 004. For a decided piece the editor also offers "pezzo"/"piece" scaled by the decided per-unit weight.
- Saving a value sets `portionAssumed` false, clears the reason and the fallback and updates calories and macros at once.
- The weight field accepts only numbers greater than 0 and at most 5000; a rejected value shows the `FieldError` message "Inserisci un peso tra 1 e 5000" / "Enter a weight between 1 and 5000" and does not change the card.

## 5. Accessibility

| Element | Identifier | VoiceOver label |
|---|---|---|
| Portion row | `assistant.card.<i>.portion` | "Porzione: 1 pezzo, 300 grammi, ipotizzata, modifica" |
| Assumed marker | `assistant.card.<i>.portionAssumed` | "Porzione ipotizzata" |
| Reason line | `assistant.card.<i>.portionReason` | "Motivo della porzione: <reason>" |
| Portion to set note | `assistant.card.<i>.portionToSet` | the note text |
| Busy row | `assistant.card.<i>.portionBusy` | "Calcolo la porzione" |
| Weight field in the editor | `assistant.card.<i>.portion.field` | "Peso in grammi" |
| Recap OK | existing recap OK identifier | when disabled for a missing portion, value "Manca una porzione" |

Dynamic Type up to AX5: the reason wraps and the portion row keeps a 44 pt minimum height. Assumed marker and reason are text, not color-only. The disabled OK exposes why through its accessibility value.

## 6. Strings (Localizable.xcstrings)

| Italian (key) | English |
|---|---|
| Decido le porzioni… | Working out portions… |
| Porzione da impostare | Portion to set |
| Porzione ipotizzata | Assumed portion (exists; keep) |
| Calcolo la porzione… | Working out the portion… |
| Non ho potuto chiedere la porzione a Claude. Inserisci tu il peso. | I could not ask Claude for the portion. Enter the weight yourself. |
| Claude non ha dato una porzione valida. Inserisci tu il peso. | Claude did not give a valid portion. Enter the weight yourself. |
| Inserisci il peso della porzione. | Enter the weight of the portion. |
| Inserisci un peso tra 1 e 5000 | Enter a weight between 1 and 5000 |
| Manca una porzione | A portion is missing |
