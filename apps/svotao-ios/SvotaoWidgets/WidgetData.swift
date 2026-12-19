import AppIntents
import Foundation
import WidgetKit

struct SvotaoEntry: TimelineEntry {
    let date: Date
    let snapshot: DaySnapshot?
}

struct SvotaoConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Svotao"
    static let description = IntentDescription("Calorie di oggi e registrazione rapida.")

    init() {}
}

enum WidgetLoader {
    @MainActor
    static func load(now: Date = .now) -> SvotaoEntry {
        let snapshot = (try? IntentStore.openContainer()).flatMap { try? DaySnapshotBuilder.build(container: $0, now: now) }
        return SvotaoEntry(date: now, snapshot: snapshot)
    }
}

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

func kcalProgress(_ snapshot: DaySnapshot) -> Double {
    guard let target = snapshot.kcalTarget, target > 0 else { return 0 }
    return min(max(snapshot.kcalEaten / Double(target), 0), 1)
}
