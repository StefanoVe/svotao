import Foundation
import SwiftData

@MainActor
enum EstimateMarkMigration {
    static let key = "migration.estimateMark.v1"

    static func runOnce(context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: key) else { return }
        guard let entries = try? context.fetch(FetchDescriptor<DiaryEntry>()) else { return }
        entries
            .filter { $0.food?.source == .aiEstimate }
            .forEach { $0.nutritionEstimated = true }
        guard (try? context.save()) != nil else { return }
        defaults.set(true, forKey: key)
    }
}
