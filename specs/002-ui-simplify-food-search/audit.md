# Design review: Svotao (iOS, SwiftUI) — audit HIG dell'intera app

**Data**: 2026-12-16 · **Metodo**: skill `apple-design` (Review mode + Code audit), lettura del codice sorgente di tutte le schermate in `apps/svotao-ios/Svotao/Features/`. Linee guida citate dai file in `.agents/skills/apple-design/references/hig/` (letti, non a memoria).

**Limiti**: audit sul codice, senza screenshot né simulatore. Il contrasto non è calcolato (l'app usa colori di sistema, quindi il rischio è basso). Dynamic Type alle taglie di accessibilità, dark mode e VoiceOver vanno verificati sul simulatore durante l'implementazione. Le voci marcate *(da verificare)* sono probabili ma non confermate dal codice da solo.

## Summary

Svotao è costruita interamente con componenti di sistema (List, Form, searchable, ContentUnavailableView, swipe actions), e questo la tiene "a casa" su iOS. Ma l'app è organizzata come una raccolta di funzioni, non intorno al compito principale: **registrare cosa ho mangiato**. Cercare un alimento richiede 2 livelli di menu, la ricerca online parte solo su richiesta esplicita, e loggare un prodotto online passa per un form di 9 campi e una seconda schermata. Il diario mostra 8 righe di azioni anche in un giorno vuoto. Manca del tutto l'inglese, richiesto da 001.

**Valutazione: Needs work** (0 Critical, 9 High).

**Tesi del design**: assente. Non c'è un elemento per cui l'app si ricordi; l'intestazione del giorno (kcal rimanenti) è il candidato naturale (vedi Craft notes).

### Baseline in tocchi (dal codice attuale)

| Compito | Percorso attuale | Tocchi |
|---|---|---|
| Loggare un alimento salvato cercandolo | tab Aggiungi → "Cerca alimento" → (digita) → risultato → "Registra" | 4 + testo |
| Loggare un alimento trovato online | tab Aggiungi → "Cerca alimento" → (digita) → "Cerca online"/Invio → risultato → "Registra" (form prodotto) → "Registra" (quantità) | 6 + testo |
| Loggare per codice a barre (prodotto nuovo) | tab Aggiungi → "Scansiona codice a barre" → (inquadra) → "Registra" → "Registra" | 4 |
| Aggiungere a un pasto preciso dal diario | riga "Aggiungi" del pasto → "Cerca alimento" → … | come sopra |
| Acqua, quantità libera | "…" → (digita in un alert) → "Aggiungi" | 2 + testo |
| Peso | tab Progressi → bilancia → (digita) → "Salva" | 3 + testo |

## Improvements

Nessun finding Critical.

### High

- **A-01 — Grafico calorie senza legenda, nessun riepilogo per i grafici**
  - **What**: il grafico calorie distingue kcal mangiate (barre `.blue`) e obiettivo (linea `.orange`) per forma e colore, ma nulla dice quale sia l'obiettivo: niente legenda, etichetta o annotazione (`Progress/ProgressScreen.swift:80-95`). Swift Charts crea elementi VoiceOver per ogni barra dai `.value`, ma né questo né il grafico del peso (`ProgressScreen.swift:60-71`) ha un riepilogo (media, andamento) *(lettura per barra da verificare sul simulatore)*.
  - **Why**: `accessibility.md › Vision`: "Convey information with more than color alone." `charting-data.md › Best practices`: "Make every chart in your app accessible." `charting-data.md › Designing effective charts`: "Aid comprehension by adding descriptive text to the chart."
  - **Fix**: linea obiettivo con etichetta diretta ("Obiettivo 2.000") o legenda; `accessibilityChartDescriptor` con riepilogo ("Media 1.850 kcal, obiettivo 2.000") su entrambi i grafici.

- **A-02 — "Aggiungi" è un tab che esegue un'azione**
  - **What**: il terzo tab è un `Color.clear` che intercetta la selezione, rimette il tab precedente e apre un foglio (`Diary/RootView.swift:25-37`).
  - **Why**: `tab-bars.md › Best practices`: "Use a tab bar to support navigation, not to provide actions." `search-fields.md › Search as a tab` prevede un tab di ricerca con "button appearance" che apre subito il campo e la tastiera e poi riporta al tab precedente: è esattamente il comportamento voluto, ma fatto col componente previsto.
  - **Fix**: togliere il finto tab e dare all'aggiunta un punto d'ingresso previsto dal sistema che apra direttamente la ricerca unica (A-04). Decisione (spec FR-021): niente quarto tab; si aggiunge dal "+" nell'intestazione di ogni pasto e dal "+" nella barra del diario.

- **A-03 — La ricerca online parte solo su richiesta**
  - **What**: Open Food Facts viene interrogato solo con Invio o il pulsante "Cerca online" (`FoodSearch/FoodSearchView.swift:7`, `:33`, `:80-85`); ogni carattere digitato azzera i risultati online (`:35-41`); le pagine successive richiedono "Carica altri" (`:101-108`).
  - **Why**: `search-fields.md › Best practices`: "If possible, start search immediately when a person types."
  - **Fix**: ricerca online automatica dopo una breve pausa di digitazione (da 2 caratteri), risultati aggiunti man mano, pagina successiva caricata a fine lista.

- **A-04 — La ricerca è sepolta sotto un menu di 6 voci**
  - **What**: per cercare bisogna aprire il foglio "Aggiungi" e scegliere tra 6 voci (etichetta, codice a barre, cerca, descrivi, a mano, ricette) (`FoodSearch/AddEntrySheet.swift:16-38`). Prima ancora di vedere un alimento si deve decidere *come* aggiungerlo.
  - **Why**: `searching.md › Best practices`: "If search is important, give it a primary position in your app or view." `layout.md › Visual hierarchy`: "Use progressive disclosure to make layouts cleaner."
  - **Fix**: una sola schermata "Aggiungi" che *è* la ricerca: campo attivo con tastiera aperta, preferiti e recenti sotto, e accanto al campo azioni a icona per codice a barre, etichetta e descrizione; "Inserisci a mano" e "Ricette" dallo stato vuoto e da un menu.

- **A-05 — Risultati divisi per fonte**
  - **What**: sezioni separate "Nella tua libreria" e "Open Food Facts" (`FoodSearchView.swift:63-65`, `:109-110`), con un messaggio "nessun alimento nella libreria corrisponde" anche quando online ci sono risultati (`:57-61`).
  - **Why**: `search-fields.md › Best practices`: "Simplify search results. Provide the most relevant search results first."
  - **Fix**: un'unica lista ordinata per rilevanza, libreria prima, fonte come piccolo marcatore sulla riga.

- **A-06 — Loggare un prodotto online richiede un form completo e una seconda schermata**
  - **What**: toccare un risultato online apre un form modificabile con nome, marca, 9 campi nutrizionali e porzione (`FoodSearch/RemoteProductView.swift:55-84`); "Registra" salva e apre una seconda schermata con quantità e pasto (`:94-96` → `AddEntrySheet.swift:48-103`), con un secondo "Registra".
  - **Why**: `layout.md › Visual hierarchy`: progressive disclosure; principio *Simplicity* in `design-principles.md` ("Has every element earned its place?").
  - **Fix**: una sola schermata di registrazione: quantità, unità, pasto, riepilogo valori, "Registra". I valori si modificano solo da "Modifica valori" o quando mancano dati.

- **A-07 — Il diario è affollato di azioni**
  - **What**: ogni pasto ha due righe d'azione, "Aggiungi" e "Copia da un altro giorno" (`Diary/DiaryDayView.swift:46-49`, `Diary/CopyMealView.swift:110-112`): 8 righe d'azione in ogni giorno, anche vuoto. Prima dei pasti possono comparire anche "Suggerimenti" e "Da confermare" con pulsanti dentro le righe (`DiaryDayView.swift:32-33`, `Recurring/RecurringCardsSection.swift:70-87`).
  - **Why**: `layout.md › Visual hierarchy`: "Order content by relative importance." `lists-and-tables.md › Content`: "Keep item text succinct."
  - **Fix**: "+" nell'intestazione di ogni pasto (aggiunge a quel pasto), copia in un menu contestuale; suggerimenti e ricorrenti in una riga compatta con tocco singolo e swipe per saltare.

- **A-08 — Manca l'inglese**
  - **What**: `Resources/Localizable.xcstrings` contiene 1 chiave e 0 localizzazioni inglesi. Diverse stringhe sono `String` Swift costruite a mano e non verranno mai estratte: nomi dei giorni (`Recurring/RecurringCardsSection.swift:8`, `:17`), messaggio d'errore dei ricorrenti (`:123`), dettaglio delle righe di ricerca (`FoodSearchView.swift:178`, `:198`, `:201`).
  - **Why**: 001 FR-030 (italiano e inglese). `layout.md › Adaptability`: "Preview your app on multiple devices, using different size classes, localizations, and text sizes."
  - **Fix**: catalogo completo IT/EN, nomi dei giorni dal `Calendar`/`DateFormatter`, stringhe composte con interpolazione localizzata.

- **A-09 — Il testo sulla privacy diventerà falso**
  - **What**: "L'unica connessione è la ricerca di prodotti su Open Food Facts" (`Settings/AboutView.swift:11-12`). Con YAZIO attivo di default (FR-012) non è più vero.
  - **Why**: principio *Responsibility* in `design-principles.md` ("Are permissions, data use, and intent transparent?").
  - **Fix**: elencare entrambe le fonti e cosa ricevono; citare YAZIO come fonte non ufficiale.

### Medium

- **A-10 — Quantità d'acqua libera inserita in un alert** (`Diary/DiaryComponents.swift:89-96`). `alerts.md › Content`: "include a text field only if you need people's input to resolve the situation." Fix: menu di quantità rapide (150/250/500 ml) e campo in un piccolo foglio a detent medio.
- **A-11 — Eliminazioni senza annulla**: swipe "Elimina" sulle voci del diario (`DiaryDayView.swift:41-43`), "Elimina voce" (`DiaryComponents.swift:144-147`), pasti ricorrenti (`Recurring/RecurringMealList.swift:42`). `alerts.md › Best practices`: niente alert per azioni comuni annullabili; `undo-and-redo.md › Best practices`: "Show the results of an undo or redo." Fix: annulla subito disponibile dopo l'eliminazione (barra o shake-to-undo), nessun alert.
- **A-12 — Errori lontani dal problema**: testo rosso in fondo ai form (`AddEntrySheet.swift:78`, `DiaryComponents.swift:149`, `RemoteProductView.swift:83`, `FoodFormView.swift:153`, `Recipes/RecipeEditorView.swift:86`, `Recipes/RecipeLogView.swift:49`). `writing.md › Best practices`: "display it as close to the problem as possible." Fix: errore sotto il campo interessato; errori di salvataggio come feedback nella barra.
- **A-13 — Navigazione tra giorni affollata**: due frecce più un DatePicker compatto nella barra in alto a destra, titolo con data estesa (`DiaryDayView.swift:60-68`). `toolbars.md › Titles`: "keep the title under 15 characters"; `toolbars.md › Best practices`: "Choose items deliberately to avoid overcrowding." Fix: titolo breve ("Oggi", "Ieri", "lun 14 dic") che apre il calendario, frecce piccole accanto al titolo (decisione spec FR-030: niente swipe tra giorni, per non scontrarsi con le swipe actions delle voci); un pulsante "Oggi" solo quando non si è su oggi.
- **A-14 — "Modifica voce" mescola modifica, sposta e copia**: gli stessi selettori di giorno e pasto servono sia a salvare (= spostare) sia a "Copia nel giorno e pasto scelti" (`DiaryComponents.swift:119-147`). `writing.md › Best practices`: "Be action oriented." Fix: la schermata modifica solo quantità e pasto; "Duplica" e "Sposta in…" nel menu contestuale della voce.
- **A-15 — Testi esplicativi lunghi**: formula Mifflin-St Jeor in onboarding (`Onboarding/OnboardingFlow.swift:174-181`), piè di sezione di più righe (`OnboardingFlow.swift:91`, `:107`, `:128`; `Settings/RemindersSettingsView.swift:61`; `Settings/DataPortabilityView.swift:36`, `:44`; `Recurring/RecurringMealEditor.swift:63`; `Progress/WeightEntryView.swift:35`; `Assistant/AssistantView.swift:132`; `BarcodeScan/BarcodeScanView.swift:162`, `:178`; `RemoteProductView.swift:114`). `layout.md › Visual hierarchy`: progressive disclosure. Fix: una riga al massimo; il dettaglio dietro un pulsante info. Restano integrali i testi su privacy, permessi Salute, cancellazione totale e "non è un consiglio medico".
- **A-16 — L'arancione significa quattro cose**: stima (`DiaryDayView.swift:93`), avvisi (`FoodFormView.swift:92`, `Settings/TargetsView.swift:50`), valori mancanti (`RemoteProductView.swift:71`), linea obiettivo (`ProgressScreen.swift:92`). `color.md › Best practices`: "Avoid using the same color to mean different things." Fix: un ruolo per colore (avviso = giallo/arancio di sistema con simbolo; obiettivo = stile neutro tratteggiato).
- **A-17 — Barre dei macro bloccate all'obiettivo**: `ProgressView(value: min(value, goal))` non mostra lo sforamento (`DiaryComponents.swift:58`). Fix: indicatore di sforamento (barra piena + simbolo e testo "oltre di 12 g").
- **A-18 — Materiale nel livello dei contenuti**: la card proposta obiettivo usa `.regularMaterial` dentro una List (`Progress/TargetProposalCard.swift:42`). `liquid-glass.md`: vetro e sfocature solo sul livello funzionale flottante. Fix: sezione di lista normale con pulsante prominente.
- **A-19 — Etichette di chiusura incoerenti**: "Chiudi" (`AddEntrySheet.swift:42`, `AssistantView.swift:91`, `RecipeEditorView.swift:177`), "Annulla" (`DiaryComponents.swift:154`, `CopyMealView.swift:83`), "Fine" (`DataPortabilityView.swift:248`). `toolbars.md › Navigation`: "Use the standard Back and Close buttons." `writing.md › Best practices`: "Build language patterns." Fix: pulsante di chiusura di sistema (simbolo ×) per i fogli senza modifiche; "Annulla" solo dove si scartano modifiche.
- **A-20 — Pulsanti dentro le righe dei ricorrenti**: "Conferma" e "Salta" in ogni card (`RecurringCardsSection.swift:81-86`). `lists-and-tables.md › Best practices`: feedback di selezione. Fix: tocco sulla riga = conferma, swipe = salta.

### Low

- **A-21 — Testo "Collega ad Salute"** (`Settings/HealthSettingsView.swift:18`) → "Collega a Salute".
- **A-22 — Stato vuoto con riferimento spaziale**: "Registrala con il pulsante in alto" (`ProgressScreen.swift:57`). `writing.md › Best practices`: "Provide clear next steps on any blank screens." Fix: ContentUnavailableView con pulsante "Registra peso".
- **A-23 — Misure fisse**: icona di scatto `.font(.system(size: 56))` (`LabelScan/LabelScanView.swift:166`) e campo grammi `frame(width: 90)` (`RecipeEditorView.swift:71`). `typography.md › Supporting Dynamic Type`: "Make sure your app's layout adapts to all font sizes." *(da verificare alle taglie AX)*
- **A-24 — Colori di sistema fissi per significato**: stella `.yellow` (`FoodSearchView.swift:164`), goccia `.blue` (`DiaryComponents.swift:80`). `color.md › System colors`. Basso rischio; allinearli ai ruoli di A-16.

## Craft notes

- **Point of view (High)**: nessuno. Ogni schermata è una lista di impostazioni; il diario non ha un elemento che si ricordi. La scelta giusta per un'utility quotidiana è la calma, ma va spesa in un punto: l'**intestazione del giorno** (kcal rimanenti e macro) è l'elemento firma naturale. Tutto il resto, silenzioso.
- **Una cosa da togliere**: le righe "Aggiungi"/"Copia" sotto ogni pasto (A-07) e il menu del foglio Aggiungi (A-04). Togliere quei due livelli è la semplificazione più grande dell'app.
- **Testo**: le etichette sono chiare ma lunghe e spesso ridondanti con il simbolo accanto ("Scansiona codice a barre" + `barcode.viewfinder`). Nelle azioni ricorrenti basta il simbolo con etichetta per VoiceOver; nelle azioni rare resta il testo breve (`buttons.md › Content`: "Consider using text when a short label communicates more clearly than an icon.").

## What works

- Componenti di sistema ovunque: `List`, `Form`, `searchable`, `swipeActions`, `ContentUnavailableView` (`BarcodeScanView.swift:52`, `RecipeListView.swift:30`, `RecurringMealList.swift:15`). Da tenere.
- Tab bar con SF Symbols ed etichette di una parola (`RootView.swift:20-29`); FR-013a la conserva.
- Molti pulsanti solo icona hanno già un'etichetta VoiceOver (`DiaryDayView.swift:64`, `:67`; `DiaryComponents.swift:90`; `RecipeListView.swift:61`; `RecurringMealList.swift:54`; `LabelScanView.swift:169`).
- Cifre `monospacedDigit` per i valori che cambiano; intestazione del giorno combinata per VoiceOver (`DiaryComponents.swift:42`).
- Cancellazione totale a due passi con scelta esplicita su Salute (`EraseAllView.swift:43-59`); nessuna voce AI salvata senza conferma.

## Platform notes

- iOS 27 su iPhone Air: tab bar e toolbar sono già su Liquid Glass di sistema; non servono sfondi personalizzati. L'overlay dello scanner (`BarcodeScanView.swift:100`) è livello funzionale: va bene.
- Nessun layout dipende dal dispositivo; resta da verificare il comportamento alle taglie di accessibilità (A-23).

## Copy pass (002, US4)

Sweep T067 over `Svotao/Features/` and `Svotao/App/` (Diary, Suggestions, RecurringCardsSection and LogFoodScreen excluded). Build: `BUILD SUCCEEDED` for the generic iOS Simulator.

| Screen | File | Changes |
|---|---|---|
| Ricette (lista) | `Features/Recipes/RecipeListView.swift` | "+" icon-only button now `SvotaoButton(.add)`, VoiceOver label "Nuova ricetta" kept; removed hard-coded `.tint(.blue)` on the swipe "Modifica" action (A-24). |
| Importazione completata | `Features/Settings/DataPortabilityView.swift` | "Fine" replaced by the system close button `SvotaoButton(.close, role: .close)`: the summary has no edits (A-19). |
| Assistente, non disponibile | `Features/Assistant/AssistantAvailability.swift` | Alternatives line shortened to one line: "Puoi comunque registrare con etichetta, codice a barre o a mano." |
| Onboarding, obiettivo | `Features/Onboarding/OnboardingFlow.swift` | Floor note shortened to one line: "Sotto 1200 kcal il target viene portato a 1200. Lo cambi in Impostazioni, Obiettivi." |
| Progressi, proposta obiettivo | `Features/Progress/TargetProposalCard.swift` | Message shortened: "Negli ultimi 21 giorni: X kg a settimana, obiettivo Y kg." |

Kept on purpose: "Annulla" where edits are discarded (recipe, recurring meal and weight editors; import preview); "Cancella tutti i dati" keeps `.red` (destructive navigation entry, no button role); privacy, Health, erase-all, ODbL and YAZIO notices stay at full length.

## Re-audit (2026-12-16, dopo 002)

**Metodo**: skill `apple-design` (Review + Code audit), lettura del codice modificato in `apps/svotao-ios/Svotao/` e degli screenshot in `reaudit/`. Screenshot guardati uno per uno: light-default 01-06, 08, 09, 10; light-ax 03, 04, 08, 09, 10, 12, 17; dark-default 03; dark-ax 10. Gli altri (Backup, Salute, Reset, Debug, Promemoria, Obiettivi, Peso, ricette, in dark e AX) non sono stati aperti uno a uno: li considero con lo stesso layout di quelli visti, ma non è verificato. L'onboarding e lo scanner a camera non hanno screenshot (simulatore senza fotocamera, onboarding già superato): per quelli vale solo la lettura del codice.

**Ambito (decisione dell'utente, 2026-12-16)**: la ricostruzione del diario (US3: `DiaryDayView`, `DiaryComponents`, `CopyMealView`, blocco suggerimenti/ricorrenti, riga acqua, intestazione del giorno, azioni sulle voci) e l'inglese (US6) sono stati saltati. I rilievi che li riguardano sono marcati "Rinviato — fuori ambito per scelta dell'utente (US3/US6)" e non contano come fallimenti aperti. Conseguenza visibile: il diario (screenshot 01) è ancora quello vecchio, con le righe "Aggiungi" e "Copia da un altro giorno" sotto ogni pasto; `DayRings.swift` e `UndoBanner.swift` esistono in `DesignSystem/` ma nessuna schermata in `Features/` li usa.

**Limite di T075**: Accessibility Inspector e passata VoiceOver non sono stati eseguiti (non posso). Ho fatto una revisione di accessibilità a livello di codice e di screenshot (etichette, tratti, elementi combinati, Dynamic Type nelle immagini AX, contrasto). Va ancora fatta a mano, vedi "Da fare a mano".

### 1. Stato dei rilievi A-01 … A-24

| ID | Severità originale | Stato | Evidenza | Nota |
|---|---|---|---|---|
| A-01 | Alto | Risolto | `Progress/ProgressScreen.swift:99-102`, `:125-131`, `:136-140`, `:170-236`; screenshot light-default/10 ("Obiettivo 2172", linea tratteggiata neutra) | Etichetta diretta sulla linea obiettivo, `accessibilityChartDescriptor` con riepilogo su entrambi i grafici. Restano problemi visivi nuovi, vedi N-02 e N-05. |
| A-02 | Alto | Risolto | `Diary/RootView.swift:17-27` (3 tab reali, nessun `Color.clear`) | L'aggiunta passa da `AddFoodSheet`. |
| A-03 | Alto | Risolto | light-default/03: dopo "yog" compaiono risultati OFF e YAZIO senza Invio; `FoodSearch/AddFoodSheet.swift:95-97`, `SearchResultsList.swift:122-126` (pagina successiva a fine lista) | |
| A-04 | Alto | Risolto | light-default/02: campo attivo con tastiera, "Recenti", barra in basso con scansione e descrizione, menu "Altro" (05); `AddFoodSheet.swift:51-75` | Tocchi per un alimento salvato: Aggiungi, digita, riga, Registra. |
| A-05 | Alto | Risolto | light-default/03: una sola lista; marcatori di fonte `SearchResultsList.swift:262-288` | Biblioteca prima, poi online. Marcatori incoerenti, vedi N-07. |
| A-06 | Alto | Risolto | light-default/04: una sola schermata "Registra" con quantità, pasto, valori; `FoodSearch/LogFoodScreen.swift:77-143`; "Modifica valori" solo per i prodotti remoti `:127-138` | |
| A-07 | Alto | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | light-default/01 | Il diario ha ancora 8 righe d'azione. |
| A-08 | Alto | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | — | Inglese (US6) non fatto. |
| A-09 | Alto | Risolto | `Settings/AboutView.swift:17-18`, `:29-30`; light-ax/17 (testo privacy leggibile e a capo) | OFF e YAZIO elencati con cosa ricevono; YAZIO "fonte non ufficiale" e come disattivarla. |
| A-10 | Medio | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | light-default/01 (riga Acqua con "+250 ml" e "…") | `DiaryComponents.swift:89-96`. |
| A-11 | Medio | Aperto (parte in ambito); diario Rinviato (US3) | `Recipes/RecipeListView.swift:52`, `Recurring/RecurringMealList.swift:41`: swipe di eliminazione senza annulla; `DesignSystem/UndoBanner.swift` esiste ma nessuna schermata lo usa | Il componente c'è ma non è collegato nemmeno nelle liste che erano in ambito. Vedi N-09. |
| A-12 | Medio | Parziale | Errori sotto il campo con `FieldError`: `FoodFormView.swift:110`, `:170`, `:173`; `LogFoodScreen.swift:109`; `WeightEntryView.swift:28`; `RecipeEditorView.swift:62`, `:75`. Errori di salvataggio: `inlineFeedback` (`DesignSystem/InlineFeedback.swift`) | Risolto nelle schermate in ambito. `DiaryComponents.swift:149` è Rinviato (US3). |
| A-13 | Medio | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | light-default/01: titolo "mercoledì 16 dic" più pillola con +, frecce e data | |
| A-14 | Medio | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | `DiaryComponents.swift:119-147` | |
| A-15 | Medio | Risolto | Formula Mifflin-St Jeor dietro `InfoButton` (`Onboarding/OnboardingFlow.swift:183-184`); piè di sezione a una riga (`OnboardingFlow.swift:85`, `:91`, `:107`, `:115`, `:128`; `RemindersSettingsView.swift:67`, `:90`; `DataPortabilityView.swift:39`, `:47`; `RecurringMealEditor.swift:64`; `WeightEntryView.swift:31`) | Solo lettura del codice per l'onboarding. Restano integrali privacy, Salute, reset e avviso medico, come previsto. |
| A-16 | Medio | Parziale | Un solo ruolo "avviso": `Color("Warning")` (`SearchResultsList.swift:266`, `FieldError`, `InlineFeedback.swift:73`); linea obiettivo neutra `ProgressScreen.swift:123-124`. Restano `.orange` in `Diary/DiaryDayView.swift:101` e `.blue` in `DiaryComponents.swift:80` (Rinviato, US3) | Il colore scelto per "Warning" è però poco leggibile, vedi N-01. |
| A-17 | Medio | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | `DiaryComponents.swift:58`; light-default/01 mostra ancora le barre vecchie | `DayRings.swift` non è collegato. |
| A-18 | Medio | Risolto | `Progress/TargetProposalCard.swift:20-39`: sezione di lista normale, "Applica" `.borderedProminent`, nessun `.regularMaterial` | Solo codice: nello screenshot non c'è una proposta attiva. |
| A-19 | Medio | Risolto (parte in ambito) | `SvotaoButton(.close, role: .close)`: `AddFoodSheet.swift:58`, `AssistantView.swift:89`, `RecipeEditorView.swift:182`, `RecurringMealEditor.swift:174`, `DataPortabilityView.swift:244`; "Annulla" solo dove si scartano modifiche (`RecipeEditorView.swift:95`, `WeightEntryView.swift:41`, `DataPortabilityView.swift:199`); screenshot 02 (×) e 08 (Annulla/Salva) | "Annulla" in `DiaryComponents.swift:154` e `CopyMealView.swift:83` è Rinviato (US3). |
| A-20 | Medio | Rinviato — fuori ambito per scelta dell'utente (US3/US6) | `Recurring/RecurringCardsSection.swift` | |
| A-21 | Basso | Risolto | `Settings/HealthSettingsView.swift:18` ("Collega a Salute") | |
| A-22 | Basso | Risolto | `ProgressScreen.swift:78-85` (`ContentUnavailableView` con "Registra peso") | Solo codice: negli screenshot c'è già una misura. |
| A-23 | Basso | Risolto | Nessun `.font(.system(size:))` né `.frame(width:)` fisso rimasto in `LabelScan/` e `Recipes/` (grep); light-ax/08 (editor ricetta a capo correttamente), light-ax/09 | Nuovo problema sul bottone "Importa foto", vedi N-06. |
| A-24 | Basso | Parziale | Stella `.yellow` e `.tint(.blue)` rimossi dalle schermate in ambito; resta `.blue` sulla goccia in `DiaryComponents.swift:80` (Rinviato, US3) | |

Riepilogo stati: Risolto 13 (A-01, 02, 03, 04, 05, 06, 09, 15, 18, 19, 21, 22, 23), Parziale 3 (A-12, 16, 24), Aperto 1 (A-11), Rinviato 7 (A-07, 08, 10, 13, 14, 17, 20).

### 2. Nuovi rilievi

- **N-01 — Alto — Il colore "Warning" è systemYellow e su sfondo chiaro non si legge**
  - **Dove**: `DesignSystem/Colors.xcassets/Warning.colorset` (`systemYellowColor`), usato come testo in `FoodSearch/LogFoodScreen.swift:97` (Label "Le fonti danno valori diversi: usati quelli di Open Food Facts") e come icona in `SearchResultsList.swift:266`, `FieldError` e `InlineFeedback.swift:73`, `:105`. Screenshot: light-default/03, il triangolo giallo sulla riga "yog" è poco visibile su bianco; in dark-default/03 va bene.
  - **Perché**: `color.md › Best practices` e `accessibility.md › Vision` (contrasto sufficiente, non affidarsi al solo colore). Stima mia, non misurata con lo script: giallo di sistema chiaro su bianco circa 1,5:1; il testo richiede 4,5:1, le icone 3:1. `contracts/ui-flows.md` ha calcolato il contrasto solo per gli anelli, non per questo colore.
  - **Fix**: dare a `Warning` una variante chiara ambra scuro (contrasto almeno 4,5:1 su #FFFFFF) e tenere il giallo in dark. In `LogFoodScreen.swift:97` il testo va in `.primary` e solo l'icona prende il colore. Il triangolo nella riga di ricerca è l'unico segnale visivo di "valori da completare": va bene solo se il colore passa 3:1.
- **N-02 — Medio — Grafico calorie a taglie AX: etichette tagliate e sovrapposte**
  - **Dove**: `ProgressScreen.swift:111-135`; light-ax/10 e dark-ax/10: "Obiettivo 2172" tagliato a sinistra ("biettivo"), etichette dell'asse Y enormi (4000, 3000, 2000) che si sovrappongono tra loro e finiscono sotto la tab bar.
  - **Perché**: `typography.md › Supporting Dynamic Type` (il layout deve adattarsi a tutte le taglie); `charting-data.md › Designing effective charts`.
  - **Fix**: sul `Chart` limitare le etichette degli assi (`.chartYAxis { AxisMarks { AxisValueLabel().font(.caption2) } }` oppure `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)` solo sul grafico) e dare all'annotazione `overflowResolution: .init(x: .fit(to: .chart), y: .disabled)`. A taglie AX mostrare l'obiettivo come testo sopra il grafico invece che come annotazione. L'informazione resta disponibile nel descrittore VoiceOver e nella riga "Media giornaliera", per questo non è Alto.
- **N-03 — Medio — Nella schermata di ricerca non si vede a quale pasto si sta aggiungendo**
  - **Dove**: `FoodSearch/AddFoodSheet.swift:102-113` (menu pasto), `:54-55` (titolo). Screenshot 02, 03 (chiaro, scuro, AX): in basso a sinistra c'è solo l'icona `chevron.up.chevron.down`, senza "Cena". Anche il titolo inline `slot.localizedName` non compare nel foglio. Il nome del pasto si vede solo alla schermata successiva (04: riga "Pasto: Cena").
  - **Valutazione**: non è un Alto perché il pasto è modificabile e visibile in `LogFoodScreen.swift:140-142` prima di salvare (non esiste registrazione con un tocco dalla riga). Resta un problema vero: il default dipende dall'ora (`mealForNow`, alle 22:00 è "Cena") e se l'utente arriva da "Aggiungi" sotto Colazione non c'è conferma visiva; il controllo pare un'icona di ordinamento senza significato. L'etichetta VoiceOver "Pasto: Cena" (`:111`) è corretta.
  - **Perché**: `toolbars.md › Best practices` (le voci devono dire cosa fanno); `feedback.md` (mostrare lo stato); `writing.md › Best practices`. Nella barra in basso `Label(...).labelStyle(.titleAndIcon)` viene ignorato e compare solo l'icona.
  - **Fix**: usare un'etichetta di solo testo, `Menu { … } label: { Text(slot.localizedName) }` (con eventuale `Image(systemName: "chevron.down")` nello stesso `HStack`), oppure spostare il menu in `ToolbarItem(placement: .principal)` come titolo-menu ("Cena ⌄"). Verificare che il titolo `.inline` non resti duplicato.
- **N-04 — Medio — Le azioni a icona nelle toolbar restano solo icona anche alle taglie AX**
  - **Dove**: `DesignSystem/AdaptiveLabelStyle.swift:10-14` e il commento in `SvotaoAction.swift:3` promettono "icona e titolo da `.accessibility1`"; ma light-ax/03 (barra in basso con scansione, etichetta, descrizione, "…"), light-ax/10 (bilancia) e light-ax/01 mostrano solo icone. Le toolbar di sistema ignorano il `labelStyle` e rendono solo l'icona.
  - **Perché**: `buttons.md › Content` ("Consider using text when a short label communicates more clearly than an icon"); `accessibility.md › Vision`. Mitigazioni reali: etichette VoiceOver (`AdaptiveLabelStyle.swift:16-19`) e Large Content Viewer (`SvotaoAction.swift:137`).
  - **Fix**: a taglie AX portare le azioni fuori dalla toolbar: nel foglio di ricerca una riga o un `Menu` testuale "Altro" con le voci a testo, oppure usare i pulsanti già presenti nello stato vuoto (`SearchResultsList.swift:146-161`). Correggere anche il commento di `SvotaoAction.swift:3`, che oggi non è vero per le toolbar.
- **N-05 — Medio — Grafico del peso con un solo punto: un puntino senza assi né valore**
  - **Dove**: `ProgressScreen.swift:87-98`; light-default/10, dark-default/10, light-ax/10 (rettangolo di 200 pt con un punto blu al centro, nessun valore, nessuna data).
  - **Perché**: `charting-data.md › Designing effective charts` (descrizione e contesto); `layout.md › Visual hierarchy`.
  - **Fix**: con meno di 2 misure mostrare una riga di testo "72,5 kg · 16 dic" e un invito a registrare la seconda misura, al posto del grafico, oppure aggiungere assi e annotazione con il valore.
- **N-06 — Basso — Scansione etichetta a taglie AX: "Impor-ta foto" sillabato**
  - **Dove**: `LabelScan/LabelScanView.swift:150-170` (`HStack` con "Importa foto" e pulsante fotocamera); light-ax/09.
  - **Fix**: a `dynamicTypeSize.isAccessibilitySize` mettere i controlli in `VStack` a tutta larghezza (o `ViewThatFits`), con `.lineLimit(2)` e `.minimumScaleFactor` solo se serve.
- **N-07 — Basso — Marcatori di fonte incoerenti**
  - **Dove**: `SearchResultsList.swift:274-287`: OFF è un `Text` in capsula, YAZIO è testo semplice con un altro `.font` (screenshot 03). "OFF" è anche un'abbreviazione poco chiara.
  - **Fix**: stesso stile per entrambi (capsula, `.caption2.bold()`), valutare "Open Food Facts" a esteso o un simbolo. L'etichetta VoiceOver è già giusta.
- **N-08 — Basso — "Registra" ripetuto due volte nella stessa barra**
  - **Dove**: `LogFoodScreen.swift:156-162` (titolo "Registra" e pulsante "Registra"); light-default/04.
  - **Fix**: titolo con il nome dell'alimento o "Quantità". `writing.md › Best practices` (linguaggio d'azione solo sul pulsante).
- **N-09 — Medio — Il componente di annulla non è collegato da nessuna parte**
  - **Dove**: `DesignSystem/UndoBanner.swift:46` (`.undoBanner(isPresented:onUndo:)`) non ha chiamanti in `Features/`; le eliminazioni in `RecipeListView.swift:52` e `RecurringMealList.swift:41` restano definitive (stessa causa di A-11).
  - **Perché**: `undo-and-redo.md › Best practices`; `alerts.md › Best practices`.
  - **Fix**: collegare `.undoBanner` nelle due liste (eliminazione soft, ripristino su "Annulla eliminazione"); per il diario resta Rinviato (US3). Nota di dettaglio: il banner si nasconde da solo dopo 5 secondi (`UndoBanner.swift:36-41`), con testo grande a taglie AX non c'è tempo di leggerlo, quindi allungare il tempo se `dynamicTypeSize.isAccessibilitySize`.

Accessibilità a livello di codice (positivo): righe di ricerca combinate con etichette sui marcatori (`SearchResultsList.swift:249`, `:267`, `:273`, `:281`, `:286`); annuncio VoiceOver degli errori (`InlineFeedback.swift:78-81`); descrittori dei grafici; `AdaptiveLabelStyle` mantiene il titolo come etichetta VoiceOver; `InfoButton` apre un foglio a taglie AX (`InfoButton.swift:47-61`); anelli (non ancora usati) con elemento unico e riepilogo (`DayRings.swift:63-64`), Reduce Motion rispettato (`DayRings.swift:44`, `UndoBanner.swift:54`). I contrasti degli anelli in `contracts/ui-flows.md` (almeno 3:1) valgono solo quando gli anelli verranno collegati al diario; non coprono il colore Warning (N-01). Dark mode: nelle schermate viste (03, 10) non ci sono difetti diversi dal chiaro.

### 3. Conteggio finale (esclusi i Rinviati)

- **Critici aperti: 0**
- **Alti aperti: 1** (N-01)
- Medi aperti: 6 (A-11, N-02, N-03, N-04, N-05, N-09), più A-12/A-16/A-24 Parziali di gravità Medio/Basso
- Bassi aperti: 3 (N-06, N-07, N-08)
- Rinviati (US3/US6): 7 rilievi originali (A-07, A-08, A-10, A-13, A-14, A-17, A-20) più le parti diario di A-11, A-12, A-16, A-19, A-24

Valutazione complessiva: l'obiettivo di 002 (ricerca unica, un solo passo di registrazione, niente finto tab, copy e simboli) è raggiunto sulle schermate in ambito. Non si può dichiarare SC-009 chiuso finché N-01 è aperto e la passata a mano non è fatta.

### 4. Da fare a mano (SC-009)

Non eseguito da me:
1. **Accessibility Inspector** (Xcode, Xcode > Open Developer Tool) sul simulatore, per le schermate: ricerca (idle, risultati, vuoto), registrazione, form alimento, ricette, scansione etichetta e codice, Progressi, Peso, Impostazioni e sottoschermate, Onboarding. Controllare: Audit (contrasto, area di tocco 44 pt, etichette mancanti, testo tagliato) a taglia default e AX.
2. **Passata VoiceOver** su dispositivo o simulatore: aggiungere un alimento dalla ricerca (ordine di lettura, annuncio dei risultati, marcatori di fonte), cambiare pasto dal menu (N-03), registrare, grafici di Progressi (descrittori), errori di campo e banner (annuncio), `InfoButton`, eliminazione e annulla (A-11/N-09).
3. Verificare a mano ciò che qui è solo codice: onboarding, proposta obiettivo, stato vuoto del peso, scanner a camera, schermate Debug e Reset in AX, Large Content Viewer sulle icone di toolbar.
4. Rifare gli screenshot AX di ricerca e Progressi dopo i fix di N-01, N-02, N-03, N-04, N-05.
