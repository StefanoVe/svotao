import Testing
@testable import NutritionCore

/// A mapped YAZIO category wins and is used as it is.
@Test func yazioCategoryMapsToIcon() {
    #expect(FoodCategoryIcon.name(yazio: "poultry", offGroups: nil) == "food-drumstick")
    #expect(FoodCategoryIcon.name(yazio: "beer", offGroups: ["en:fruits"]) == "beer")
}

/// A level-2 OFF tag beats the top-level group it belongs to, whatever the order.
@Test func specificOffTagBeatsTopLevelGroup() {
    let tags = ["en:fruits-and-vegetables", "en:fruits"]
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: tags) == "food-apple")
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: tags.reversed()) == "food-apple")
}

/// A top-level OFF tag alone is still used when nothing more specific is mapped.
@Test func topLevelOffTagIsUsedWhenAlone() {
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: ["en:fish-meat-eggs"]) == "food-steak")
}

/// Unknown or missing values fall back to the generic icon.
@Test func unknownOrMissingCategoryFallsBack() {
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: nil) == "food-variant")
    #expect(FoodCategoryIcon.name(yazio: "nope", offGroups: ["en:unknown-tag"]) == "food-variant")
    #expect(FoodCategoryIcon.name(yazio: nil, offGroups: []) == FoodCategoryIcon.fallback)
}
