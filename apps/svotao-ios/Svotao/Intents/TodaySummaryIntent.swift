import AppIntents
import Foundation

/// Reads today's totals and what is left of the target (contracts/app-intents.md).
struct TodaySummaryIntent: AppIntent {
    static let title: LocalizedStringResource = "Riepilogo di oggi"
    static let description = IntentDescription("Calorie mangiate, calorie rimaste, macronutrienti e acqua di oggi.")

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = try IntentStore.openContainer()
        let snapshot = try DaySnapshotBuilder.build(container: container)
        let eaten = Int(snapshot.kcalEaten.rounded())
        let macros = "Proteine \(Int(snapshot.protein.rounded())) g, carboidrati \(Int(snapshot.carbs.rounded())) g, grassi \(Int(snapshot.fat.rounded())) g."
        // The water sentence is left out entirely while the water tracker is off.
        let water = snapshot.waterEnabled ? " Acqua \(snapshot.waterMl) / \(snapshot.waterTargetMl) ml." : ""

        guard let left = snapshot.kcalLeft else {
            return .result(dialog: "Oggi hai mangiato \(eaten) kcal. \(macros)\(water) Imposta gli obiettivi in Svotao.")
        }
        return .result(dialog: "Oggi hai mangiato \(eaten) kcal, ti restano \(left) kcal. \(macros)\(water)")
    }
}
