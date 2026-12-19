import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

typealias AnswerInput<Value> = (source: AssistantAnswersSource, expected: Value?)

enum AssistantAnswersSource: Sendable {
    case fixture(String)
    case text(String)

    func text() throws -> String {
        switch self {
        case let .fixture(name): String(decoding: try loadAssistantFixture(named: name), as: UTF8.self)
        case let .text(value): value
        }
    }
}

private struct AnswerEntry: Decodable {
    let label: String
    let text: String?
    let fixture: String?
}

private func answerRows<Value: Equatable & Sendable>(_ name: String, accepted: [String: Value]) -> [Row<AnswerInput<Value>>] {
    let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "assistant/answers")!
    let entries = try! JSONDecoder().decode([AnswerEntry].self, from: Data(contentsOf: url))
    return entries.map { entry in
        let source = entry.fixture.map { AssistantAnswersSource.fixture($0) } ?? .text(entry.text ?? "")
        return Row(entry.label, (source, accepted[entry.label]))
    }
}

private func expectOutcome<Value: Equatable>(_ expected: Value?, _ decode: () throws -> Value) {
    do {
        #expect(try decode() == expected)
    } catch {
        #expect(expected == nil)
    }
}

private func kebabFood(quantity: Double? = 1, unit: PortionUnit = .piece, grams: Double?) -> InterpretedFood {
    InterpretedFood(
        displayName: "Panino kebab", query: "panino kebab", altQueries: [], quantity: quantity, unit: unit,
        grams: grams, portionAssumed: true, meal: nil, day: DayToken(kind: .none))
}

private func soffioFood() -> InterpretedFood {
    InterpretedFood(
        displayName: "Soffio alla granella di pistacchio", query: "soffio granella pistacchio", altQueries: ["soffio pistacchio"], quantity: 1,
        unit: .serving, grams: 30, portionAssumed: true, meal: .dinner, day: DayToken(kind: .yesterday, weekday: nil, dayOfMonth: nil, month: nil))
}

private func candidate(_ provider: ProviderID, _ name: String, _ productId: String, kcal: Double, brand: String? = nil) -> SearchCandidate {
    SearchCandidate(
        provider: provider, name: name, brand: brand, productId: productId, basis: .per100g,
        nutrients: Nutrients(kcal: kcal, fat: 28, carbs: 58, protein: 7.5))
}

private func chooseFoodSet() -> [ChooseFood] {
    let yazio = candidate(.yazio, "Soffio pistacchio", "abc123", kcal: 520, brand: "Marca")
    let off = candidate(.openFoodFacts, "Soffio", "8000000000017", kcal: 500)
    let rejected = candidate(.openFoodFacts, "Soffio vecchio", "9000000000001", kcal: 480)
    let library = candidate(.library, "Mela", "7", kcal: 52)
    let yazioMela = candidate(.yazio, "Mela rossa", "def456", kcal: 50)
    return [
        ChooseFood(
            foodIndex: 0, displayName: "Soffio alla granella di pistacchio", query: "soffio granella pistacchio",
            rejectedIds: ["openFoodFacts:9000000000001"], candidates: [yazio, off, rejected]),
        ChooseFood(foodIndex: 1, displayName: "Mela", query: "mela", rejectedIds: [], candidates: [library, yazioMela]),
    ]
}

private let pastaDescription = "Piatto fondo di spaghetti al sugo di pomodoro con basilico, porzione abbondante."

private let pastaPhoto = PhotoFood(
    food: InterpretedFood(
        displayName: "Pasta al pomodoro", query: "pasta al pomodoro", altQueries: ["spaghetti al pomodoro"], quantity: 1, unit: .serving, grams: 320,
        portionAssumed: true, meal: nil, day: DayToken(kind: .none)),
    description: pastaDescription)

private let pastaEstimate = EstimateAnswer(
    name: "Pasta al pomodoro", basis: .per100g, per100: Nutrients(kcal: 155, fat: 2.6, carbs: 28, protein: 5.2), portionGrams: 320, consistencyWarning: false)

private func portionDecision(
    _ foodIndex: Int, _ quantity: Double, _ unit: PortionUnit, _ grams: Double, serving: String? = nil, assumed: Bool = true,
    reason: String = "un panino medio"
) -> PortionDecision {
    PortionDecision(foodIndex: foodIndex, quantity: quantity, unit: unit, grams: grams, servingUsed: serving, portionAssumed: assumed, reason: reason)
}

private func sentPortionFoods() -> [PortionFood] {
    [
        PortionFood(foodIndex: 0, servings: [Serving(label: "fetta", grams: 7), Serving(label: "porzione", grams: 30)]),
        PortionFood(foodIndex: 1, servings: []),
    ]
}

private let storedSecondDecision = portionDecision(1, 150, .g, 150, assumed: false)
private let firstPortionDecision = portionDecision(0, 1, .piece, 300)

private let interpretAccepted: [String: InterpretAnswer] = [
    "one food fixture decodes": .foods([soffioFood()]),
    "one code fence around the object": .foods([soffioFood()]),
    "kind none is nothing recognised, not an error": .nothing,
    "null grams when the portion was not stated in grams": .foods([kebabFood(grams: nil)]),
    "grams kept when the user stated them": .foods([kebabFood(quantity: 80, unit: .g, grams: 80)]),
]

private let chooseAccepted: [String: [FoodChoice]] = [
    "valid answer maps every food index": [
        FoodChoice(foodIndex: 0, candidateId: "yazio:abc123", alternativeIds: ["openFoodFacts:8000000000017"]),
        FoodChoice(foodIndex: 1, candidateId: nil, alternativeIds: ["library:7"]),
    ],
]

private let describeAccepted: [String: PhotoAnswer] = [
    "food fixture keeps each food with its description": PhotoAnswer(kind: .food, barcode: nil, foods: [pastaPhoto]),
    "barcode fixture needs no foods": PhotoAnswer(kind: .barcode, barcode: "8000500310427", foods: []),
    "nutrition table fixture needs no foods": PhotoAnswer(kind: .nutritionTable, barcode: nil, foods: []),
    "photo kind food with kind none keeps the photo kind": PhotoAnswer(kind: .food, barcode: nil, foods: []),
    "photo kind barcode with kind none": PhotoAnswer(kind: .barcode, barcode: nil, foods: []),
    "photo kind nutritionTable with kind none": PhotoAnswer(kind: .nutritionTable, barcode: nil, foods: []),
    "barcode with a wrong check digit is dropped": PhotoAnswer(kind: .barcode, barcode: nil, foods: []),
    "null grams for a food in a photo": PhotoAnswer(
            kind: .food, barcode: nil, foods: [PhotoFood(food: kebabFood(grams: nil), description: "un panino grande")]),
]

private let requeryAccepted: [String: RequeryAnswer] = [
    "valid fixture returns the query and alternatives": RequeryAnswer(query: "soffio pistacchio lindt", altQueries: ["lindt pistacchio"]),
    "empty alternative list is accepted": RequeryAnswer(query: "soffio lime", altQueries: []),
]

private let estimateAccepted: [String: EstimateAnswer] = [
    "valid fixture returns the estimate": EstimateAnswer(
        name: "Pasta al pomodoro", basis: .per100g, per100: Nutrients(kcal: 155, fat: 2.6, saturatedFat: 0.4, carbs: 28, sugars: 3.1, fiber: 1.8, protein: 5.2,
            salt: 0.5),
        portionGrams: 320, consistencyWarning: false),
    "macro sum at the limit is accepted": EstimateAnswer(
        name: "Mix", basis: .per100g, per100: Nutrients(kcal: 400, fat: 35, carbs: 35, protein: 35), portionGrams: 50, consistencyWarning: true),
    "energy mismatch is accepted with a warning": EstimateAnswer(
        name: "Acqua gassata", basis: .per100ml, per100: Nutrients(kcal: 400, fat: 5, carbs: 5, protein: 5), portionGrams: 500, consistencyWarning: true),
    "reason is stored when present": EstimateAnswer(
        name: "Pasta al pomodoro", basis: .per100g, per100: Nutrients(kcal: 155, fat: 2.6, carbs: 28, protein: 5.2), portionGrams: 320,
        consistencyWarning: false, reason: "un piatto medio di pasta al pomodoro"),
    "reason absent is nil": pastaEstimate,
    "reason null is nil": pastaEstimate,
]

private let portionsAccepted: [String: PortionsAnswer] = [
    "valid answer decodes one decision per food": PortionsAnswer(
            decisions: [portionDecision(0, 2, .serving, 14, serving: "fetta", assumed: false), storedSecondDecision]),
    "reason is stored trimmed": PortionsAnswer(decisions: [firstPortionDecision, portionDecision(1, 1, .piece, 300, reason: "due pezzi")]),
    "served label matched ignoring case and spacing": PortionsAnswer(
            decisions: [portionDecision(0, 2, .piece, 14, serving: "fetta", assumed: false), storedSecondDecision]),
    "served portion inside 10 percent of quantity times serving": PortionsAnswer(decisions: [
        portionDecision(0, 2, .piece, 15, serving: "fetta", assumed: false), storedSecondDecision,
    ]),
    "stated grams inside 1 percent of quantity": PortionsAnswer(decisions: [firstPortionDecision, portionDecision(1, 150, .g, 151.4, assumed: false)]),
    "reason of exactly 160 characters is accepted": PortionsAnswer(decisions: [
        portionDecision(0, 1, .piece, 300, reason: String(repeating: "a", count: 160)), storedSecondDecision,
    ]),
    "unknown extra keys are ignored": PortionsAnswer(decisions: [firstPortionDecision, storedSecondDecision]),
    "quantity and grams at the limits are accepted": PortionsAnswer(decisions: [portionDecision(0, 5000, .piece, 5000), storedSecondDecision]),
]

private let interpretRows: [Row<AnswerInput<InterpretAnswer>>] = answerRows("interpret", accepted: interpretAccepted)
private let chooseRows: [Row<AnswerInput<[FoodChoice]>>] = answerRows("choose", accepted: chooseAccepted)
private let describeRows: [Row<AnswerInput<PhotoAnswer>>] = answerRows("describe", accepted: describeAccepted)
private let requeryRows: [Row<AnswerInput<RequeryAnswer>>] = answerRows("requery", accepted: requeryAccepted)
private let estimateRows: [Row<AnswerInput<EstimateAnswer>>] = answerRows("estimate", accepted: estimateAccepted)
private let portionRows: [Row<AnswerInput<PortionsAnswer>>] = answerRows("portions", accepted: portionsAccepted)

@Suite struct AssistantAnswersTests {
    @Test(arguments: interpretRows) func interpretAnswers(_ row: Row<AnswerInput<InterpretAnswer>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.interpret(try row.value.source.text()) }
    }

    @Test(arguments: chooseRows) func chooseAnswers(_ row: Row<AnswerInput<[FoodChoice]>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.choices(try row.value.source.text(), for: chooseFoodSet()) }
    }

    @Test(arguments: describeRows) func describeAnswers(_ row: Row<AnswerInput<PhotoAnswer>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.describe(try row.value.source.text()) }
    }

    @Test(arguments: requeryRows) func requeryAnswers(_ row: Row<AnswerInput<RequeryAnswer>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.requery(try row.value.source.text()) }
    }

    @Test(arguments: estimateRows) func estimateAnswers(_ row: Row<AnswerInput<EstimateAnswer>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.estimate(try row.value.source.text()) }
    }

    @Test(arguments: portionRows) func portionAnswers(_ row: Row<AnswerInput<PortionsAnswer>>) throws {
        expectOutcome(row.value.expected) { try AssistantAnswers.portions(try row.value.source.text(), for: sentPortionFoods()) }
    }
}
