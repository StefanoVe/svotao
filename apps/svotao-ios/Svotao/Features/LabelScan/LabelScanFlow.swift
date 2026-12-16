import LabelParser
import NutritionCore
import SwiftData
import SwiftUI

/// Label scan (US1): capture → OCR → review → save the food in the library → choose quantity
/// and meal → log the diary entry (T029, FR-006–FR-009).
struct LabelScanFlow: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void
    var prefilledBarcode: String? = nil

    @Environment(\.modelContext) private var context
    @State private var source: any ImageSource = LabelScanLaunch.makeSource()
    @State private var step: Step = .capture
    @State private var saveError: String?

    private enum Step {
        case capture
        case review(ParsedLabel, [OCRLine])
        case log(Food)
    }

    var body: some View {
        Group {
            switch step {
            case .capture:
                LabelScanView(source: source) { parsed, lines in
                    step = .review(parsed, lines)
                }

            case .review(let parsed, let lines):
                LabelReviewView(
                    parsed: parsed, ocrLines: lines, prefilledBarcode: prefilledBarcode,
                    onRetry: { step = .capture },
                    onSave: save)

            case .log(let food):
                LogFoodView(food: food, day: day, slot: slot, origin: .labelScan, onDone: onDone)
            }
        }
        .alert("Salvataggio non riuscito", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    /// Stores the reviewed values as a personal food (source `labelScan`), then moves on to the
    /// quantity and meal. If the barcode is already in the library, the existing food is used.
    private func save(_ draft: NutrientDraft) {
        do {
            let food = try FoodSaver(context: context).saveNew(draft: draft, source: .labelScan)
            step = .log(food)
        } catch {
            saveError = error.localizedDescription
        }
    }
}
