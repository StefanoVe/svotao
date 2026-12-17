import Foundation

/// Picks the food icon for a product from its YAZIO category or its Open Food Facts food groups.
/// The names are asset names without the `foodicon-` prefix (`Svotao/DesignSystem/FoodIcons.xcassets`).
/// Mapping source: `specs/003-diary-ui-redesign/food-icons/mapping.json`.
public enum FoodCategoryIcon {
    public static let fallback = "food-variant"

    /// YAZIO `category` (from `GET /products/{id}`) to icon.
    static let yazio: [String: String] = [
        "bakedgoods": "food-croissant",
        "bakingingredients": "muffin",
        "beef": "food-steak",
        "beer": "beer",
        "bread": "bread-slice",
        "breadsticks": "baguette",
        "cake": "cake",
        "candy": "candy",
        "cannedfish": "fish",
        "cannedfruit": "food-apple",
        "cannedvegetables": "carrot",
        "cerealproducts": "grain",
        "cheese": "cheese",
        "chocolate": "candy",
        "chocolatebars": "candy",
        "cocktails": "glass-cocktail",
        "coffee": "coffee",
        "cookies": "cookie",
        "cornflakes": "corn",
        "crisps": "pretzel",
        "dietdrinks": "cup-water",
        "dishes": "pot-steam",
        "drinksnonalcoholic": "cup-water",
        "eggs": "egg",
        "energydrinks": "bottle-soda-classic",
        "exoticfruit": "fruit-pineapple",
        "fastfood": "hamburger",
        "fish": "fish",
        "flour": "sack",
        "fruitjuices": "fruit-citrus",
        "fruits": "food-apple",
        "granolabars": "grain",
        "hamburger": "hamburger",
        "hardcandy": "candy",
        "hardliquor": "bottle-tonic",
        "honey": "bee",
        "icecream": "ice-cream",
        "legumes": "sprout",
        "lunchmeat": "pig-variant",
        "meat": "food-steak",
        "milk": "cow",
        "milkshakes": "cup",
        "mineralwater": "water",
        "miscellaneous": "food-variant",
        "mushrooms": "mushroom",
        "noodles": "noodles",
        "nuts": "nut",
        "oils": "oil",
        "pasta": "pasta",
        "pizza": "pizza",
        "plantoils": "oil",
        "pork": "pig-variant",
        "potatoproducts": "french-fries",
        "poultry": "food-drumstick",
        "precooked": "food-takeout-box",
        "pudding": "cake-variant",
        "riceproducts": "rice",
        "rolls": "bread-slice",
        "salad": "leaf",
        "sauces": "soy-sauce",
        "sausage": "sausage",
        "seafood": "fish",
        "seeds": "seed",
        "smokedfish": "fish",
        "softcheese": "cheese",
        "softdrinks": "bottle-soda",
        "soups": "bowl-mix",
        "soyproducts": "sprout",
        "spices": "chili-medium",
        "spreads": "spoon-sugar",
        "sweets": "candy",
        "tea": "tea",
        "veganism": "leaf",
        "vegetables": "carrot",
        "wine": "glass-wine",
        "yogurt": "bowl",
    ]

    /// Open Food Facts `food_groups_tags` to icon. Keys are tags as OFF writes them, e.g. `en:fruits`.
    static let offFoodGroups: [String: String] = [
        "en:alcoholic-beverages": "glass-wine",
        "en:appetizers": "pretzel",
        "en:artificially-sweetened-beverages": "bottle-soda",
        "en:baby-foods-and-milks": "baby-bottle",
        "en:beverages": "cup-water",
        "en:biscuits-and-cakes": "cookie",
        "en:bread": "bread-slice",
        "en:breakfast-cereals": "corn",
        "en:cereals": "grain",
        "en:cereals-and-potatoes": "grain",
        "en:cheese": "cheese",
        "en:chocolate-products": "candy",
        "en:composite-foods": "food-takeout-box",
        "en:dairy-desserts": "cake-variant",
        "en:dehydrated-soups": "pot-steam",
        "en:dried-fruits": "fruit-grapes",
        "en:eggs": "egg",
        "en:fats-and-sauces": "oil",
        "en:fish-and-seafood": "fish",
        "en:fish-meat-eggs": "food-steak",
        "en:fresh-cheese": "cheese",
        "en:fresh-soups": "pot-steam",
        "en:fruit-juices": "fruit-citrus",
        "en:fruit-nectars": "fruit-citrus",
        "en:fruits": "food-apple",
        "en:fruits-and-vegetables": "food-apple",
        "en:ice-cream": "ice-cream",
        "en:legumes": "sprout",
        "en:meat": "food-steak",
        "en:milk-and-dairy-products": "cow",
        "en:milk-and-yogurt": "cow",
        "en:nuts": "nut",
        "en:offals": "food-steak",
        "en:one-dish-meals": "food-takeout-box",
        "en:pastries": "food-croissant",
        "en:pizza-pies-and-quiches": "pizza",
        "en:plant-based-milk-substitutes": "cup-water",
        "en:potatoes": "french-fries",
        "en:processed-cheese": "cheese",
        "en:processed-meat": "sausage",
        "en:salty-and-fatty-products": "pretzel",
        "en:salty-snacks": "pretzel",
        "en:sandwiches": "hamburger",
        "en:soups": "pot-steam",
        "en:sugary-snacks": "candy",
        "en:sweetened-beverages": "bottle-soda",
        "en:sweets": "candy",
        "en:teas-and-herbal-teas-and-coffees": "coffee",
        "en:unsweetened-beverages": "cup-water",
        "en:vegetables": "carrot",
        "en:waters-and-flavored-waters": "water",
    ]

    /// Top-level Open Food Facts food groups. A more specific tag beats one of these.
    static let offTopLevelGroups: Set<String> = [
        "en:beverages",
        "en:cereals-and-potatoes",
        "en:composite-foods",
        "en:fats-and-sauces",
        "en:fish-meat-eggs",
        "en:fruits-and-vegetables",
        "en:milk-and-dairy-products",
        "en:salty-snacks",
        "en:sugary-snacks",
    ]

    /// The icon for a product. YAZIO's category wins when it is mapped. Otherwise the most specific mapped
    /// OFF tag is used: a level-2 tag beats a top-level one, and a later tag beats an earlier one, because
    /// OFF lists the general group first. Falls back to `fallback`.
    public static func name(yazio category: String?, offGroups: [String]?) -> String {
        if let category, let icon = yazio[category] {
            return icon
        }
        let mapped = (offGroups ?? []).compactMap { tag -> (tag: String, icon: String)? in
            offFoodGroups[tag].map { (tag, $0) }
        }
        if let specific = mapped.last(where: { !offTopLevelGroups.contains($0.tag) }) {
            return specific.icon
        }
        return mapped.last?.icon ?? fallback
    }

    /// `name`, or nil when no category is mapped. Stored on products so that "unknown" stays distinct.
    public static func resolvedKey(yazio category: String?, offGroups: [String]?) -> String? {
        let icon = name(yazio: category, offGroups: offGroups)
        return icon == fallback ? nil : icon
    }
}
