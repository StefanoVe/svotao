import AppIntents
import SwiftUI
import WidgetKit

/// "Registrazione rapida": water +250 ml and the top 2 suggestions, via the same intents as Siri.
struct QuickLogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "quickLog", intent: SvotaoConfigIntent.self, provider: SvotaoProvider()) { entry in
            QuickLogWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Registrazione rapida")
        .description("Aggiungi acqua o ripeti un alimento abituale con un tocco.")
        .supportedFamilies([.systemMedium])
    }
}

struct QuickLogWidgetView: View {
    let entry: SvotaoEntry
    /// Same key as `AppDependencies.waterTrackerEnabledKey` (the app-only file is not in this target).
    @AppStorage("tracker.waterEnabled", store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true

    var body: some View {
        if let snapshot = entry.snapshot {
            VStack(alignment: .leading, spacing: 10) {
                Text("Registrazione rapida")
                    .font(.headline)
                HStack(spacing: 8) {
                    if waterEnabled {
                        Button(intent: LogWaterIntent(amountMl: 250)) {
                            Label("+250 ml", systemImage: "drop.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.blue)
                    }

                    ForEach(snapshot.suggestions.prefix(2)) { suggestion in
                        Button(intent: LogFoodIntent(food: FoodEntity(id: suggestion.id, name: suggestion.name))) {
                            Text(suggestion.name)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                if waterEnabled {
                    Text("Acqua \(snapshot.waterMl) / \(snapshot.waterTargetMl) ml")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text("Apri Svotao")
                .font(.caption)
        }
    }
}
