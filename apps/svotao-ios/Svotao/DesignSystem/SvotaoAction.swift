import SwiftUI

/// Every icon or text action in the app, with its SF Symbol and Italian title.
/// Source of truth: specs/002-ui-simplify-food-search/contracts/symbols.md (FR-017).
///
/// Titles are the generic form. Where the table has a placeholder (`{pasto}`, `{n}`),
/// the title is the base text and the caller adds the concrete name or amount.
enum SvotaoAction: CaseIterable, Sendable {
    case add
    case addToMeal
    case delete
    case edit
    case duplicate
    case move
    case copyFromDay
    case scanBarcode
    case scanLabel
    case describeMeal
    case manualEntry
    case recipes
    case search
    case favourite
    case share
    case close
    case water
    case waterAdd
    case more
    case previousDay
    case nextDay
    case today
    case calendar
    case info
    case undo
    case logWeight
    case editValues
    case updateFromSource
    case register
    case save
    case cancel

    /// SF Symbol name, or `nil` for text-only actions (no recognised symbol, FR-015).
    var systemImage: String? {
        switch self {
        case .add, .addToMeal, .waterAdd: "plus"
        case .delete: "trash"
        case .edit: "pencil"
        case .duplicate: "plus.square.on.square"
        case .move: "arrow.right.square"
        case .copyFromDay: "doc.on.doc"
        case .scanBarcode: "barcode.viewfinder"
        case .scanLabel: "text.viewfinder"
        case .describeMeal: "text.bubble"
        case .manualEntry: "square.and.pencil"
        case .recipes: "fork.knife"
        case .search: "magnifyingglass"
        case .favourite: "star"
        case .share: "square.and.arrow.up"
        case .close: "xmark"
        case .water: "drop.fill"
        case .more: "ellipsis.circle"
        case .previousDay: "chevron.left"
        case .nextDay: "chevron.right"
        case .info: "info.circle"
        case .undo: "arrow.uturn.backward"
        case .logWeight: "scalemass"
        case .editValues: "slider.horizontal.3"
        case .updateFromSource: "arrow.triangle.2.circlepath"
        case .today, .calendar, .register, .save, .cancel: nil
        }
    }

    /// Italian title. Used as the VoiceOver name, the Large Content Viewer title and the visible
    /// text at accessibility sizes.
    var title: LocalizedStringResource {
        switch self {
        case .add: "Aggiungi"
        case .addToMeal: "Aggiungi a pasto"
        case .delete: "Elimina"
        case .edit: "Modifica"
        case .duplicate: "Duplica"
        case .move: "Sposta…"
        case .copyFromDay: "Copia da un altro giorno"
        case .scanBarcode: "Scansiona codice a barre"
        case .scanLabel: "Scansiona etichetta"
        case .describeMeal: "Descrivi il pasto"
        case .manualEntry: "Inserisci a mano"
        case .recipes: "Ricette"
        case .search: "Cerca"
        case .favourite: "Preferito"
        case .share: "Condividi"
        case .close: "Chiudi"
        case .water: "Acqua"
        case .waterAdd: "Aggiungi acqua"
        case .more: "Altro"
        case .previousDay: "Giorno precedente"
        case .nextDay: "Giorno successivo"
        case .today: "Oggi"
        case .calendar: "Scegli il giorno"
        case .info: "Informazioni"
        case .undo: "Annulla eliminazione"
        case .logWeight: "Registra peso"
        case .editValues: "Modifica valori"
        case .updateFromSource: "Aggiorna valori"
        case .register: "Registra"
        case .save: "Salva"
        case .cancel: "Annulla"
        }
    }
}

/// A button for a `SvotaoAction`. Icon only at normal sizes, icon and text at accessibility sizes
/// (`AdaptiveLabelStyle`). Long press shows the title through the Large Content Viewer.
///
/// Actions without a symbol (`today`, `calendar`, `register`, `save`, `cancel`) render as text only.
struct SvotaoButton: View {
    private let action: SvotaoAction
    private let role: ButtonRole?
    private let perform: () -> Void

    init(_ action: SvotaoAction, role: ButtonRole? = nil, perform: @escaping () -> Void) {
        self.action = action
        self.role = role
        self.perform = perform
    }

    var body: some View {
        Button(role: role) {
            perform()
        } label: {
            if let systemImage = action.systemImage {
                Label(String(localized: action.title), systemImage: systemImage)
            } else {
                Text(action.title)
            }
        }
        .labelStyle(AdaptiveLabelStyle())
        .accessibilityShowsLargeContentViewer()
    }
}

extension Label where Title == Text, Icon == Image {
    /// Label for an action that has a symbol. For text-only actions (`symbol == nil`) it falls back
    /// to `questionmark.circle`, so callers should use `SvotaoButton` or a `Text` for those.
    init(_ action: SvotaoAction) {
        self.init(
            String(localized: action.title),
            systemImage: action.systemImage ?? "questionmark.circle"
        )
    }
}
