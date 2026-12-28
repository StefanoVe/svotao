# Contract: rings widget

**Feature**: 007 | **Spec**: [../spec.md](../spec.md) | **Research**: [../research.md](../research.md)

Paths are relative to `apps/svotao-ios/`. No comments in any code.

## 1. `SvotaoKit/Sources/NutritionCore/WidgetRings.swift`

```swift
public enum RingFill: Sendable, Equatable {
    case empty
    case partial(Double)
    case full
    case lapped(excess: Double)
}

public struct RingSlot: Sendable, Equatable {
    public let goal: NutrientGoal
    public let centreRadius: Double
    public let width: Double
    public let grooveWidth: Double

    public var arcLength: Double { WidgetRings.sweep * 2 * .pi * centreRadius }
    public func fill(for progress: MacroProgress) -> RingFill
}

public enum WidgetRings {
    public static let side = 58.0
    public static let sweep = 0.75
    public static let slots: [RingSlot]
    public static func calorieCaption(for progress: MacroProgress) -> String
}

extension DaySummary {
    public func progress(for goal: NutrientGoal) -> MacroProgress
}
```

`slots` is ordered from outside in: kcal, protein, carbs, fat, with the values of research R6. `fill` follows the last table of [data-model.md](../data-model.md).

## 2. `SvotaoKit/Sources/NutritionCore/DayTimeline.swift`

```swift
public enum DayTimeline {
    public static func nextMidnight(after now: Date, calendar: Calendar) -> Date
    public static func reloadDate(after now: Date, calendar: Calendar) -> Date
}

public struct ActiveEnergyReading: Codable, Sendable, Equatable {
    public let dayKey: String
    public let kcal: Double
    public init(kcal: Double, on day: Date, calendar: Calendar)
    public func kcal(on day: Date, calendar: Calendar) -> Double
}
```

- `nextMidnight`: `calendar.dateInterval(of: .day, for: now)?.end`, falling back to `now + 86400`.
- `reloadDate`: `min(now + 3600, nextMidnight + 60)`.

## 3. Shared by app and extension

`Svotao/Persistence/ActiveEnergyStore.swift`:

```swift
enum ActiveEnergyStore {
    static let key = "health.activeEnergyReading"
    static func read() -> ActiveEnergyReading?
    static func write(_ reading: ActiveEnergyReading)
    static func clear()
}
```

It uses `UserDefaults(suiteName: PersistenceController.appGroupIdentifier)`.

`Svotao/Intents/SvotaoLink.swift`:

```swift
enum SvotaoLink {
    static let today = URL(string: "svotao://today")!
}
```

`Svotao/Intents/DaySnapshot.swift`:

```swift
static func build(
    container: ModelContainer, now: Date = .now, suggestionLimit: Int = 2,
    activeEnergy: ActiveEnergyReading? = ActiveEnergyStore.read()
) throws -> DaySnapshot
```

It passes to `DaySummary.make`: `DiaryRepository.entries(on: now)` snapshots, `target?.targetValues`, the water total, `Calendar.current`, and the active energy. The active energy is `activeEnergy?.kcal(on: now, calendar:) ?? 0` when the profile has `useActiveEnergy && healthKitEnabled`, otherwise 0.

## 4. App only

`Svotao/App/WidgetRefresher.swift`:

```swift
@MainActor
final class WidgetRefresher {
    static let shared = WidgetRefresher()
    init(
        delay: Duration = .seconds(1),
        reload: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() })
    func startObservingSaves()
    func request()
    func sceneBecameActive()
    func sceneResignedActive()
}
```

| Call | Behaviour |
|---|---|
| `request()` while active (initial state) | starts one pending `Task` that sleeps `delay` and then reloads; if one is pending, does nothing |
| `request()` while not active | reloads at once |
| `sceneResignedActive()` | if a task is pending, cancels it and reloads once; then marks not active |
| `sceneBecameActive()` | marks active |
| `startObservingSaves()` | once; observes `ModelContext.didSave`, `object: nil`, `queue: .main`, and calls `request()` inside `MainActor.assumeIsolated` |

A cancelled task must not reload. `SvotaoApp.startFeatures()` calls `startObservingSaves()` as its last line.

`Svotao/Features/Health/ActiveEnergyProvider.swift`:

- `private func measure(on day: Date) async -> Double?`: 0 for a nil sum or `HKError.errorNoData`, `nil` for any other error.
- `func activeKcal(on day: Date) async -> Double`: 0 when the existing guard fails. On success, if `day` is today, write the reading and call `WidgetRefresher.shared.request()` when the rounded kcal or the day key changed. On `nil`, return the stored reading's `kcal(on: day)`, or 0.
- `func refreshToday() async`: calls `activeKcal(on: Day.today())` and discards the result.
- `struct EnergyRequest: Equatable { let day: Date; let activation: Int; let isCounted: Bool }`.

`Svotao/Features/Diary/DiaryDayView.swift`: add `@Query private var profiles: [Profile]` and `@State private var activation = 0`, incremented when `scenePhase` becomes `.active`. The energy task uses `.task(id: EnergyRequest(...))`, with `isCounted` = `useActiveEnergy && healthKitEnabled` of the first profile.

`Svotao/Features/Diary/RootView.swift`:

- `@State private var homeRevision = 0` and `.id(homeRevision)` directly on the `TabView`, before the other modifiers.
- In the `scenePhase` handler: `.active` calls `sceneBecameActive()` and increments an `activation` counter; any other phase calls `sceneResignedActive()`.
- `.task(id: EnergyRequest(day: Day.today(), ...))` calls `refreshToday()`.
- `onOpenURL`: a file URL as today; `url == SvotaoLink.today` calls `openToday()`:

```swift
private func openToday() {
    guard !isPresentingModally else { return }
    selectedDay = Day.today()
    selection = .diary
    homeRevision += 1
}
```

`isPresentingModally` is a private computed property of `RootView`: true when the `rootViewController` of any window of a connected `UIWindowScene` has a non-nil `presentedViewController`. It covers sheets opened by any screen and the onboarding cover.

`Svotao/Features/Settings/EraseAllView.swift`: `wipe()` also calls `ActiveEnergyStore.clear()` and `WidgetRefresher.shared.request()`.

## 5. Extension

`SvotaoWidgets/WidgetData.swift`:

- `SvotaoEntry` conforms to `TimelineEntry, Sendable`.
- `WidgetLoader.entries(now:) -> [SvotaoEntry]` (`@MainActor`) opens the container once and builds the entries for `now` and `DayTimeline.nextMidnight`.
- `WidgetLoader.previewEntry(isGalleryPreview:) -> SvotaoEntry` (`@MainActor`) is the first entry of `entries(now: .now)` with `isGalleryPreview` set.
- `WidgetLoader.timeline(entries:now:) -> Timeline<SvotaoEntry>` (`nonisolated`) uses `.after(DayTimeline.reloadDate(after: now, calendar: .current))`.
- `SvotaoProvider` (`AppIntentTimelineProvider`, used by `today` and `quickLog`, unchanged in behaviour) calls these: `snapshot(for:in:)` returns `previewEntry` with `context.isPreview`; `timeline(for:in:)` takes `entries(now:)` and `timeline(entries:now:)`.
- `kcalProgress` returns `min(snapshot.summary.kcal.ringProgress, 1)`.

`SvotaoWidgets/RingsProvider.swift`: `struct RingsProvider: TimelineProvider` with `Entry = SvotaoEntry`, no intent. `placeholder` is an empty entry. `getSnapshot` and `getTimeline` run the `WidgetLoader` calls in a `Task { @MainActor in }` and pass the result to the completion handler (`@Sendable`, so no unsafe annotation is needed). `getTimeline` uses the same policy as `SvotaoProvider`.

`SvotaoWidgets/RingsWidget.swift`: `struct RingsWidget: Widget`, kind `"rings"`, `StaticConfiguration(kind:provider:)` with `RingsProvider`, `.supportedFamilies([.accessoryCircular])`, `.contentMarginsDisabled()`, name `"rings.title"`, description `"rings.description"`. Add it last in `SvotaoWidgetsBundle`; the kinds `today` and `quickLog` do not change, and neither does `SvotaoConfigIntent`.

`SvotaoWidgets/RingArc.swift`:

```swift
struct RingArc: Shape {
    let centreRadius: Double
    let width: Double
    var share = 1.0
    var grooveWidth = 0.0
    var grooveShare = 0.0

    func path(in rect: CGRect) -> Path {
        let band = stroke(share: share, width: width, in: rect)
        guard grooveShare > 0 else { return band }
        return band.subtracting(stroke(share: grooveShare, width: grooveWidth, in: rect))
    }

    private func stroke(share: Double, width: Double, in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / WidgetRings.side
        var arc = Path()
        arc.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: centreRadius * scale,
            startAngle: .degrees(135),
            endAngle: .degrees(135 + 360 * WidgetRings.sweep * share),
            clockwise: false)
        return arc.strokedPath(StrokeStyle(lineWidth: width * scale, lineCap: .round))
    }
}
```

`SvotaoWidgets/RingsWidgetView.swift` draws each slot. `r`, `w` and `g` are centre radius, width and groove width:

| `RingFill` | Track (`trackColour`) | Progress (`Color.primary`), on top of the track |
|---|---|---|
| `.empty` | whole arc | none |
| `.partial(p)` | whole arc | `share: p` |
| `.full` | whole arc | `share: 1` |
| `.lapped(e)` | none | `share: 1`, `grooveWidth: g`, `grooveShare: e` |

- Caption: `RingsCaption` with `WidgetRings.calorieCaption(for: summary.kcal)`, inside the same `.privacySensitive()` stack; "1000" in the gallery sample; none in the placeholder. Metrics in research R6.
- `trackColour`: `Color(white: 0.35)`, or `Color(white: 0.3)` when `isLuminanceReduced`. It is a `Color` passed to `RingSlotView`, which fills the track with it. Progress is always `Color.primary`. There is no full-colour branch, and the whole view is `.widgetAccentable()`.
- Placeholder: the four ring tracks from `RingSlotView` with `Self.emptyFills` (all `.empty`, same geometry and `trackColour`), plus `Image(systemName: "fork.knife")` at `10.5 * scale`, `.primary`, centred, inside `.unredacted()`. No separate drawing code.
- Rings are `.privacySensitive()`. The state order is the table in data-model.md.
- `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(...)`, `.widgetURL(SvotaoLink.today)`, `.containerBackground(.clear, for: .widget)`.

## 6. Strings: `SvotaoWidgets/Localizable.xcstrings`

| Key | it | en |
|---|---|---|
| `rings.title` | Anelli di oggi | Today's rings |
| `rings.description` | Vedi i progressi di oggi: dall'esterno calorie, proteine, carboidrati e grassi. | See today's progress: from the outside in, calories, protein, carbohydrates and fat. |
| `rings.spoken.kcal %lld %lld` | Calorie: %1$lld su %2$lld. | Calories: %1$lld of %2$lld. |
| `rings.spoken.kcal.noTarget %lld` | Calorie: %lld, nessun obiettivo. | Calories: %lld, no target. |
| `rings.spoken.protein %lld %lld` | Proteine in grammi: %1$lld su %2$lld. | Protein in grams: %1$lld of %2$lld. |
| `rings.spoken.protein.noTarget %lld` | Proteine in grammi: %lld, nessun obiettivo. | Protein in grams: %lld, no target. |
| `rings.spoken.carbs %lld %lld` | Carboidrati in grammi: %1$lld su %2$lld. | Carbohydrates in grams: %1$lld of %2$lld. |
| `rings.spoken.carbs.noTarget %lld` | Carboidrati in grammi: %lld, nessun obiettivo. | Carbohydrates in grams: %lld, no target. |
| `rings.spoken.fat %lld %lld` | Grassi in grammi: %1$lld su %2$lld. | Fat in grams: %1$lld of %2$lld. |
| `rings.spoken.fat.noTarget %lld` | Grassi in grammi: %lld, nessun obiettivo. | Fat in grams: %lld, no target. |
| `rings.spoken.sample` | Esempio: calorie, proteine, carboidrati e grassi in quattro anelli. | Example: calories, protein, carbohydrates and fat in four rings. |
| `rings.spoken.unavailable` | Dati di oggi non disponibili. Apri Svotao. | Today's data is not available. Open Svotao. |
| `rings.spoken.hidden` | Contenuto nascosto. | Content hidden. |

Values are rounded with `.rounded()`. Example call: `String(localized: "rings.spoken.kcal \(eaten) \(target)")` with `Int` arguments, which produces the key above.

## 7. `project.yml`

No change to the `SvotaoWidgets` sources: the widget compiles no asset catalog. Run `npx nx run svotao-ios:generate` after any `project.yml` change.
