# Contract: actions, symbols and labels (`SvotaoAction`)

FR-013, FR-014, FR-015, FR-017. Every icon button in the app is built from this table through the `SvotaoAction` enum (research R9). The label is the VoiceOver name, the Large Content Viewer title, and the text shown next to the icon at accessibility text sizes. A new action needs a row here first.

| Action | SF Symbol | Italiano | English | Shown as |
|---|---|---|---|---|
| add | `plus` | Aggiungi | Add | icon |
| addToMeal | `plus` | Aggiungi a {pasto} | Add to {meal} | icon (meal header) |
| delete | `trash` | Elimina | Delete | icon (swipe, menu: text) |
| edit | `pencil` | Modifica | Edit | icon |
| duplicate | `plus.square.on.square` | Duplica | Duplicate | menu item |
| move | `arrow.right.square` | Sposta… | Move… | menu item |
| copyFromDay | `doc.on.doc` | Copia da un altro giorno | Copy from another day | menu item |
| scanBarcode | `barcode.viewfinder` | Scansiona codice a barre | Scan barcode | icon |
| scanLabel | `text.viewfinder` | Scansiona etichetta | Scan label | icon |
| describeMeal | `text.bubble` | Descrivi il pasto | Describe meal | icon |
| manualEntry | `square.and.pencil` | Inserisci a mano | Enter manually | menu item / empty state |
| recipes | `fork.knife` | Ricette | Recipes | menu item / empty state |
| search | `magnifyingglass` | Cerca | Search | field |
| favourite | `star` / `star.fill` | Preferito / Togli dai preferiti | Favourite / Remove favourite | icon |
| share | `square.and.arrow.up` | Condividi | Share | icon |
| close | system close button (`xmark`) | Chiudi | Close | icon |
| water | `drop.fill` | Acqua | Water | icon + amount |
| waterAdd | `plus` | Aggiungi {n} ml | Add {n} ml | icon + amount |
| more | `ellipsis` (circle) | Altro | More | icon (menu) |
| previousDay | `chevron.left` | Giorno precedente | Previous day | icon |
| nextDay | `chevron.right` | Giorno successivo | Next day | icon |
| today | — | Oggi | Today | text (no recognised symbol, FR-015) |
| calendar | — | the day title itself | the day title itself | title button |
| info | `info.circle` | Informazioni | More info | icon |
| undo | `arrow.uturn.backward` | Annulla eliminazione | Undo delete | icon + text in banner |
| logWeight | `scalemass` | Registra peso | Log weight | icon |
| editValues | `slider.horizontal.3` | Modifica valori | Edit values | text button (rare) |
| updateFromSource | `arrow.triangle.2.circlepath` | Aggiorna valori | Update values | text button |
| register | — | Registra | Log | prominent text (confirmation action) |
| save | — | Salva | Save | prominent text |
| cancel | — | Annulla | Cancel | text, only where changes would be discarded |

## Status symbols (not actions)

| Meaning | Symbol | Colour role | Italiano / English (VoiceOver) |
|---|---|---|---|
| over target | `exclamationmark.circle.fill` | `warning` | oltre l'obiettivo / over target |
| missing or inconsistent values | `exclamationmark.triangle` | `warning` | da controllare / needs checking |
| AI estimate | `questionmark.circle` | secondary | stima / estimate |
| offline | `wifi.slash` | secondary | offline |
| saved food | `checkmark.circle` (small) | secondary | salvato / saved |
| source OFF | text tag "OFF" | secondary | Open Food Facts |
| source YAZIO | text tag "YAZIO" | secondary | YAZIO (fonte non ufficiale / unofficial source) |

## Colour roles (FR-033, audit A-16)

| Role | Value | Used for |
|---|---|---|
| `warning` | system yellow, with a symbol | over target, values to check |
| `destructive` | system red | destructive buttons only |
| `accent` | app tint | primary actions |
| ring colours | `contracts/ui-flows.md › Day header` | the four nutrients, and nothing else |

Orange is no longer used as a meaning by itself.
