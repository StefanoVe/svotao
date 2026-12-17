import LabelParser
import NutritionCore
import SwiftUI

/// Review step of the label flow: the parsed per-100 values, editable, with unread or
/// inconsistent fields highlighted (T028, FR-008).
struct LabelReviewView: View {
    let parsed: ParsedLabel
    /// Kept for the DEBUG OCR export only.
    let ocrLines: [OCRLine]
    let prefilledBarcode: String?
    var onRetry: () -> Void
    /// Called with a draft whose blocking errors are empty.
    var onSave: (NutrientDraft) -> Void

    @State private var draft: NutrientDraft
    @State private var fieldErrors = DraftFieldErrors()

    init(
        parsed: ParsedLabel, ocrLines: [OCRLine], prefilledBarcode: String?,
        onRetry: @escaping () -> Void, onSave: @escaping (NutrientDraft) -> Void
    ) {
        self.parsed = parsed
        self.ocrLines = ocrLines
        self.prefilledBarcode = prefilledBarcode
        self.onRetry = onRetry
        self.onSave = onSave
        _draft = State(initialValue: Self.makeDraft(from: parsed, barcode: prefilledBarcode))
    }

    /// Per-100 values from the label. Highlights: the fields the parser did not find, plus kcal
    /// when the energy does not match the macronutrients.
    static func makeDraft(from parsed: ParsedLabel, barcode: String?) -> NutrientDraft {
        let v = parsed.values
        var draft = NutrientDraft()
        draft.barcode = barcode ?? ""
        draft.basis = parsed.basis
        draft.kcal = v[.kcal]
        draft.kj = v[.kj]
        draft.fat = v[.fat]
        draft.saturatedFat = v[.saturatedFat]
        draft.carbs = v[.carbs]
        draft.sugars = v[.sugars]
        draft.fiber = v[.fiber]
        draft.protein = v[.protein]
        draft.salt = v[.salt]
        draft.servingGrams = parsed.servingGrams
        draft.highlighted = parsed.missing
        if parsed.consistencyWarning { draft.highlighted.insert(.kcal) }
        return draft
    }

    var body: some View {
        Form {
            Section("Alimento") {
                TextField("Nome", text: $draft.name)
                    .accessibilityIdentifier("labelReview.name")
                FieldError(fieldErrors.name)
                TextField("Codice a barre (facoltativo)", text: $draft.barcode)
                    .keyboardType(.numberPad)
                FieldError(fieldErrors.barcode)
            }
            NutrientFields(draft: $draft, errors: fieldErrors)
        }
        .navigationTitle("Controlla etichetta")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Riprova", action: onRetry)
                    .accessibilityIdentifier("labelReview.retry")
            }
            #if DEBUG
            ToolbarItem(placement: .bottomBar) {
                LabelOCRDebugShareLink(lines: ocrLines)
            }
            #endif
            ToolbarItem(placement: .confirmationAction) {
                Button("Salva", action: save)
                    .accessibilityIdentifier("labelReview.save")
            }
        }
    }

    private func save() {
        fieldErrors = draft.fieldErrors()
        guard fieldErrors == DraftFieldErrors() else { return }
        onSave(draft)
    }
}
