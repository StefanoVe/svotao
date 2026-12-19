import LabelParser
import NutritionCore
import SwiftData
import SwiftUI

struct LabelScanFlow: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void
    var prefilledBarcode: String? = nil

    @Environment(\.modelContext) private var context
    @State private var source: any ImageSource = LabelScanLaunch.makeSource()
    @State private var step: Step
    @State private var feedback: InlineFeedback?

    private enum Step {
        case capture
        case review(ParsedLabel, [OCRLine])
        case log(Food)
    }

    init(
        day: Date,
        slot: MealSlot,
        onDone: @escaping () -> Void,
        prefilledBarcode: String? = nil,
        scannedTable: (ParsedLabel, [OCRLine])? = nil
    ) {
        self.day = day
        self.slot = slot
        self.onDone = onDone
        self.prefilledBarcode = prefilledBarcode
        _step = State(initialValue: scannedTable.map { Step.review($0.0, $0.1) } ?? .capture)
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
                LogFoodScreen(subject: .food(food), day: day, slot: slot, origin: .labelScan, onLogged: onDone)
            }
        }
        .inlineFeedback($feedback)
    }

    private func save(_ draft: NutrientDraft) {
        do {
            let food = try FoodSaver(context: context).saveNew(draft: draft, source: .labelScan)
            step = .log(food)
        } catch {
            feedback = InlineFeedback(message: String(localized: "Salvataggio non riuscito. ") + error.localizedDescription)
        }
    }
}
