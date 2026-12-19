import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

@Suite struct AssistantAnswersTests {
    private func interpretText(_ name: String) throws -> String {
        String(decoding: try loadAssistantFixture(named: name), as: UTF8.self)
    }

    private func soffio() -> InterpretedFood {
        InterpretedFood(
            displayName: "Soffio alla granella di pistacchio", query: "soffio granella pistacchio",
            altQueries: ["soffio pistacchio"], quantity: 1, unit: .serving, grams: 30,
            portionAssumed: true, meal: .dinner, day: DayToken(kind: .yesterday, weekday: nil, dayOfMonth: nil, month: nil))
    }

    private func chooseFoods() -> [ChooseFood] {
        let yazio = SearchCandidate(
            provider: .yazio, name: "Soffio pistacchio", brand: "Marca", productId: "abc123",
            basis: .per100g, nutrients: Nutrients(kcal: 520, fat: 28, carbs: 58, protein: 7.5))
        let off = SearchCandidate(
            provider: .openFoodFacts, name: "Soffio", productId: "8000000000017",
            basis: .per100g, nutrients: Nutrients(kcal: 500, fat: 27, carbs: 55, protein: 7))
        let rejected = SearchCandidate(
            provider: .openFoodFacts, name: "Soffio vecchio", productId: "9000000000001",
            basis: .per100g, nutrients: Nutrients(kcal: 480, fat: 25, carbs: 50, protein: 6))
        let library = SearchCandidate(
            provider: .library, name: "Mela", productId: "7", basis: .per100g,
            nutrients: Nutrients(kcal: 52, fat: 0.2, carbs: 14, protein: 0.3))
        let yazioMela = SearchCandidate(
            provider: .yazio, name: "Mela rossa", productId: "def456", basis: .per100g,
            nutrients: Nutrients(kcal: 50, fat: 0.1, carbs: 13, protein: 0.4))
        return [
            ChooseFood(
                foodIndex: 0, displayName: "Soffio alla granella di pistacchio",
                query: "soffio granella pistacchio", rejectedIds: ["openFoodFacts:9000000000001"],
                candidates: [yazio, off, rejected]),
            ChooseFood(
                foodIndex: 1, displayName: "Mela", query: "mela", rejectedIds: [],
                candidates: [library, yazioMela]),
        ]
    }

    @Test func interpretValidFixtureDecodesOneFood() throws {
        let answer = try AssistantAnswers.interpret(interpretText("interpret-one-food"))
        #expect(answer == .foods([soffio()]))
    }

    @Test func interpretAcceptsOneCodeFenceAroundTheObject() throws {
        let answer = try AssistantAnswers.interpret(interpretText("interpret-fenced"))
        #expect(answer == .foods([soffio()]))
    }

    @Test func interpretRejectsProseAroundTheObject() throws {
        let text = try interpretText("interpret-prose")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func interpretRejectsAMissingRequiredKey() throws {
        let text = try interpretText("interpret-missing-key")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func interpretRejectsGramsOutOfRange() throws {
        let text = try interpretText("interpret-out-of-range")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func interpretRejectsMoreThanEightFoods() throws {
        let text = try interpretText("interpret-nine-foods")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func interpretKindNoneIsNothingRecognisedNotAnError() throws {
        let answer = try AssistantAnswers.interpret(interpretText("interpret-none"))
        #expect(answer == .nothing)
    }

    @Test(arguments: [
        #"{"kind":"foods","foods":[{"displayName":"A","query":"ab","altQueries":["x"],"quantity":1,"unit":"g","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"none"}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":["a","b","c"],"quantity":1,"unit":"g","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"none"}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":[],"quantity":null,"unit":"bottle","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"none"}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":[],"quantity":null,"unit":"g","grams":10,"portionAssumed":true,"meal":"brunch","day":{"kind":"none"}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":[],"quantity":null,"unit":"g","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"weekday"}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":[],"quantity":null,"unit":"g","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"date","dayOfMonth":32}}]}"#,
        #"{"kind":"foods","foods":[{"displayName":"Pane","query":"pane","altQueries":[],"quantity":6000,"unit":"g","grams":10,"portionAssumed":true,"meal":null,"day":{"kind":"none"}}]}"#,
        #"{"kind":"maybe","foods":[]}"#,
    ])
    func interpretRejectsInvalidFieldValues(text: String) {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func chooseValidAnswerMapsEveryFoodIndex() throws {
        let choices = try AssistantAnswers.choices(interpretText("choose-valid"), for: chooseFoods())
        #expect(choices == [
            FoodChoice(foodIndex: 0, candidateId: "yazio:abc123", alternativeIds: ["openFoodFacts:8000000000017"]),
            FoodChoice(foodIndex: 1, candidateId: nil, alternativeIds: ["library:7"]),
        ])
    }

    @Test func chooseRejectsAnIdThatWasNotSent() throws {
        let text = try interpretText("choose-unknown-id")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.choices(text, for: chooseFoods())
        }
    }

    @Test func chooseRejectsARejectedId() throws {
        let text = try interpretText("choose-rejected-id")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.choices(text, for: chooseFoods())
        }
    }

    @Test func chooseRejectsADuplicatedFoodIndex() throws {
        let text = try interpretText("choose-duplicate-index")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.choices(text, for: chooseFoods())
        }
    }

    @Test func chooseRejectsAMissingFoodIndex() throws {
        let text = try interpretText("choose-missing-index")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.choices(text, for: chooseFoods())
        }
    }

    private func describeText(_ name: String) throws -> String {
        String(decoding: try loadAssistantFixture(named: name), as: UTF8.self)
    }

    private func pasta() -> InterpretedFood {
        InterpretedFood(
            displayName: "Pasta al pomodoro", query: "pasta al pomodoro", altQueries: ["spaghetti al pomodoro"],
            quantity: 1, unit: .serving, grams: 320, portionAssumed: true, meal: nil,
            day: DayToken(kind: .none))
    }

    private let pastaDescription = "Piatto fondo di spaghetti al sugo di pomodoro con basilico, porzione abbondante."

    private func describedFoodEntry(query: String = "pasta al pomodoro") -> String {
        #"{"displayName":"Pasta al pomodoro","query":"\#(query)","altQueries":[],"quantity":1,"unit":"serving","grams":320,"portionAssumed":true,"meal":null,"day":{"kind":"none"},"description":"Pasta al pomodoro in un piatto."}"#
    }

    private func describedFoodJSON(query: String = "pasta al pomodoro") -> String {
        #"{"kind":"foods","photoKind":"food","barcode":null,"foods":["# + describedFoodEntry(query: query) + "]}"
    }

    @Test func describeFoodFixtureKeepsEachFoodWithItsDescription() throws {
        let answer = try AssistantAnswers.describe(describeText("describe-food"))
        #expect(answer == PhotoAnswer(
            kind: .food, barcode: nil, foods: [PhotoFood(food: pasta(), description: pastaDescription)]))
    }

    @Test func describeBarcodeFixtureNeedsNoFoods() throws {
        let answer = try AssistantAnswers.describe(describeText("describe-barcode"))
        #expect(answer == PhotoAnswer(kind: .barcode, barcode: "8000500310427", foods: []))
    }

    @Test func describeNutritionTableFixtureNeedsNoFoods() throws {
        let answer = try AssistantAnswers.describe(describeText("describe-table"))
        #expect(answer == PhotoAnswer(kind: .nutritionTable, barcode: nil, foods: []))
    }

    @Test func describeRejectsAnUnknownPhotoKind() throws {
        let text = try describeText("describe-invalid-kind")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.describe(text)
        }
    }

    @Test func describeRequiresAPhotoKind() {
        let text = #"{"kind":"none","barcode":null,"foods":[]}"#
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.describe(text)
        }
    }

    @Test func describeAcceptsEveryPhotoKindValue() throws {
        for kind in ["food", "barcode", "nutritionTable"] {
            let text = #"{"kind":"none","photoKind":"\#(kind)","barcode":null,"foods":[]}"#
            #expect(try AssistantAnswers.describe(text).kind.rawValue == kind)
        }
    }

    @Test func describeNoneKindKeepsThePhotoKindForRouting() throws {
        let answer = try AssistantAnswers.describe(#"{"kind":"none","photoKind":"food","barcode":null,"foods":[]}"#)
        #expect(answer == PhotoAnswer(kind: .food, barcode: nil, foods: []))
    }

    @Test(arguments: [
        #"{"kind":"foods","photoKind":"barcode","barcode":"12345","foods":[]}"#,
        #"{"kind":"foods","photoKind":"barcode","barcode":"8000500310abc","foods":[]}"#,
        #"{"kind":"foods","photoKind":"barcode","barcode":"800050031042712345","foods":[]}"#,
        #"{"kind":"foods","photoKind":"food","barcode":null,"foods":[{"displayName":"Pasta","query":"pasta","altQueries":[],"quantity":1,"unit":"serving","grams":320,"portionAssumed":true,"meal":null,"day":{"kind":"none"},"description":""}]}"#,
        #"{"kind":"foods","photoKind":"food","barcode":null,"foods":[{"displayName":"Pasta","query":"pasta","altQueries":[],"quantity":1,"unit":"serving","grams":320,"portionAssumed":true,"meal":null,"day":{"kind":"none"},"description":"\#(String(repeating: "x", count: 201))"}]}"#,
        #"{"kind":"foods","photoKind":"food","barcode":null,"foods":[{"displayName":"Pasta","query":"pasta","altQueries":[],"quantity":1,"unit":"serving","grams":320,"portionAssumed":true,"meal":null,"day":{"kind":"none"}}]}"#,
        #"{"kind":"foods","photoKind":"food","barcode":null,"foods":[{"displayName":"Pasta","query":"x","altQueries":[],"quantity":1,"unit":"serving","grams":320,"portionAssumed":true,"meal":null,"day":{"kind":"none"},"description":"Pasta."}]}"#,
    ])
    func describeRejectsInvalidFoodsAndBarcodes(text: String) {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.describe(text)
        }
    }

    @Test func describeDropsABarcodeWithAWrongCheckDigit() throws {
        let answer = try AssistantAnswers.describe(
            #"{"kind":"none","photoKind":"barcode","barcode":"8000500310428","foods":[]}"#)
        #expect(answer == PhotoAnswer(kind: .barcode, barcode: nil, foods: []))
    }

    @Test func describeRejectsMoreThanEightFoods() {
        let entries = Array(repeating: describedFoodEntry(), count: 9).joined(separator: ",")
        let text = #"{"kind":"foods","photoKind":"food","barcode":null,"foods":["# + entries + "]}"
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.describe(text)
        }
    }

    @Test func describeRejectsAFoodQueryThatIsTooShort() {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.describe(describedFoodJSON(query: "x"))
        }
    }

    @Test func requeryValidFixtureReturnsTheQueryAndAlternatives() throws {
        let answer = try AssistantAnswers.requery(interpretText("requery-valid"))
        #expect(answer == RequeryAnswer(query: "soffio pistacchio lindt", altQueries: ["lindt pistacchio"]))
    }

    @Test func requeryInvalidFixtureIsRejected() throws {
        let text = try interpretText("requery-invalid")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.requery(text)
        }
    }

    @Test(arguments: [
        #"{"query":"a","altQueries":[]}"#,
        #"{"query":"ab","altQueries":["a"]}"#,
        #"{"query":"ab","altQueries":["x","yy","zz"]}"#,
        #"{"query":"ab"}"#,
        #"{"altQueries":[]}"#,
        #"[{"query":"ab","altQueries":[]}]"#,
    ])
    func requeryRejectsMalformedOrOutOfRangeAnswers(text: String) {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.requery(text)
        }
    }

    @Test func requeryAcceptsAnEmptyAlternativeList() throws {
        let answer = try AssistantAnswers.requery(#"{"query":"soffio lime","altQueries":[]}"#)
        #expect(answer == RequeryAnswer(query: "soffio lime", altQueries: []))
    }

    private func estimateText(_ name: String) throws -> String {
        String(decoding: try loadAssistantFixture(named: name), as: UTF8.self)
    }

    @Test func estimateValidFixtureReturnsTheEstimate() throws {
        let answer = try AssistantAnswers.estimate(estimateText("estimate-valid"))
        #expect(answer == EstimateAnswer(
            name: "Pasta al pomodoro", basis: .per100g,
            per100: Nutrients(
                kcal: 155, fat: 2.6, saturatedFat: 0.4, carbs: 28, sugars: 3.1, fiber: 1.8, protein: 5.2, salt: 0.5),
            portionGrams: 320, consistencyWarning: false))
    }

    @Test func estimateOutOfRangeFixtureIsRejected() throws {
        let text = try estimateText("estimate-out-of-range")
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.estimate(text)
        }
    }

    @Test(arguments: [
        #"{"name":"","basis":"per100g","per100":{"kcal":155,"protein":5,"carbs":5,"fat":5},"portionGrams":320}"#,
        #"{"name":"\#(String(repeating: "a", count: 81))","basis":"per100g","per100":{"kcal":155,"protein":5,"carbs":5,"fat":5},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100l","per100":{"kcal":155,"protein":5,"carbs":5,"fat":5},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":901,"protein":5,"carbs":5,"fat":5},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":-1,"protein":5,"carbs":5,"fat":5},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":30,"carbs":40,"fat":40},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":101,"carbs":0,"fat":0},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5,"salt":101},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5,"fiber":-1},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5,"saturatedFat":6},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5,"sugars":6},"portionGrams":320}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5},"portionGrams":0}"#,
        #"{"name":"Pasta","basis":"per100g","per100":{"kcal":300,"protein":5,"carbs":5,"fat":5},"portionGrams":2001}"#,
        #"{"name":"Pasta","basis":"per100g","portionGrams":320}"#,
    ])
    func estimateRejectsInvalidFields(text: String) {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.estimate(text)
        }
    }

    @Test func estimateAcceptsTheMacroSumLimitExactly() throws {
        let answer = try AssistantAnswers.estimate(
            #"{"name":"Mix","basis":"per100g","per100":{"kcal":400,"protein":35,"carbs":35,"fat":35},"portionGrams":50}"#)
        #expect(answer.per100.protein == 35)
    }

    @Test func estimateWithAnEnergyMismatchIsAcceptedWithAWarning() throws {
        let answer = try AssistantAnswers.estimate(
            #"{"name":"Acqua gassata","basis":"per100ml","per100":{"kcal":400,"protein":5,"carbs":5,"fat":5},"portionGrams":500}"#)
        #expect(answer.basis == .per100ml)
        #expect(answer.consistencyWarning)
    }

    private func answerText(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    private func portionsText(_ entries: [[String: Any]]) throws -> String {
        try answerText(["kind": "portions", "portions": entries])
    }

    private func portionEntry(
        _ index: Int = 0, quantity: Double = 1, unit: String = "piece", grams: Double = 300,
        servingUsed: String? = nil, assumed: Bool = true, reason: String = "un panino medio"
    ) -> [String: Any] {
        PortionEntry(
            foodIndex: index, quantity: quantity, unit: unit, grams: grams, servingUsed: servingUsed,
            portionAssumed: assumed, reason: reason
        ).json
    }

    private func sentPortionFoods() -> [PortionFood] {
        [
            PortionFood(foodIndex: 0, servings: [Serving(label: "fetta", grams: 7), Serving(label: "porzione", grams: 30)]),
            PortionFood(foodIndex: 1, servings: []),
        ]
    }

    private func validPair() -> [[String: Any]] {
        [
            portionEntry(0, quantity: 2, unit: "serving", grams: 14, servingUsed: "fetta", assumed: false),
            portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false),
        ]
    }

    private func estimateText(_ extra: [String: Any] = [:]) throws -> String {
        var object: [String: Any] = [
            "name": "Pasta al pomodoro", "basis": "per100g",
            "per100": ["kcal": 155, "protein": 5.2, "carbs": 28, "fat": 2.6],
            "portionGrams": 320,
        ]
        object.merge(extra) { _, new in new }
        return try answerText(object)
    }

    private func interpretFoodText(
        unit: String, quantity: Any = 1, grams: Any = NSNull()
    ) throws -> String {
        try answerText([
            "kind": "foods",
            "foods": [[
                "displayName": "Panino kebab", "query": "panino kebab", "altQueries": [],
                "quantity": quantity, "unit": unit, "grams": grams, "portionAssumed": true,
                "meal": NSNull(), "day": ["kind": "none"],
            ]],
        ])
    }

    @Test func portionsAnswerDecodesOneDecisionPerFood() throws {
        let answer = try AssistantAnswers.portions(try portionsText(validPair()), for: sentPortionFoods())
        #expect(answer.decisions.count == 2)
        #expect(answer.decisions[0].foodIndex == 0)
        #expect(answer.decisions[0].quantity == 2)
        #expect(answer.decisions[0].unit == .serving)
        #expect(answer.decisions[0].servingUsed == "fetta")
        #expect(answer.decisions[1].unit == .g)
        #expect(answer.decisions[1].grams == 150)
        #expect(answer.decisions[1].portionAssumed == false)
    }

    @Test func portionsReasonIsStoredTrimmed() throws {
        let text = try portionsText([portionEntry(0, reason: "  un panino medio  "), portionEntry(1, unit: "piece", reason: "due pezzi")])
        let answer = try AssistantAnswers.portions(text, for: sentPortionFoods())
        #expect(answer.decisions[0].reason == "un panino medio")
    }

    @Test func portionsRejectsAnotherKind() throws {
        let text = try answerText(["kind": "foods", "portions": validPair()])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsProseAroundTheObject() {
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions("Ecco: {\"kind\":\"portions\"}", for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsAMissingFoodEntry() throws {
        let text = try portionsText([portionEntry(0)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsADuplicateFoodIndex() throws {
        let text = try portionsText([portionEntry(0), portionEntry(0), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsAnUnknownFoodIndex() throws {
        let text = try portionsText([portionEntry(0), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false), portionEntry(7)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsQuantityGramsAndUnitOutsideTheLimits() throws {
        let zeroQuantity = try portionsText([portionEntry(0, quantity: 0), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let hugeQuantity = try portionsText([portionEntry(0, quantity: 5001, grams: 5001), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let zeroGrams = try portionsText([portionEntry(0, grams: 0), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let hugeGrams = try portionsText([portionEntry(0, grams: 5001), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let unknownUnit = try portionsText([portionEntry(0, unit: "cup"), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        for text in [zeroQuantity, hugeQuantity, zeroGrams, hugeGrams, unknownUnit] {
            #expect(throws: AssistantAnswerError.self) {
                try AssistantAnswers.portions(text, for: sentPortionFoods())
            }
        }
    }

    @Test func portionsAcceptsTheLimitsThemselves() throws {
        let text = try portionsText([portionEntry(0, quantity: 5000, grams: 5000), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(try AssistantAnswers.portions(text, for: sentPortionFoods()).decisions[0].grams == 5000)
    }

    @Test func portionsRejectsAServingLabelThatWasNotSent() throws {
        let text = try portionsText([portionEntry(0, quantity: 1, grams: 7, servingUsed: "scatola", assumed: false), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsMatchesAServingLabelIgnoringCaseAndSpacing() throws {
        let text = try portionsText([portionEntry(0, quantity: 2, grams: 14, servingUsed: "  FETTA ", assumed: false), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let answer = try AssistantAnswers.portions(text, for: sentPortionFoods())
        #expect(answer.decisions[0].servingUsed == "fetta")
    }

    @Test func portionsWithAServingAllowsTenPercentAroundQuantityTimesServing() throws {
        let inside = try portionsText([portionEntry(0, quantity: 2, grams: 15, servingUsed: "fetta", assumed: false), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(try AssistantAnswers.portions(inside, for: sentPortionFoods()).decisions[0].grams == 15)
        let outside = try portionsText([portionEntry(0, quantity: 2, grams: 20, servingUsed: "fetta", assumed: false), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(outside, for: sentPortionFoods())
        }
    }

    @Test func portionsInGramsAllowsOnePercentAroundQuantity() throws {
        let inside = try portionsText([portionEntry(0), portionEntry(1, quantity: 150, unit: "g", grams: 151.4, assumed: false)])
        #expect(try AssistantAnswers.portions(inside, for: sentPortionFoods()).decisions[1].grams == 151.4)
        let outside = try portionsText([portionEntry(0), portionEntry(1, quantity: 150, unit: "g", grams: 152, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(outside, for: sentPortionFoods())
        }
    }

    @Test func portionsWithoutAServingMustBeAssumedForCountedUnits() throws {
        let text = try portionsText([portionEntry(0, unit: "piece", assumed: false), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsRejectsAnEmptyOrTooLongReason() throws {
        let empty = try portionsText([portionEntry(0, reason: "   "), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        let long = try portionsText([portionEntry(0, reason: String(repeating: "a", count: 161)), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        for text in [empty, long] {
            #expect(throws: AssistantAnswerError.self) {
                try AssistantAnswers.portions(text, for: sentPortionFoods())
            }
        }
        let exact = try portionsText([portionEntry(0, reason: String(repeating: "a", count: 160)), portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(try AssistantAnswers.portions(exact, for: sentPortionFoods()).decisions[0].reason.count == 160)
    }

    @Test func portionsRequiresTheNullableServingKeyToBePresent() throws {
        var entry = portionEntry(0)
        entry.removeValue(forKey: "servingUsed")
        let text = try portionsText([entry, portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.portions(text, for: sentPortionFoods())
        }
    }

    @Test func portionsIgnoresUnknownExtraKeys() throws {
        var entry = portionEntry(0)
        entry["extra"] = "ignored"
        let text = try portionsText([entry, portionEntry(1, quantity: 150, unit: "g", grams: 150, assumed: false)])
        #expect(try AssistantAnswers.portions(text, for: sentPortionFoods()).decisions.count == 2)
    }

    @Test func interpretAcceptsNullGramsWhenThePortionWasNotStatedInGrams() throws {
        let answer = try AssistantAnswers.interpret(try interpretFoodText(unit: "piece"))
        guard case let .foods(foods) = answer else {
            Issue.record("expected foods")
            return
        }
        #expect(foods[0].grams == nil)
        #expect(foods[0].unit == .piece)
    }

    @Test func interpretKeepsGramsWhenTheUserStatedThemInGrams() throws {
        let answer = try AssistantAnswers.interpret(try interpretFoodText(unit: "g", quantity: 80, grams: 80))
        guard case let .foods(foods) = answer else {
            Issue.record("expected foods")
            return
        }
        #expect(foods[0].grams == 80)
        #expect(foods[0].quantity == 80)
    }

    @Test func interpretRejectsAMissingGramsKey() throws {
        let text = try answerText([
            "kind": "foods",
            "foods": [[
                "displayName": "Panino kebab", "query": "panino kebab", "altQueries": [],
                "quantity": 1, "unit": "piece", "portionAssumed": true, "meal": NSNull(), "day": ["kind": "none"],
            ]],
        ])
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func interpretRejectsNullableGramsOutOfRange() throws {
        for grams in [0.0, 5001.0] {
            let text = try interpretFoodText(unit: "piece", grams: grams)
            #expect(throws: AssistantAnswerError.self) {
                try AssistantAnswers.interpret(text)
            }
        }
    }

    @Test func interpretRejectsAGramUnitWithoutAQuantity() throws {
        let text = try interpretFoodText(unit: "g", quantity: NSNull(), grams: 80)
        #expect(throws: AssistantAnswerError.self) {
            try AssistantAnswers.interpret(text)
        }
    }

    @Test func describeAcceptsNullGramsForAFoodInAPhoto() throws {
        let text = try answerText([
            "kind": "foods", "photoKind": "food", "barcode": NSNull(),
            "foods": [[
                "displayName": "Panino kebab", "query": "panino kebab", "altQueries": [],
                "quantity": 1, "unit": "piece", "grams": NSNull(), "portionAssumed": true,
                "meal": NSNull(), "day": ["kind": "none"], "description": "un panino grande",
            ]],
        ])
        let answer = try AssistantAnswers.describe(text)
        #expect(answer.foods[0].food.grams == nil)
        #expect(answer.foods[0].description == "un panino grande")
    }

    @Test func estimateReasonIsOptionalAndStoredWhenPresent() throws {
        let withReason = try AssistantAnswers.estimate(try estimateText(["reason": "un piatto medio di pasta al pomodoro"]))
        #expect(withReason.reason == "un piatto medio di pasta al pomodoro")
        let absent = try AssistantAnswers.estimate(try estimateText())
        #expect(absent.reason == nil)
        let null = try AssistantAnswers.estimate(try estimateText(["reason": NSNull()]))
        #expect(null.reason == nil)
    }

    @Test func estimateRejectsAnEmptyOrTooLongReason() throws {
        for reason in ["", String(repeating: "a", count: 161)] {
            let text = try estimateText(["reason": reason])
            #expect(throws: AssistantAnswerError.self) {
                try AssistantAnswers.estimate(text)
            }
        }
    }
}
