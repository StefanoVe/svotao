// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SvotaoKit",
    defaultLocalization: "it",
    platforms: [.iOS("27.0"), .macOS("26.0")],
    products: [
        .library(name: "NutritionCore", targets: ["NutritionCore"]),
        .library(name: "LabelParser", targets: ["LabelParser"]),
        .library(name: "FoodLookup", targets: ["FoodLookup"]),
        .library(name: "Habits", targets: ["Habits"]),
        .library(name: "Portability", targets: ["Portability"]),
        .library(name: "MealAssistant", targets: ["MealAssistant"]),
    ],
    targets: [
        .target(name: "NutritionCore"),
        .target(name: "LabelParser", dependencies: ["NutritionCore"]),
        .target(name: "FoodLookup", dependencies: ["NutritionCore"]),
        .target(name: "Habits", dependencies: ["NutritionCore"]),
        .target(name: "Portability", dependencies: ["NutritionCore"]),
        .target(name: "MealAssistant", dependencies: ["NutritionCore", "FoodLookup", "LabelParser"]),
        .testTarget(name: "NutritionCoreTests", dependencies: ["NutritionCore"]),
        .testTarget(
            name: "LabelParserTests", dependencies: ["LabelParser"],
            resources: [.copy("../Fixtures/labels")]),
        .testTarget(
            name: "FoodLookupTests", dependencies: ["FoodLookup"],
            resources: [.copy("../Fixtures/off"), .copy("../Fixtures/yazio-api")]),
        .testTarget(name: "HabitsTests", dependencies: ["Habits"]),
        .testTarget(
            name: "PortabilityTests", dependencies: ["Portability"],
            resources: [.copy("../Fixtures/backup")]),
        .testTarget(
            name: "MealAssistantTests", dependencies: ["MealAssistant"],
            resources: [.copy("../Fixtures/assistant")]),
    ]
)
