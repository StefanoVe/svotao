import Testing
@testable import NutritionCore

@Test func yazioCategoryMapsToIcon() {
    #expect(FoodCategoryIcon.name(yazio: "poultry", offGroups: nil) == "food-drumstick")
    #expect(FoodCategoryIcon.name(yazio: "beer", offGroups: ["en:fruits"]) == "beer")
}

@Test func specificOffTagBeatsTopLevelGroup() {
    let tags = ["en:fruits-and-vegetables", "en:fruits"]
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: tags) == "food-apple")
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: tags.reversed()) == "food-apple")
}

@Test func topLevelOffTagIsUsedWhenAlone() {
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: ["en:fish-meat-eggs"]) == "food-steak")
}

@Test func unknownOrMissingCategoryFallsBack() {
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: nil) == "food-variant")
    #expect(FoodCategoryIcon.name(yazio: "nope", offGroups: ["en:unknown-tag"]) == "food-variant")
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: []) == FoodCategoryIcon.fallback)
}
