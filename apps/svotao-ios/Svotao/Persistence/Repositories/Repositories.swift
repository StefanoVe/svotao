import Foundation
import NutritionCore
import SwiftData

enum Day {
    static func start(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

    static func today(calendar: Calendar = .current) -> Date { start(of: .now, calendar: calendar) }

    static func adding(_ days: Int, to day: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: days, to: day) ?? day
    }
}

struct DayTotals {
    var eaten: Nutrients
    var waterMl: Int
    var bySlot: [MealSlot: Nutrients]
}

@MainActor
struct DiaryRepository {
    let context: ModelContext

    func entries(on day: Date) throws -> [DiaryEntry] {
        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        let descriptor = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.day >= start && $0.day < end },
            sortBy: [SortDescriptor(\.loggedAt)])
        return try context.fetch(descriptor)
    }

    func totals(on day: Date) throws -> DayTotals {
        let entries = try entries(on: day)
        var bySlot: [MealSlot: Nutrients] = [:]
        for slot in MealSlot.allCases {
            bySlot[slot] = Nutrients.total(entries.filter { $0.mealSlot == slot }.map(\.nutrientsSnapshot))
        }
        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        let water = try context.fetch(
            FetchDescriptor<WaterLog>(predicate: #Predicate { $0.day >= start && $0.day < end }))
        return DayTotals(
            eaten: Nutrients.total(entries.map(\.nutrientsSnapshot)),
            waterMl: water.reduce(0) { $0 + $1.ml },
            bySlot: bySlot)
    }

    static func snapshot(
        food: Food?, recipe: Recipe?, quantity: Double, unit: QuantityUnit, servingLabel: String?
    ) -> Nutrients? {
        if let food {
            guard let amount = QuantityConverter.amount(
                quantity: quantity, unit: unit, servingLabel: servingLabel, servings: food.servings)
            else { return nil }
            return food.nutrients.forAmount(amount)
        }
        if let recipe {
            let ingredients = recipe.ingredients.compactMap { ing -> RecipeIngredientValue? in
                guard let f = ing.food else { return nil }
                return RecipeIngredientValue(nutrientsPer100: f.nutrients, grams: ing.grams)
            }
            switch unit {
            case .serving:
                return RecipeMath.perServing(ingredients, servings: max(recipe.servings, 1)).scaled(by: quantity)
            case .g, .ml:
                return RecipeMath.per100g(ingredients, cookedWeightG: recipe.cookedWeightG).forAmount(quantity)
            }
        }
        return nil
    }

    @discardableResult
    func log(
        food: Food? = nil, recipe: Recipe? = nil, quantity: Double, unit: QuantityUnit,
        servingLabel: String? = nil, slot: MealSlot, day: Date, origin: EntryOrigin
    ) throws -> DiaryEntry {
        try record(
            food: food, recipe: recipe, quantity: quantity, unit: unit, servingLabel: servingLabel,
            slot: slot, day: day, origin: origin, nutritionEstimated: food?.source == .aiEstimate)
    }

    @discardableResult
    private func record(
        food: Food?, recipe: Recipe?, quantity: Double, unit: QuantityUnit, servingLabel: String?,
        slot: MealSlot, day: Date, origin: EntryOrigin, nutritionEstimated: Bool,
        readySnapshot: Nutrients? = nil
    ) throws -> DiaryEntry {
        guard quantity > 0,
            let snap = readySnapshot ?? Self.snapshot(
                food: food, recipe: recipe, quantity: quantity, unit: unit, servingLabel: servingLabel)
        else { throw RepositoryError.invalidQuantity }
        let entry = DiaryEntry(
            day: Day.start(of: day), mealSlot: slot, food: food, recipe: recipe, quantity: quantity,
            unit: unit, servingLabel: servingLabel, nutrientsSnapshot: snap, origin: origin)
        entry.nutritionEstimated = nutritionEstimated
        context.insert(entry)
        if let food, food.lastUsedAt.map({ entry.loggedAt > $0 }) ?? true {
            food.lastUsedAt = entry.loggedAt
        }
        try context.save()
        DiaryEvents.didChange(entry: entry, kind: .created)
        return entry
    }

    func update(
        _ entry: DiaryEntry, quantity: Double, unit: QuantityUnit, servingLabel: String?,
        slot: MealSlot, day: Date
    ) throws {
        guard quantity > 0,
            let snap = snapshot(for: entry, quantity: quantity, unit: unit, servingLabel: servingLabel)
        else { throw RepositoryError.invalidQuantity }
        entry.quantity = quantity
        entry.unit = unit
        entry.servingLabel = servingLabel
        entry.mealSlot = slot
        entry.day = Day.start(of: day)
        entry.nutrientsSnapshot = snap
        entry.healthKitSyncVersion += 1
        entry.updatedAt = .now
        try context.save()
        DiaryEvents.didChange(entry: entry, kind: .updated)
    }

    func replaceValues(_ entry: DiaryEntry, per100: Nutrients) throws {
        guard let grams = QuantityConverter.amount(
            quantity: entry.quantity, unit: entry.unit, servingLabel: entry.servingLabel,
            servings: entry.food?.servings ?? [])
        else { throw RepositoryError.invalidQuantity }
        entry.nutrientsSnapshot = per100.forAmount(grams)
        entry.nutritionEstimated = false
        entry.healthKitSyncVersion += 1
        entry.updatedAt = .now
        try context.save()
        DiaryEvents.didChange(entry: entry, kind: .updated)
    }

    func replaceFood(_ entry: DiaryEntry, with food: Food) throws {
        guard let snap = Self.snapshot(
            food: food, recipe: nil, quantity: entry.quantity, unit: entry.unit,
            servingLabel: entry.servingLabel)
        else { throw RepositoryError.invalidQuantity }
        entry.food = food
        entry.recipe = nil
        entry.nutrientsSnapshot = snap
        entry.nutritionEstimated = food.source == .aiEstimate
        entry.healthKitSyncVersion += 1
        entry.updatedAt = .now
        try context.save()
        DiaryEvents.didChange(entry: entry, kind: .updated)
    }

    func snapshot(
        for entry: DiaryEntry, quantity: Double, unit: QuantityUnit, servingLabel: String?
    ) -> Nutrients? {
        guard quantity > 0 else { return nil }
        if let food = entry.food,
            let oldGrams = QuantityConverter.amount(
                quantity: entry.quantity, unit: entry.unit, servingLabel: entry.servingLabel,
                servings: food.servings),
            let newGrams = QuantityConverter.amount(
                quantity: quantity, unit: unit, servingLabel: servingLabel, servings: food.servings),
            oldGrams > 0
        {
            return entry.nutrientsSnapshot.scaled(by: newGrams / oldGrams)
        }
        return Self.snapshot(
            food: entry.food, recipe: entry.recipe, quantity: quantity, unit: unit,
            servingLabel: servingLabel)
    }

    func delete(_ entry: DiaryEntry) throws {
        let id = entry.id
        context.delete(entry)
        try context.save()
        DiaryEvents.didDelete(entryId: id)
    }

    func duplicate(
        _ entry: DiaryEntry, quantity: Double, unit: QuantityUnit, servingLabel: String?,
        slot: MealSlot, day: Date
    ) throws {
        guard let snap = snapshot(for: entry, quantity: quantity, unit: unit, servingLabel: servingLabel)
        else { throw RepositoryError.invalidQuantity }
        try record(
            food: entry.food, recipe: entry.recipe, quantity: quantity, unit: unit,
            servingLabel: servingLabel, slot: slot, day: day, origin: .copy,
            nutritionEstimated: entry.nutritionEstimated, readySnapshot: snap)
    }

    func copy(_ entries: [DiaryEntry], to day: Date, slot: MealSlot? = nil) throws {
        for e in entries {
            try duplicate(
                e, quantity: e.quantity, unit: e.unit, servingLabel: e.servingLabel,
                slot: slot ?? e.mealSlot, day: day)
        }
    }

    func logWater(ml: Int, day: Date, origin: EntryOrigin) throws {
        guard ml > 0 else { throw RepositoryError.invalidQuantity }
        context.insert(WaterLog(day: Day.start(of: day), ml: ml, origin: origin))
        try context.save()
        DiaryEvents.didChangeWater()
    }
}

@MainActor
struct FoodRepository {
    let context: ModelContext

    func food(barcode: String) throws -> Food? {
        var d = FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == barcode })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func search(_ text: String, limit: Int = 30) throws -> [Food] {
        guard limit > 0 else { return [] }
        let q = text.trimmingCharacters(in: .whitespaces)
        let favourites = try fetchFoods(matching: q, favourite: true, limit: limit)
        let remaining = limit - favourites.count
        guard remaining > 0 else { return favourites }
        return favourites + (try fetchFoods(matching: q, favourite: false, limit: remaining))
    }

    private func fetchFoods(matching q: String, favourite: Bool, limit: Int) throws -> [Food] {
        var descriptor: FetchDescriptor<Food>
        if q.isEmpty {
            descriptor = FetchDescriptor<Food>(predicate: #Predicate {
                !$0.isArchived && $0.isFavorite == favourite
            })
        } else {
            descriptor = FetchDescriptor<Food>(predicate: #Predicate {
                !$0.isArchived && $0.isFavorite == favourite
                    && ($0.name.localizedStandardContains(q)
                        || ($0.brand?.localizedStandardContains(q) ?? false))
            })
        }
        descriptor.sortBy = [SortDescriptor(\.lastUsedAt, order: .reverse)]
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    func backfillLastUsedAt() throws {
        let foods = try context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.lastUsedAt == nil }))
        var changed = false
        for food in foods {
            guard let newest = food.entries.map(\.loggedAt).max() else { continue }
            food.lastUsedAt = newest
            changed = true
        }
        if changed { try context.save() }
    }

    func remove(_ food: Food) throws {
        let referencedByRecipe = try context.fetch(FetchDescriptor<RecipeIngredient>())
            .contains { $0.food?.id == food.id }
        if food.entries.isEmpty && !referencedByRecipe {
            context.delete(food)
        } else {
            food.isArchived = true
            food.updatedAt = .now
        }
        try context.save()
    }
}

@MainActor
struct TargetRepository {
    let context: ModelContext

    func profile() throws -> Profile? { try context.fetch(FetchDescriptor<Profile>()).first }

    func current(on day: Date = .now) throws -> TargetSet? {
        let d = Day.start(of: day)
        var desc = FetchDescriptor<TargetSet>(
            predicate: #Predicate { $0.effectiveFrom <= d },
            sortBy: [SortDescriptor(\.effectiveFrom, order: .reverse)])
        desc.fetchLimit = 1
        return try context.fetch(desc).first
    }

    func latestWeight() throws -> WeightLog? {
        var desc = FetchDescriptor<WeightLog>(sortBy: [SortDescriptor(\.measuredAt, order: .reverse)])
        desc.fetchLimit = 1
        return try context.fetch(desc).first
    }

    func save(_ computed: ComputedTargets, source: TargetSource, from day: Date = .now,
              belowFloorConfirmed: Bool = false, waterMl: Int? = nil) throws {
        let d = Day.start(of: day)
        let existing = try context.fetch(
            FetchDescriptor<TargetSet>(predicate: #Predicate { $0.effectiveFrom == d })).first
        let currentWater = try current()?.waterMl
        let water = waterMl ?? currentWater ?? 2000
        if let existing { context.delete(existing) }
        context.insert(TargetSet(
            effectiveFrom: d, kcal: computed.kcal, proteinG: computed.proteinG,
            carbsG: computed.carbsG, fatG: computed.fatG, waterMl: water, source: source,
            belowFloorConfirmed: belowFloorConfirmed))
        try context.save()
    }

    func recomputeIfAutomatic(now: Date = .now) throws {
        guard let profile = try profile(), let weight = try latestWeight() else { return }
        if let cur = try current(), cur.source != .computed { return }
        let input = TargetInput(
            sex: Sex(rawValue: profile.sexRaw) ?? .female, birthDate: profile.birthDate,
            heightCm: profile.heightCm, weightKg: weight.kg,
            activityLevel: ActivityLevel(rawValue: profile.activityLevelRaw) ?? .sedentary,
            goal: Goal(rawValue: profile.goalRaw) ?? .maintain, weeklyRateKg: profile.weeklyRateKg)
        try save(TargetCalculator.compute(input, now: now), source: .computed, from: now)
    }

    func logWeight(kg: Double, on day: Date = .now) throws {
        guard WeightLog.kgRange.contains(kg) else { throw RepositoryError.outOfRange }
        let d = Day.start(of: day)
        let svotao = WeightSource.svotao.rawValue
        let sameDay = try context.fetch(FetchDescriptor<WeightLog>(
            predicate: #Predicate { $0.day == d && $0.sourceRaw == svotao }))
        sameDay.forEach(context.delete)
        context.insert(WeightLog(day: d, measuredAt: max(day, d), kg: kg, source: .svotao))
        try context.save()
        try recomputeIfAutomatic()
        DiaryEvents.didChangeWeight()
    }
}

enum RepositoryError: LocalizedError {
    case invalidQuantity, outOfRange, incompleteProduct

    var errorDescription: String? {
        switch self {
        case .invalidQuantity: String(localized: "Quantità non valida.")
        case .outOfRange: String(localized: "Valore fuori dall'intervallo consentito.")
        case .incompleteProduct: String(localized: "Il prodotto non ha tutti i valori obbligatori.")
        }
    }
}

@MainActor
enum DiaryEvents {
    enum Kind { case created, updated }

    static var entryChanged: [(DiaryEntry, Kind) -> Void] = []
    static var entryDeleted: [(UUID) -> Void] = []
    static var waterChanged: [() -> Void] = []
    static var weightChanged: [() -> Void] = []

    static func didChange(entry: DiaryEntry, kind: Kind) { entryChanged.forEach { $0(entry, kind) } }
    static func didDelete(entryId: UUID) { entryDeleted.forEach { $0(entryId) } }
    static func didChangeWater() { waterChanged.forEach { $0() } }
    static func didChangeWeight() { weightChanged.forEach { $0() } }
}
