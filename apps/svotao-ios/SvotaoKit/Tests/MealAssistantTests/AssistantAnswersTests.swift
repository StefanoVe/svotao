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
}
