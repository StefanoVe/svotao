import Foundation
import NutritionCore

/// Outcome of a barcode lookup (contracts/merged-search.md, "Barcode (FR-012d)").
public enum BarcodeLookupResult: Sendable, Equatable {
    /// Merged or single-source product.
    case found(RemoteProduct)
    /// Both sources answered "not found": offer the label scan.
    case notFound
    /// Both sources failed (error or timeout): failure note and label scan.
    case failed
}

/// Looks a barcode up in Open Food Facts and YAZIO in parallel. The library check happens in the app first.
public struct BarcodeLookup: Sendable {
    /// Nutrients compared for conflicts.
    static let conflictKeys: [NutrientKey] = [
        .kcal, .fat, .carbs, .protein, .sugars, .saturatedFat, .fiber, .salt,
    ]
    /// Relative difference above which two values are a conflict.
    static let conflictTolerance = 0.05

    private let off: any FoodLookupClient
    /// `nil` when the YAZIO source is disabled: the lookup then uses Open Food Facts only.
    private let yazio: (any YazioLookup)?
    private let timeout: Duration

    public init(off: any FoodLookupClient, yazio: (any YazioLookup)?, timeout: Duration = .seconds(5)) {
        self.off = off
        self.yazio = yazio
        self.timeout = timeout
    }

    public func lookup(_ code: String) async -> BarcodeLookupResult {
        let off = self.off
        let yazio = self.yazio
        let timeout = self.timeout

        async let offSide = Self.answer(timeout: timeout) { () throws(LookupError) -> RemoteProduct? in
            try await off.product(barcode: code)
        }
        async let yazioSide = Self.yazioAnswer(yazio, code: code, timeout: timeout)
        return Self.combine(off: await offSide, yazio: await yazioSide)
    }

    // MARK: - Answers from one source

    /// What one source said about the barcode.
    enum Answer: Sendable, Equatable {
        case found(RemoteProduct)
        case notFound
        case failed
    }

    /// A disabled YAZIO source counts as "not found", so the table below needs no special case for it.
    private static func yazioAnswer(_ yazio: (any YazioLookup)?, code: String, timeout: Duration) async -> Answer {
        guard let yazio else { return .notFound }
        return await answer(timeout: timeout) { () throws(LookupError) -> RemoteProduct? in
            try await yazio.product(barcode: code)
        }
    }

    /// Runs one request and races it against `timeout`. A timed-out request counts as failed.
    /// The request must honour cancellation (URLSession does); the group waits for it to return.
    static func answer(
        timeout: Duration,
        _ request: @escaping @Sendable () async throws(LookupError) -> RemoteProduct?
    ) async -> Answer {
        await withTaskGroup(of: Answer.self) { group in
            group.addTask {
                do throws(LookupError) {
                    guard let product = try await request() else { return Answer.notFound }
                    return Answer.found(product)
                } catch {
                    // An invalid barcode can never match anything, so it reads as "not found".
                    return error == LookupError.invalidBarcode ? Answer.notFound : Answer.failed
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return .failed
            }
            let first = await group.next() ?? .failed
            group.cancelAll()
            return first
        }
    }

    // MARK: - Combining the two answers

    /// Applies the table of contracts/merged-search.md.
    static func combine(off: Answer, yazio: Answer) -> BarcodeLookupResult {
        switch (off, yazio) {
        case let (.found(offProduct), .found(yazioProduct)):
            .found(merge(offProduct, with: yazioProduct))
        case let (.found(offProduct), _):
            .found(offProduct)
        case let (_, .found(yazioProduct)):
            .found(yazioProduct)
        case (.notFound, .notFound):
            .notFound
        default:
            // failed + failed, or one not found and the other failed.
            .failed
        }
    }

    /// OFF values win. Required and optional values that OFF lacks are filled from YAZIO, servings come
    /// from OFF when it has any. Values that differ by more than the tolerance are listed as conflicts.
    /// Values are only compared and filled when both sources use the same basis.
    static func merge(_ off: RemoteProduct, with yazio: RemoteProduct) -> RemoteProduct {
        let sameBasis = off.basis == yazio.basis
        var values = off.nutrients
        var missing = off.missingFields
        var conflicts: Set<NutrientKey> = []

        if sameBasis {
            for key in conflictKeys {
                if let offValue = present(key, in: off), let yazioValue = present(key, in: yazio),
                   differs(offValue, yazioValue) {
                    conflicts.insert(key)
                }
            }
            // kJ is filled only together with kcal: YAZIO's kJ is derived from its own kcal, and mixing
            // OFF's kcal with YAZIO's kJ would make the energy values disagree.
            let kcalFilled = present(.kcal, in: off) == nil && present(.kcal, in: yazio) != nil
            for key in NutrientKey.allCases where key != .kj && present(key, in: off) == nil {
                guard let yazioValue = present(key, in: yazio) else { continue }
                Self.fill(&values, key, with: yazioValue)
                missing.remove(key)
            }
            if kcalFilled, let yazioKj = present(.kj, in: yazio) {
                Self.fill(&values, .kj, with: yazioKj)
            }
        }

        return RemoteProduct(
            barcode: off.barcode,
            name: off.name,
            brand: off.brand,
            quantity: off.quantity,
            servingSize: off.servingSize,
            servingGrams: off.servingGrams,
            basis: off.basis,
            nutrients: values,
            missingFields: missing,
            source: .openFoodFacts,
            secondarySource: .yazio,
            sourceProductId: off.sourceProductId,
            servings: off.servings.isEmpty && sameBasis ? yazio.servings : off.servings,
            conflicts: conflicts,
            categoryKey: yazio.categoryKey ?? off.categoryKey)
    }

    /// A value the product actually provides: `nil` for a required field the source reported as missing.
    private static func present(_ key: NutrientKey, in product: RemoteProduct) -> Double? {
        if product.missingFields.contains(key) { return nil }
        return product.nutrients[key]
    }

    /// Sets one nutrient. `Nutrients` has no setter by key, so each field is written explicitly.
    private static func fill(_ nutrients: inout Nutrients, _ key: NutrientKey, with value: Double) {
        switch key {
        case .kcal: nutrients.kcal = value
        case .kj: nutrients.kj = value
        case .fat: nutrients.fat = value
        case .saturatedFat: nutrients.saturatedFat = value
        case .carbs: nutrients.carbs = value
        case .sugars: nutrients.sugars = value
        case .fiber: nutrients.fiber = value
        case .protein: nutrients.protein = value
        case .salt: nutrients.salt = value
        }
    }

    /// True when the two values differ by more than the tolerance, relative to the larger one.
    private static func differs(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) > conflictTolerance * max(abs(a), abs(b))
    }
}
