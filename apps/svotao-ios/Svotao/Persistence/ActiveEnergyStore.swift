import Foundation
import NutritionCore

enum ActiveEnergyStore {
    static let key = "health.activeEnergyReading"

    static func read() -> ActiveEnergyReading? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ActiveEnergyReading.self, from: data)
    }

    static func write(_ reading: ActiveEnergyReading) {
        guard let data = try? JSONEncoder().encode(reading) else { return }
        defaults?.set(data, forKey: key)
    }

    static func clear() {
        defaults?.removeObject(forKey: key)
    }

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: PersistenceController.appGroupIdentifier)
    }
}
