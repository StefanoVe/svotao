import AppIntents
import Foundation
import WidgetKit

/// Timeline entry shared by both widgets. `snapshot` is nil when the shared store cannot be read.
struct SvotaoEntry: TimelineEntry {
    let date: Date
    let snapshot: DaySnapshot?
}

/// The single configuration intent of both widgets (no options yet).
struct SvotaoConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Svotao"
    static let description = IntentDescription("Calorie di oggi e registrazione rapida.")

    init() {}
}

/// Reads today's numbers from the App Group store (research R2). Runs in the widget process.
enum WidgetLoader {
    @MainActor
    static func load(now: Date = .now) -> SvotaoEntry {
        let snapshot = (try? IntentStore.openContainer()).flatMap { try? DaySnapshotBuilder.build(container: $0, now: now) }
        return SvotaoEntry(date: now, snapshot: snapshot)
    }
}

/// Timeline provider for both widgets. The timeline is also reloaded after every diary write.
struct SvotaoProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SvotaoEntry {
        SvotaoEntry(date: .now, snapshot: nil)
    }

    func snapshot(for configuration: SvotaoConfigIntent, in context: Context) async -> SvotaoEntry {
        await WidgetLoader.load()
    }

    func timeline(for configuration: SvotaoConfigIntent, in context: Context) async -> Timeline<SvotaoEntry> {
        let entry = await WidgetLoader.load()
        return Timeline(entries: [entry], policy: .after(Date(timeIntervalSinceNow: 15 * 60)))
    }
}

/// Fraction of the kcal target already eaten, clamped to 0...1.
func kcalProgress(_ snapshot: DaySnapshot) -> Double {
    guard let target = snapshot.kcalTarget, target > 0 else { return 0 }
    return min(max(snapshot.kcalEaten / Double(target), 0), 1)
}
