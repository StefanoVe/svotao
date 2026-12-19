import Foundation

public enum Basis: String, Codable, Sendable, CaseIterable {
    case per100g
    case per100ml
}

public enum MealSlot: String, Codable, Sendable, CaseIterable, Comparable {
    case breakfast, lunch, dinner, snack

    private var order: Int { Self.allCases.firstIndex(of: self)! }
    public static func < (lhs: MealSlot, rhs: MealSlot) -> Bool { lhs.order < rhs.order }

    public static func defaultSlot(minuteOfDay: Int) -> MealSlot {
        switch minuteOfDay {
        case 300..<630: .breakfast
        case 690..<900: .lunch
        case 1110..<1350: .dinner
        default: .snack
        }
    }
}

public enum QuantityUnit: String, Codable, Sendable, CaseIterable {
    case g, ml, serving
}

public struct Serving: Codable, Sendable, Hashable {
    public var label: String
    public var grams: Double

    public init(label: String, grams: Double) {
        self.label = label
        self.grams = grams
    }
}

public enum NutrientKey: String, Codable, Sendable, CaseIterable {
    case kcal, kj, fat, saturatedFat, carbs, sugars, fiber, protein, salt
}

public struct Nutrients: Codable, Sendable, Hashable {
    public static let kjPerKcal = 4.184

    public var kcal: Double
    public var kj: Double?
    public var fat: Double
    public var saturatedFat: Double?
    public var carbs: Double
    public var sugars: Double?
    public var fiber: Double?
    public var protein: Double
    public var salt: Double?

    public init(
        kcal: Double, kj: Double? = nil, fat: Double, saturatedFat: Double? = nil,
        carbs: Double, sugars: Double? = nil, fiber: Double? = nil, protein: Double,
        salt: Double? = nil
    ) {
        self.kcal = kcal
        self.kj = kj
        self.fat = fat
        self.saturatedFat = saturatedFat
        self.carbs = carbs
        self.sugars = sugars
        self.fiber = fiber
        self.protein = protein
        self.salt = salt
    }

    public static let zero = Nutrients(kcal: 0, fat: 0, carbs: 0, protein: 0)

    public static func kcal(fromKJ kj: Double) -> Double { kj / kjPerKcal }

    public subscript(key: NutrientKey) -> Double? {
        switch key {
        case .kcal: kcal
        case .kj: kj
        case .fat: fat
        case .saturatedFat: saturatedFat
        case .carbs: carbs
        case .sugars: sugars
        case .fiber: fiber
        case .protein: protein
        case .salt: salt
        }
    }

    public func scaled(by factor: Double) -> Nutrients {
        Nutrients(
            kcal: kcal * factor, kj: kj.map { $0 * factor }, fat: fat * factor,
            saturatedFat: saturatedFat.map { $0 * factor }, carbs: carbs * factor,
            sugars: sugars.map { $0 * factor }, fiber: fiber.map { $0 * factor },
            protein: protein * factor, salt: salt.map { $0 * factor })
    }

    public func forAmount(_ amount: Double) -> Nutrients { scaled(by: amount / 100) }

    public static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
        func add(_ a: Double?, _ b: Double?) -> Double? {
            guard let a, let b else { return nil }
            return a + b
        }
        return Nutrients(
            kcal: lhs.kcal + rhs.kcal, kj: add(lhs.kj, rhs.kj), fat: lhs.fat + rhs.fat,
            saturatedFat: add(lhs.saturatedFat, rhs.saturatedFat), carbs: lhs.carbs + rhs.carbs,
            sugars: add(lhs.sugars, rhs.sugars), fiber: add(lhs.fiber, rhs.fiber),
            protein: lhs.protein + rhs.protein, salt: add(lhs.salt, rhs.salt))
    }

    public static func total(_ items: [Nutrients]) -> Nutrients {
        items.reduce(into: Nutrients.zero.withZeroOptionals()) { acc, n in
            acc = acc + n.withZeroOptionals()
        }
    }

    func withZeroOptionals() -> Nutrients {
        Nutrients(
            kcal: kcal, kj: kj ?? 0, fat: fat, saturatedFat: saturatedFat ?? 0, carbs: carbs,
            sugars: sugars ?? 0, fiber: fiber ?? 0, protein: protein, salt: salt ?? 0)
    }
}

public enum QuantityConverter {
    public static func amount(
        quantity: Double, unit: QuantityUnit, servingLabel: String?, servings: [Serving]
    ) -> Double? {
        switch unit {
        case .g, .ml:
            return quantity
        case .serving:
            let serving = servingLabel.flatMap { label in servings.first { $0.label == label } }
                ?? servings.first
            return serving.map { $0.grams * quantity }
        }
    }
}
