import Foundation
import NutritionCore

// MARK: - Wire format

/// `GET /products/search` returns an array of these. Every field is optional: unknown keys are ignored
/// and a missing field never fails the hit.
struct YazioSearchHit: Decodable, Sendable {
    let name: String?
    let producer: String?
    let productId: String?
    let baseUnit: String?
    let score: LooseDouble?
    let isVerified: Bool?
    let serving: String?
    let amount: LooseDouble?
    let nutrients: [String: LooseDouble]?

    private enum CodingKeys: String, CodingKey {
        case name, producer, score, serving, amount, nutrients
        case productId = "product_id"
        case baseUnit = "base_unit"
        case isVerified = "is_verified"
    }

    /// A candidate, or nil when the hit has no name or no id (it is dropped).
    func candidate() -> SearchCandidate? {
        guard let name = YazioMapping.cleaned(name), let productId = YazioMapping.cleaned(productId) else {
            return nil
        }
        let mapped = YazioMapping.nutrition(nutrients ?? [:], baseUnit: baseUnit)
        return SearchCandidate(
            provider: .yazio,
            name: name,
            brand: YazioMapping.cleaned(producer),
            barcode: nil,
            productId: productId,
            basis: mapped.basis,
            nutrients: mapped.nutrients,
            missingFields: mapped.missing,
            rankScore: score?.value ?? 0,
            isVerified: isVerified ?? false,
            servings: YazioMapping.servings([YazioServingEntry(serving: serving, amount: amount)]))
    }
}

/// One entry of `servings[]` in the detail, and the single serving of a search hit.
struct YazioServingEntry: Decodable, Sendable {
    let serving: String?
    let amount: LooseDouble?
}

/// `GET /products/{product_id}`. The id is not in the body: it comes from the request.
struct YazioProductDetail: Decodable, Sendable {
    let name: String?
    let producer: String?
    let baseUnit: String?
    let nutrients: [String: LooseDouble]?
    let servings: LossyArray<YazioServingEntry>?
    let eans: [String]?
    let isDeleted: Bool?
    /// YAZIO category, e.g. `poultry`. Only the detail has it, not the search hit.
    let category: String?

    private enum CodingKeys: String, CodingKey {
        case name, producer, nutrients, servings, eans, category
        case baseUnit = "base_unit"
        case isDeleted = "is_deleted"
    }

    /// Maps to a `RemoteProduct`. `barcode` is the scanned code, or `""` when there is none.
    func remoteProduct(productId: String, barcode: String) -> RemoteProduct {
        let mapped = YazioMapping.nutrition(nutrients ?? [:], baseUnit: baseUnit)
        let servings = YazioMapping.servings(servings?.elements ?? [])
        return RemoteProduct(
            barcode: barcode,
            name: YazioMapping.cleaned(name) ?? productId,
            brand: YazioMapping.cleaned(producer),
            quantity: nil,
            servingSize: nil,
            servingGrams: servings.first.flatMap { $0.grams > 0 ? $0.grams : nil },
            basis: mapped.basis,
            nutrients: mapped.nutrients,
            missingFields: mapped.missing,
            source: .yazio,
            secondarySource: nil,
            sourceProductId: productId,
            servings: servings,
            conflicts: [],
            eans: eans ?? [],
            categoryKey: FoodCategoryIcon.resolvedKey(yazio: category, offGroups: nil))
    }
}

// MARK: - Mapping

/// Shared mapping rules for YAZIO search hits and details (contracts/yazio-client.md, research R2).
enum YazioMapping {
    /// YAZIO sends nutrients per one base unit (gram or ml). Svotao stores them per 100.
    static let perHundred = 100.0

    /// YAZIO nutrient keys (research R2).
    enum Key {
        static let kcal = "energy.energy"
        static let fat = "nutrient.fat"
        static let saturatedFat = "nutrient.saturated"
        static let carbs = "nutrient.carb"
        static let sugars = "nutrient.sugar"
        static let fiber = "nutrient.dietaryfiber"
        static let protein = "nutrient.protein"
        static let salt = "nutrient.salt"
    }

    /// Serving keys shown in Italian. Unknown keys are kept as they are.
    static let servingLabels: [String: String] = [
        "portion": "porzione",
        "piece": "pezzo",
        "teaspoon": "cucchiaino",
        "tablespoon": "cucchiaio",
        "slice": "fetta",
        "spread": "porzione spalmata",
        "cookie": "biscotto",
        "cup": "tazza",
        "glass": "bicchiere",
        "bottle": "bottiglia",
        "can": "lattina",
        "bar": "barretta",
        "gram": "grammo",
    ]

    /// Trims a string and returns nil when it is missing or blank.
    static func cleaned(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Maps the YAZIO base unit: `g` → per 100 g, `ml` → per 100 ml, anything else → nil.
    static func basis(baseUnit: String?) -> Basis? {
        switch baseUnit?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "g": .per100g
        case "ml": .per100ml
        default: nil
        }
    }

    /// Per-100 nutrition from the YAZIO nutrient dictionary. An unsupported base unit makes every
    /// required field missing and leaves the optional fields unknown.
    static func nutrition(
        _ values: [String: LooseDouble], baseUnit: String?
    ) -> (nutrients: Nutrients, basis: Basis, missing: Set<NutrientKey>) {
        let basis = basis(baseUnit: baseUnit)
        let usable = basis == nil ? [:] : values

        let kcal = per100(usable[Key.kcal])
        let fat = per100(usable[Key.fat])
        let carbs = per100(usable[Key.carbs])
        let protein = per100(usable[Key.protein])

        var missing: Set<NutrientKey> = []
        if kcal == nil { missing.insert(.kcal) }
        if fat == nil { missing.insert(.fat) }
        if carbs == nil { missing.insert(.carbs) }
        if protein == nil { missing.insert(.protein) }

        let nutrients = Nutrients(
            kcal: kcal ?? 0,
            kj: kcal.map { roundSixDecimals($0 * Nutrients.kjPerKcal) },
            fat: fat ?? 0,
            saturatedFat: per100(usable[Key.saturatedFat]),
            carbs: carbs ?? 0,
            sugars: per100(usable[Key.sugars]),
            fiber: per100(usable[Key.fiber]),
            protein: protein ?? 0,
            salt: per100(usable[Key.salt]))
        return (nutrients, basis ?? .per100g, missing)
    }

    /// Named servings. Entries without a name or with a non-positive amount are skipped.
    static func servings(_ entries: [YazioServingEntry]) -> [Serving] {
        entries.compactMap { entry in
            guard let key = cleaned(entry.serving), let amount = entry.amount?.value, amount > 0 else {
                return nil
            }
            return Serving(label: servingLabels[key.lowercased()] ?? key, grams: amount)
        }
    }

    /// Multiplies by 100 and rounds away floating-point noise (6 decimals).
    private static func per100(_ value: LooseDouble?) -> Double? {
        guard let value = value?.value else { return nil }
        return roundSixDecimals(value * perHundred)
    }

    private static func roundSixDecimals(_ value: Double) -> Double {
        (value * 1_000_000).rounded() / 1_000_000
    }
}
