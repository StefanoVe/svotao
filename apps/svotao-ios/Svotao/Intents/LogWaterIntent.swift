import AppIntents
import Foundation
import NutritionCore

/// Adds water to today's diary without opening the app (contracts/app-intents.md).
struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Aggiungi acqua"
    static let description = IntentDescription("Registra acqua nel diario di oggi.")

    @Parameter(title: "Quantità (ml)", default: 250, inclusiveRange: (50, 2000))
    var amountMl: Int

    init() {}

    init(amountMl: Int) {
        self.amountMl = amountMl
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let container = try IntentStore.openContainer()
        let context = container.mainContext
        let repo = DiaryRepository(context: context)
        try repo.logWater(ml: amountMl, day: Day.today(), origin: .intent)
        let totals = try repo.totals(on: .now)
        let target = try TargetRepository(context: context).current()?.waterMl
            ?? DaySnapshotBuilder.defaultWaterTargetMl
        IntentStore.didWrite()
        return .result(dialog: "Aggiunti \(amountMl) ml, oggi \(totals.waterMl) / \(target) ml")
    }
}
