import AppIntents

/// Siri and Shortcuts phrases (contracts/app-intents.md). Each phrase contains `\(.applicationName)`.
struct SvotaoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "Aggiungi acqua in \(.applicationName)",
                "Log water in \(.applicationName)",
            ],
            shortTitle: "Aggiungi acqua",
            systemImageName: "drop.fill")
        AppShortcut(
            intent: LogFoodIntent(),
            phrases: [
                "Registra \(\.$food) in \(.applicationName)",
                "Log \(\.$food) in \(.applicationName)",
            ],
            shortTitle: "Registra alimento",
            systemImageName: "fork.knife")
        AppShortcut(
            intent: RepeatMealIntent(),
            phrases: [
                "Ripeti la colazione di ieri in \(.applicationName)",
                "Repeat yesterday's breakfast in \(.applicationName)",
            ],
            shortTitle: "Ripeti un pasto",
            systemImageName: "arrow.counterclockwise")
        AppShortcut(
            intent: TodaySummaryIntent(),
            phrases: [
                "Quante calorie mi restano in \(.applicationName)",
                "How many calories do I have left in \(.applicationName)",
            ],
            shortTitle: "Riepilogo di oggi",
            systemImageName: "chart.bar.fill")
    }
}
