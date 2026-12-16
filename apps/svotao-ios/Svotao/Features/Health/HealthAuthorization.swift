import Foundation
import HealthKit
import SwiftData

/// HealthKit types used by Svotao (research R7).
enum HealthTypes {
    static var bodyMass: HKQuantityType { HKQuantityType(.bodyMass) }
    static var activeEnergy: HKQuantityType { HKQuantityType(.activeEnergyBurned) }
    static var dietaryEnergy: HKQuantityType { HKQuantityType(.dietaryEnergyConsumed) }
    static var dietaryProtein: HKQuantityType { HKQuantityType(.dietaryProtein) }
    static var dietaryCarbs: HKQuantityType { HKQuantityType(.dietaryCarbohydrates) }
    static var dietaryFat: HKQuantityType { HKQuantityType(.dietaryFatTotal) }
    static var food: HKCorrelationType { HKCorrelationType(.food) }

    /// Read: body mass and active energy (FR-032, FR-033).
    static var readTypes: Set<HKObjectType> { [bodyMass, activeEnergy] }

    /// Share: weights and the food correlation with its four dietary samples (FR-034).
    static var shareTypes: Set<HKSampleType> {
        [bodyMass, dietaryEnergy, dietaryProtein, dietaryCarbs, dietaryFat, food]
    }
}

/// Entry point for HealthKit. Every feature degrades to "no data" when access is denied (FR-035).
@MainActor
final class HealthService {
    static let shared = HealthService()

    let store = HKHealthStore()

    private init() {}

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Asks for the read and share permissions. Returns `false` when HealthKit is unavailable or the
    /// request failed. A denial is not an error: the sheet completes and queries return no data.
    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: HealthTypes.shareTypes, read: HealthTypes.readTypes)
            return true
        } catch {
            return false
        }
    }

    /// Share status for body mass, the type that drives the status text in settings.
    var weightShareStatus: HKAuthorizationStatus {
        isAvailable ? store.authorizationStatus(for: HealthTypes.bodyMass) : .sharingDenied
    }

    /// Whether Svotao may write to Health. Read access cannot be inspected (HealthKit hides it),
    /// so reads simply return no data when denied.
    var canWrite: Bool { weightShareStatus == .sharingAuthorized }

    /// Deletes every sample and correlation written by Svotao (source = this app), used by
    /// "Cancella tutti i dati" (FR-029). Data from other apps is never touched.
    func deleteAllSvotaoSamples() async throws {
        guard isAvailable else { return }
        let ownSource = HKQuery.predicateForObjects(from: HKSource.default())
        let types: [HKObjectType] = [
            HealthTypes.food, HealthTypes.bodyMass, HealthTypes.dietaryEnergy,
            HealthTypes.dietaryProtein, HealthTypes.dietaryCarbs, HealthTypes.dietaryFat,
        ]
        for type in types {
            _ = try await store.deleteObjects(of: type, predicate: ownSource)
        }
    }

    /// Stores the user's choice. The flag is what the diary subscriptions check (FR-035).
    func setEnabled(_ enabled: Bool, in context: ModelContext) throws {
        guard let profile = try TargetRepository(context: context).profile() else { return }
        profile.healthKitEnabled = enabled
        profile.updatedAt = .now
        try context.save()
    }

    /// Human-readable status for `HealthSettingsView` (Italian).
    func statusText(enabled: Bool) -> String {
        guard isAvailable else { return String(localized: "Salute non è disponibile su questo dispositivo.") }
        guard enabled else { return String(localized: "Collegamento disattivato.") }
        switch weightShareStatus {
        case .sharingAuthorized:
            return String(localized: "Collegato a Salute.")
        case .sharingDenied:
            return String(localized: "Scrittura in Salute negata. Puoi cambiarla in Salute > Condivisione > Svotao.")
        case .notDetermined:
            return String(localized: "Permessi da confermare.")
        @unknown default:
            return String(localized: "Stato dei permessi sconosciuto.")
        }
    }
}
