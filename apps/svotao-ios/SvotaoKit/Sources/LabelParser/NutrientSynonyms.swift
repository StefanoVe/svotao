import Foundation
import NutritionCore

enum RowTarget: Sendable, Equatable {
    case nutrient(NutrientKey)
    case energy
}

func foldText(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
}

func containsWord(_ text: String, _ phrase: String) -> Bool {
    var start = text.startIndex
    while let range = text.range(of: phrase, range: start..<text.endIndex) {
        let beforeOK = range.lowerBound == text.startIndex
            || !text[text.index(before: range.lowerBound)].isLetter
        let afterOK = range.upperBound == text.endIndex || !text[range.upperBound].isLetter
        if beforeOK && afterOK { return true }
        start = text.index(after: range.lowerBound)
    }
    return false
}

enum NutrientSynonyms {
    struct Synonym: Sendable {
        let phrase: String
        let target: RowTarget
    }

    static let table: [Synonym] = {
        let raw: [(String, RowTarget)] = [
            ("energia", .energy), ("energy", .energy), ("valore energetico", .energy),
            ("energetico", .energy), ("energetic value", .energy),

            ("di cui acidi grassi saturi", .nutrient(.saturatedFat)),
            ("acidi grassi saturi", .nutrient(.saturatedFat)),
            ("di cui grassi saturi", .nutrient(.saturatedFat)),
            ("grassi saturi", .nutrient(.saturatedFat)),
            ("di cui saturi", .nutrient(.saturatedFat)),
            ("of which saturated fats", .nutrient(.saturatedFat)),
            ("of which saturated fat", .nutrient(.saturatedFat)),
            ("of which saturates", .nutrient(.saturatedFat)),
            ("saturated fats", .nutrient(.saturatedFat)),
            ("saturated fat", .nutrient(.saturatedFat)),
            ("saturates", .nutrient(.saturatedFat)),
            ("saturated", .nutrient(.saturatedFat)),
            ("saturati", .nutrient(.saturatedFat)),
            ("saturi", .nutrient(.saturatedFat)),

            ("di cui zuccheri", .nutrient(.sugars)),
            ("of which sugars", .nutrient(.sugars)),
            ("of which sugar", .nutrient(.sugars)),
            ("zuccheri", .nutrient(.sugars)),
            ("zucchero", .nutrient(.sugars)),
            ("sugars", .nutrient(.sugars)),
            ("sugar", .nutrient(.sugars)),

            ("fibra alimentare", .nutrient(.fiber)),
            ("fibre alimentari", .nutrient(.fiber)),
            ("dietary fibre", .nutrient(.fiber)),
            ("dietary fiber", .nutrient(.fiber)),
            ("fibre", .nutrient(.fiber)),
            ("fibra", .nutrient(.fiber)),
            ("fibers", .nutrient(.fiber)),
            ("fiber", .nutrient(.fiber)),

            ("proteine", .nutrient(.protein)),
            ("proteina", .nutrient(.protein)),
            ("proteins", .nutrient(.protein)),
            ("protein", .nutrient(.protein)),

            ("sale", .nutrient(.salt)),
            ("salt", .nutrient(.salt)),

            ("grassi", .nutrient(.fat)),
            ("grasso", .nutrient(.fat)),
            ("lipidi", .nutrient(.fat)),
            ("total fat", .nutrient(.fat)),
            ("fats", .nutrient(.fat)),
            ("fat", .nutrient(.fat)),
            ("lipids", .nutrient(.fat)),

            ("carboidrati", .nutrient(.carbs)),
            ("carboidrato", .nutrient(.carbs)),
            ("carbohydrates", .nutrient(.carbs)),
            ("carbohydrate", .nutrient(.carbs)),
            ("carbs", .nutrient(.carbs)),
            ("carb", .nutrient(.carbs)),
        ]
        return raw.map { Synonym(phrase: foldText($0.0), target: $0.1) }
            .sorted { $0.phrase.count > $1.phrase.count }
    }()

    static func target(for label: String) -> RowTarget? {
        let folded = foldText(label)
        return table.first { containsWord(folded, $0.phrase) }?.target
    }
}
