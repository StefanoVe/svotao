import FoodLookup
import Foundation
import NutritionCore

public enum AssistantAnswerError: Error, Equatable, Sendable {
    case invalid
}

public struct InterpretedFood: Equatable, Sendable {
    public let displayName: String
    public let query: String
    public let altQueries: [String]
    public let quantity: Double?
    public let unit: PortionUnit
    public let grams: Double?
    public let portionAssumed: Bool
    public let meal: MealSlot?
    public let day: DayToken

    public init(
        displayName: String, query: String, altQueries: [String], quantity: Double?, unit: PortionUnit,
        grams: Double?, portionAssumed: Bool, meal: MealSlot?, day: DayToken
    ) {
        self.displayName = displayName
        self.query = query
        self.altQueries = altQueries
        self.quantity = quantity
        self.unit = unit
        self.grams = grams
        self.portionAssumed = portionAssumed
        self.meal = meal
        self.day = day
    }
}

public enum InterpretAnswer: Equatable, Sendable {
    case foods([InterpretedFood])
    case nothing
}

public enum PhotoKind: String, Equatable, Sendable, Decodable {
    case food
    case barcode
    case nutritionTable
}

public struct PhotoFood: Equatable, Sendable {
    public let food: InterpretedFood
    public let description: String

    public init(food: InterpretedFood, description: String) {
        self.food = food
        self.description = description
    }
}

public struct PhotoAnswer: Equatable, Sendable {
    public let kind: PhotoKind
    public let barcode: String?
    public let foods: [PhotoFood]

    public init(kind: PhotoKind, barcode: String?, foods: [PhotoFood]) {
        self.kind = kind
        self.barcode = barcode
        self.foods = foods
    }
}

public struct FoodChoice: Equatable, Sendable {
    public let foodIndex: Int
    public let candidateId: String?
    public let alternativeIds: [String]

    public init(foodIndex: Int, candidateId: String?, alternativeIds: [String]) {
        self.foodIndex = foodIndex
        self.candidateId = candidateId
        self.alternativeIds = alternativeIds
    }
}

public struct ChooseFood: Equatable, Sendable {
    public static let candidateLimit = 10

    public let foodIndex: Int
    public let displayName: String
    public let query: String
    public let rejectedIds: Set<String>
    public let candidates: [SearchCandidate]

    public init(
        foodIndex: Int, displayName: String, query: String, rejectedIds: Set<String>,
        candidates: [SearchCandidate]
    ) {
        self.foodIndex = foodIndex
        self.displayName = displayName
        self.query = query
        self.rejectedIds = rejectedIds
        self.candidates = candidates
    }

    public var sentCandidates: [SearchCandidate] {
        Array(candidates.filter { !rejectedIds.contains($0.id) }.prefix(Self.candidateLimit))
    }
}

public struct RequeryAnswer: Equatable, Sendable {
    public let query: String
    public let altQueries: [String]

    public init(query: String, altQueries: [String]) {
        self.query = query
        self.altQueries = altQueries
    }
}

public struct EstimateAnswer: Equatable, Sendable {
    public let name: String
    public let basis: Basis
    public let per100: Nutrients
    public let portionGrams: Double
    public let consistencyWarning: Bool
    public let reason: String?

    public init(
        name: String, basis: Basis, per100: Nutrients, portionGrams: Double, consistencyWarning: Bool,
        reason: String? = nil
    ) {
        self.name = name
        self.basis = basis
        self.per100 = per100
        self.portionGrams = portionGrams
        self.consistencyWarning = consistencyWarning
        self.reason = reason
    }
}

public struct PortionFood: Equatable, Sendable {
    public let foodIndex: Int
    public let sentServings: [Serving]

    public init(foodIndex: Int, servings: [Serving]) {
        self.foodIndex = foodIndex
        sentServings = Array(servings.compactMap(Self.sentServing).prefix(PortionLimits.servingsSent))
    }

    private static func sentServing(_ serving: Serving) -> Serving? {
        guard serving.grams > 0 else { return nil }
        let label = String(
            serving.label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(PortionLimits.servingLabelLength))
        guard !label.isEmpty else { return nil }
        return Serving(label: label, grams: serving.grams)
    }
}

public struct PortionsAnswer: Equatable, Sendable {
    public let decisions: [PortionDecision]

    public init(decisions: [PortionDecision]) {
        self.decisions = decisions
    }
}

public enum AssistantAnswers {
    public static func estimate(_ text: String) throws(AssistantAnswerError) -> EstimateAnswer {
        let dto: EstimateDTO = try decodeObject(text)
        return try dto.validated()
    }

    public static func requery(_ text: String) throws(AssistantAnswerError) -> RequeryAnswer {
        let dto: RequeryDTO = try decodeObject(text)
        return try dto.validated()
    }

    public static func interpret(_ text: String) throws(AssistantAnswerError) -> InterpretAnswer {
        let dto: InterpretDTO = try decodeObject(text)
        switch dto.kind {
        case .none:
            return .nothing
        case .foods:
            guard dto.foods.count <= 8 else { throw .invalid }
            var foods: [InterpretedFood] = []
            for food in dto.foods {
                foods.append(try food.validated())
            }
            return foods.isEmpty ? .nothing : .foods(foods)
        }
    }

    public static func portions(_ text: String, for foods: [PortionFood]) throws(AssistantAnswerError) -> PortionsAnswer {
        let dto: PortionsDTO = try decodeObject(text)
        guard dto.kind == "portions" else { throw .invalid }
        let answered = dto.portions.map(\.foodIndex)
        guard Set(answered).count == answered.count, Set(answered) == Set(foods.map(\.foodIndex)) else {
            throw .invalid
        }
        var decisions: [PortionDecision] = []
        for entry in dto.portions {
            decisions.append(try validate(entry, against: foods))
        }
        return PortionsAnswer(decisions: decisions.sorted { $0.foodIndex < $1.foodIndex })
    }

    private static func validate(
        _ entry: PortionDTO, against foods: [PortionFood]
    ) throws(AssistantAnswerError) -> PortionDecision {
        guard let food = foods.first(where: { $0.foodIndex == entry.foodIndex }) else { throw .invalid }
        guard
            entry.quantity > 0, entry.quantity <= PortionLimits.maxQuantity,
            entry.grams > 0, entry.grams <= PortionLimits.maxGrams,
            let unit = PortionUnit(rawValue: entry.unit)
        else { throw .invalid }
        let reason = try trimmedText(entry.reason, lengths: PortionLimits.reasonLength)
        if let servingUsed = entry.servingUsed {
            let serving = try matchingServing(servingUsed, in: food)
            let expected = entry.quantity * serving.grams
            guard abs(entry.grams - expected) <= expected * PortionLimits.servingTolerance else { throw .invalid }
            return PortionDecision(
                foodIndex: entry.foodIndex, quantity: entry.quantity, unit: unit, grams: entry.grams,
                servingUsed: serving.label, portionAssumed: entry.portionAssumed, reason: reason)
        }
        switch unit {
        case .g, .ml:
            guard abs(entry.grams - entry.quantity) <= entry.quantity * PortionLimits.statedTolerance else {
                throw .invalid
            }
        case .serving, .piece:
            guard entry.portionAssumed else { throw .invalid }
        }
        return PortionDecision(
            foodIndex: entry.foodIndex, quantity: entry.quantity, unit: unit, grams: entry.grams,
            servingUsed: nil, portionAssumed: entry.portionAssumed, reason: reason)
    }

    private static func matchingServing(_ label: String, in food: PortionFood) throws(AssistantAnswerError) -> Serving {
        let wanted = normalizedLabel(label)
        guard let serving = food.sentServings.first(where: { normalizedLabel($0.label) == wanted }) else {
            throw .invalid
        }
        return serving
    }

    private static func normalizedLabel(_ label: String) -> String {
        label.lowercased().filter { !$0.isWhitespace }
    }

    public static func describe(_ text: String) throws(AssistantAnswerError) -> PhotoAnswer {
        let dto: DescribeDTO = try decodeObject(text)
        let barcode = try validatedBarcode(dto.barcode)
        switch dto.kind {
        case .none:
            return PhotoAnswer(kind: dto.photoKind, barcode: barcode, foods: [])
        case .foods:
            guard dto.foods.count <= 8 else { throw .invalid }
            var foods: [PhotoFood] = []
            for food in dto.foods {
                foods.append(try food.validated())
            }
            return PhotoAnswer(kind: dto.photoKind, barcode: barcode, foods: foods)
        }
    }

    public static func choices(_ text: String, for foods: [ChooseFood]) throws(AssistantAnswerError) -> [FoodChoice] {
        let dto: ChooseDTO = try decodeObject(text)
        let indexes = dto.choices.map(\.foodIndex)
        guard Set(indexes).count == indexes.count, Set(indexes) == Set(foods.map(\.foodIndex)) else {
            throw .invalid
        }
        var result: [FoodChoice] = []
        for choice in dto.choices {
            result.append(try validate(choice, against: foods))
        }
        return result.sorted { $0.foodIndex < $1.foodIndex }
    }

    private static func validate(_ choice: ChoiceDTO, against foods: [ChooseFood]) throws(AssistantAnswerError) -> FoodChoice {
        guard let food = foods.first(where: { $0.foodIndex == choice.foodIndex }) else { throw .invalid }
        let sent = Set(food.sentCandidates.map(\.id))
        if let candidateId = choice.candidateId, !sent.contains(candidateId) {
            throw .invalid
        }
        guard choice.alternativeIds.count <= 5 else { throw .invalid }
        for alternative in choice.alternativeIds {
            guard sent.contains(alternative), alternative != choice.candidateId else { throw .invalid }
        }
        return FoodChoice(
            foodIndex: choice.foodIndex, candidateId: choice.candidateId, alternativeIds: choice.alternativeIds)
    }

    private static func validatedBarcode(_ value: String?) throws(AssistantAnswerError) -> String? {
        guard let value else { return nil }
        guard (8...14).contains(value.count), value.unicodeScalars.allSatisfy({ (48...57).contains($0.value) })
        else { throw .invalid }
        return BarcodeValidator.isValid(value) ? value : nil
    }

    private static func decodeObject<T: Decodable>(_ text: String) throws(AssistantAnswerError) -> T {
        let data = try jsonObjectData(from: text)
        guard let decoded = try? JSONDecoder().decode(T.self, from: data) else { throw .invalid }
        return decoded
    }

    private static func jsonObjectData(from text: String) throws(AssistantAnswerError) -> Data {
        var body = unfenced(text.trimmingCharacters(in: .whitespacesAndNewlines))
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard body.hasPrefix("{"), body.hasSuffix("}") else { throw .invalid }
        return Data(body.utf8)
    }

    private static func unfenced(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        guard lines.count >= 2,
              lines[0].trimmingCharacters(in: .whitespaces).hasPrefix("```"),
              lines[lines.count - 1].trimmingCharacters(in: .whitespaces) == "```"
        else {
            return text
        }
        lines.removeFirst()
        lines.removeLast()
        return lines.joined(separator: "\n")
    }
}

private enum AnswerKind: String, Decodable {
    case foods
    case none
}

private struct InterpretDTO: Decodable {
    let kind: AnswerKind
    let foods: [FoodDTO]
}

private struct FoodDTO: Decodable {
    let displayName: String
    let query: String
    let altQueries: [String]
    let quantity: Double?
    let unitName: String
    let grams: Double?
    let portionAssumed: Bool
    let meal: MealSlot?
    let day: DayToken

    enum CodingKeys: String, CodingKey {
        case displayName, query, altQueries, quantity, unit, grams, portionAssumed, meal, day
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try container.decode(String.self, forKey: .displayName)
        query = try container.decode(String.self, forKey: .query)
        altQueries = try container.decode([String].self, forKey: .altQueries)
        quantity = try container.requiredNullable(Double.self, forKey: .quantity)
        unitName = try container.decode(String.self, forKey: .unit)
        grams = try container.requiredNullable(Double.self, forKey: .grams)
        portionAssumed = try container.decode(Bool.self, forKey: .portionAssumed)
        meal = try container.requiredNullable(MealSlot.self, forKey: .meal)
        day = try container.decode(DayToken.self, forKey: .day)
    }

    func validated() throws(AssistantAnswerError) -> InterpretedFood {
        let name = try trimmedText(displayName, lengths: 1...80)
        let search = try trimmedText(query, lengths: 2...80)
        guard altQueries.count <= 2 else { throw .invalid }
        var alternatives: [String] = []
        for alternative in altQueries {
            alternatives.append(try trimmedText(alternative, lengths: 2...80))
        }
        if let quantity, !(quantity > 0 && quantity <= PortionLimits.maxQuantity) { throw .invalid }
        guard let unit = PortionUnit(rawValue: unitName) else { throw .invalid }
        if unit == .g || unit == .ml, quantity == nil { throw .invalid }
        if let grams, !(grams > 0 && grams <= PortionLimits.maxGrams) { throw .invalid }
        return InterpretedFood(
            displayName: name, query: search, altQueries: alternatives, quantity: quantity, unit: unit,
            grams: grams, portionAssumed: portionAssumed, meal: meal, day: try validatedDay())
    }

    private func validatedDay() throws(AssistantAnswerError) -> DayToken {
        if day.kind == .weekday, !(day.weekday.map { (1...7).contains($0) } ?? false) { throw .invalid }
        if day.kind == .date, !(day.dayOfMonth.map { (1...31).contains($0) } ?? false) { throw .invalid }
        if let weekday = day.weekday, !(1...7).contains(weekday) { throw .invalid }
        if let dayOfMonth = day.dayOfMonth, !(1...31).contains(dayOfMonth) { throw .invalid }
        if let month = day.month, !(1...12).contains(month) { throw .invalid }
        return day
    }

}

private func trimmedText(_ value: String, lengths: ClosedRange<Int>) throws(AssistantAnswerError) -> String {
    let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard lengths.contains(result.count) else { throw .invalid }
    return result
}

private struct DescribeDTO: Decodable {
    let kind: AnswerKind
    let photoKind: PhotoKind
    let barcode: String?
    let foods: [PhotoFoodDTO]

    enum CodingKeys: String, CodingKey {
        case kind, photoKind, barcode, foods
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(AnswerKind.self, forKey: .kind)
        photoKind = try container.decode(PhotoKind.self, forKey: .photoKind)
        barcode = try container.requiredNullable(String.self, forKey: .barcode)
        foods = try container.decode([PhotoFoodDTO].self, forKey: .foods)
    }
}

private struct PhotoFoodDTO: Decodable {
    let food: FoodDTO
    let description: String

    enum CodingKeys: String, CodingKey {
        case description
    }

    init(from decoder: any Decoder) throws {
        food = try FoodDTO(from: decoder)
        description = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .description)
    }

    func validated() throws(AssistantAnswerError) -> PhotoFood {
        PhotoFood(food: try food.validated(), description: try trimmedText(description, lengths: 1...200))
    }
}

private struct EstimateDTO: Decodable {
    let name: String
    let basisName: String
    let per100: Per100DTO
    let portionGrams: Double
    let reason: String?

    enum CodingKeys: String, CodingKey {
        case name, basisName = "basis", per100, portionGrams, reason
    }

    func validated() throws(AssistantAnswerError) -> EstimateAnswer {
        let title = try trimmedText(name, lengths: 1...80)
        guard let basis = Basis(rawValue: basisName) else { throw .invalid }
        guard portionGrams >= 1, portionGrams <= 2000 else { throw .invalid }
        let nutrients = try per100.validated()
        let validation = NutrientValidation.validate(nutrients, basis: basis)
        guard validation.isValid else { throw .invalid }
        let explanation: String?
        if let reason {
            explanation = try trimmedText(reason, lengths: PortionLimits.reasonLength)
        } else {
            explanation = nil
        }
        return EstimateAnswer(
            name: title, basis: basis, per100: nutrients, portionGrams: portionGrams,
            consistencyWarning: validation.consistencyWarning, reason: explanation)
    }
}

private struct Per100DTO: Decodable {
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let saturatedFat: Double?
    let sugars: Double?
    let fiber: Double?
    let salt: Double?

    func validated() throws(AssistantAnswerError) -> Nutrients {
        guard (0...900).contains(kcal), (0...100).contains(protein), (0...100).contains(carbs),
              (0...100).contains(fat), protein + carbs + fat <= 105
        else { throw .invalid }
        for optional in [saturatedFat, sugars, fiber, salt] {
            guard optional.map({ (0...100).contains($0) }) ?? true else { throw .invalid }
        }
        return Nutrients(
            kcal: kcal, fat: fat, saturatedFat: saturatedFat, carbs: carbs, sugars: sugars, fiber: fiber,
            protein: protein, salt: salt)
    }
}

private struct PortionsDTO: Decodable {
    let kind: String
    let portions: [PortionDTO]
}

private struct PortionDTO: Decodable {
    let foodIndex: Int
    let quantity: Double
    let unit: String
    let grams: Double
    let servingUsed: String?
    let portionAssumed: Bool
    let reason: String

    enum CodingKeys: String, CodingKey {
        case foodIndex, quantity, unit, grams, servingUsed, portionAssumed, reason
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        foodIndex = try container.decode(Int.self, forKey: .foodIndex)
        quantity = try container.decode(Double.self, forKey: .quantity)
        unit = try container.decode(String.self, forKey: .unit)
        grams = try container.decode(Double.self, forKey: .grams)
        servingUsed = try container.requiredNullable(String.self, forKey: .servingUsed)
        portionAssumed = try container.decode(Bool.self, forKey: .portionAssumed)
        reason = try container.decode(String.self, forKey: .reason)
    }
}

private struct RequeryDTO: Decodable {
    let query: String
    let altQueries: [String]

    func validated() throws(AssistantAnswerError) -> RequeryAnswer {
        let search = try trimmedText(query, lengths: 2...80)
        guard altQueries.count <= 2 else { throw .invalid }
        var alternatives: [String] = []
        for alternative in altQueries {
            alternatives.append(try trimmedText(alternative, lengths: 2...80))
        }
        return RequeryAnswer(query: search, altQueries: alternatives)
    }
}

private struct ChooseDTO: Decodable {
    let choices: [ChoiceDTO]
}

private struct ChoiceDTO: Decodable {
    let foodIndex: Int
    let candidateId: String?
    let alternativeIds: [String]

    enum CodingKeys: String, CodingKey {
        case foodIndex, candidateId, alternativeIds
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        foodIndex = try container.decode(Int.self, forKey: .foodIndex)
        candidateId = try container.requiredNullable(String.self, forKey: .candidateId)
        alternativeIds = try container.decode([String].self, forKey: .alternativeIds)
    }
}

private extension KeyedDecodingContainer {
    func requiredNullable<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? {
        guard contains(key) else {
            throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "missing key"))
        }
        return try decode(T?.self, forKey: key)
    }
}
