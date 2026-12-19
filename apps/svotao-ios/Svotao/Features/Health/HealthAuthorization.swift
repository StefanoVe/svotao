import Foundation
import HealthKit
import SwiftData

enum HealthTypes {
    static var bodyMass: HKQuantityType { HKQuantityType(.bodyMass) }
    static var activeEnergy: HKQuantityType { HKQuantityType(.activeEnergyBurned) }
    static var dietaryEnergy: HKQuantityType { HKQuantityType(.dietaryEnergyConsumed) }
    static var dietaryProtein: HKQuantityType { HKQuantityType(.dietaryProtein) }
    static var dietaryCarbs: HKQuantityType { HKQuantityType(.dietaryCarbohydrates) }
    static var dietaryFat: HKQuantityType { HKQuantityType(.dietaryFatTotal) }
    static var food: HKCorrelationType { HKCorrelationType(.food) }

    static var readTypes: Set<HKObjectType> { [bodyMass, activeEnergy] }

    static var shareTypes: Set<HKSampleType> {
        [bodyMass, dietaryEnergy, dietaryProtein, dietaryCarbs, dietaryFat, food]
    }
}

@MainActor
final class HealthService {
    static let shared = HealthService()

    let store = HKHealthStore()

    private init() {}

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: HealthTypes.shareTypes, read: HealthTypes.readTypes)
            return true
        } catch {
            return false
        }
    }

    var weightShareStatus: HKAuthorizationStatus {
        isAvailable ? store.authorizationStatus(for: HealthTypes.bodyMass) : .sharingDenied
    }

    var canWrite: Bool { weightShareStatus == .sharingAuthorized }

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

    func setEnabled(_ enabled: Bool, in context: ModelContext) throws {
        guard let profile = try TargetRepository(context: context).profile() else { return }
        profile.healthKitEnabled = enabled
        profile.updatedAt = .now
        try context.save()
    }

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
