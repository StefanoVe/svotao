import NutritionCore
import SwiftData
import SwiftUI

/// The week strip at the top of the Diary day screen (contracts/diary-ui.md › Week strip; research R3, R4, R5).
///
/// Interface, for the parent (`DiaryDayView` / `DiaryDayContent`, tasks T033–T034):
///
/// ```swift
/// WeekStripView(
///     selectedDay: $selectedDay,            // start of the selected day. A chip tap writes it. Paging never does.
///     today: today,                         // start of today. The parent refreshes it on appear, on scene
///                                           //   activation and on `.NSCalendarDayChanged`. Only `today` changes at midnight.
///     anchorWeekStart: anchorWeekStart,     // the week that offset 0 shows. The parent sets it, and resets
///                                           //   `visibleWeekOffset` to 0, on a calendar pick or on "Oggi".
///     visibleWeekOffset: $visibleWeekOffset // whole weeks from the anchor for the visible page, −520…520.
///                                           //   Dragging writes it. The parent keeps it so paging survives a chip tap.
/// )
/// ```
///
/// Paging and markers:
/// - Each week is a `WeekPage`. Its own `@Query` fetches only the `day` values of its seven days
///   (`DiaryFetch.entries(inWeekStartingAt:)`, R4). `WeekStrip.markedDays` turns them into the dot markers.
///   The page is keyed by its week start, so a re-anchor builds a new query.
/// - Each page is exactly the scroll view's width (`containerRelativeFrame`), with `.paging` snapping. The row's
///   Dynamic Type is capped at `.accessibility1` (H2), so seven chips fit one screen at every size and the
///   selected day stays visible; the larger text is in each chip's Large Content Viewer.
/// - Paging animates only when Reduce Motion is off (FR-032).
struct WeekStripView: View {
    /// Pages reachable by paging, relative to the anchor week (R5).
    static let offsetRange = -520...520

    @Binding var selectedDay: Date
    let today: Date
    let anchorWeekStart: Date
    @Binding var visibleWeekOffset: Int

    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        selectedDay: Binding<Date>,
        today: Date,
        anchorWeekStart: Date,
        visibleWeekOffset: Binding<Int>
    ) {
        self._selectedDay = selectedDay
        self.today = today
        self.anchorWeekStart = anchorWeekStart
        self._visibleWeekOffset = visibleWeekOffset
    }

    var body: some View {
        VStack(spacing: 0) {
            scrollRow
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("diary.weekStrip")
    }

    /// The strip's text stops growing at `.accessibility1` (H2): a week of seven chips fits the screen, and a
    /// chip's full text is in its Large Content Viewer. So every size pages one week per screen, and the selected
    /// day stays visible.
    private var scrollRow: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Self.offsetRange, id: \.self) { offset in
                    WeekPage(
                        weekStart: WeekStrip.weekStart(offset: offset, from: anchorWeekStart, calendar: calendar),
                        calendar: calendar,
                        today: today,
                        selectedDay: selectedDay,
                        onSelect: { selectedDay = $0 }
                    )
                    .id(offset)
                }
            }
            .scrollTargetLayout()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: scrollPosition)
        .animation(reduceMotion ? nil : .snappy, value: visibleWeekOffset)
    }

    /// Bridges the `Int` offset to the optional id that `scrollPosition(id:)` requires.
    private var scrollPosition: Binding<Int?> {
        Binding(
            get: { visibleWeekOffset },
            set: { newValue in
                if let newValue { visibleWeekOffset = newValue }
            })
    }
}

/// One week of the strip: seven chips, with its own query for the entry-day markers (R4).
private struct WeekPage: View {
    @Query private var entries: [DiaryEntry]

    private let weekStart: Date
    private let calendar: Calendar
    private let today: Date
    private let selectedDay: Date
    private let onSelect: (Date) -> Void

    init(
        weekStart: Date,
        calendar: Calendar,
        today: Date,
        selectedDay: Date,
        onSelect: @escaping (Date) -> Void
    ) {
        self.weekStart = weekStart
        self.calendar = calendar
        self.today = today
        self.selectedDay = selectedDay
        self.onSelect = onSelect
        _entries = Query(DiaryFetch.entries(inWeekStartingAt: weekStart, calendar: calendar))
    }

    var body: some View {
        let markedDays = WeekStrip.markedDays(entryDays: entries.map(\.day), calendar: calendar)
        HStack(spacing: 0) {
            ForEach(WeekStrip.days(weekStart: weekStart, calendar: calendar), id: \.self) { day in
                DayChipView(
                    chip: DayChip.make(
                        date: day, selectedDay: selectedDay, today: today,
                        markedDays: markedDays, calendar: calendar),
                    onSelect: { onSelect(day) })
            }
        }
        .containerRelativeFrame(.horizontal)
    }
}

/// One day chip of the week strip (data-model.md `DayChip`).
///
/// - Selected: a filled accent capsule with bold white text. Today, not selected: a 2 pt accent outline.
///   The two differ in shape, not only in colour (FR-008).
/// - Marker: a small dot under the number when the day has entries (FR-009). It is kept as a blank space when
///   not, so the chips stay aligned.
/// - Tap: `onSelect` (the parent writes `selectedDay`). The strip does not page.
/// - VoiceOver: "{weekday wide} {day}", then ", oggi" / ", today" and ", ha voci" / ", has entries"; the
///   `.isSelected` trait on the selected chip. Its id is `diary.day.<yyyy-MM-dd>`, built in Gregorian with
///   `en_US_POSIX` digits.
///
/// Weekday and day text use the environment locale and calendar, so the first weekday and the numbering follow
/// the device. Visible text uses Dynamic Type text styles. The hit target is at least 44 × 44 pt.
struct DayChipView: View {
    let chip: DayChip
    var onSelect: () -> Void = {}

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    /// Text and dot on the selected (system blue) fill. White everywhere except dark + Increase Contrast, where
    /// white on the brighter blue is 2.83:1 and black is 7.42:1 (H4).
    private var selectedContent: Color {
        colorScheme == .dark && colorSchemeContrast == .increased ? Color.black : Color.white
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 2) {
                Text(weekdayText)
                    .font(.caption.weight(chip.isSelected ? .bold : .regular))
                Text(dayText)
                    .font(.body.monospacedDigit())
                    .fontWeight(chip.isSelected ? .bold : .regular)
                Circle()
                    .fill(chip.isSelected ? selectedContent : Color.secondary)
                    .frame(width: 5, height: 5)
                    .opacity(chip.hasEntries ? 1 : 0)
            }
            .foregroundStyle(chip.isSelected ? selectedContent : Color.primary)
            // N3: at AX sizes the content is taller than 48 pt. The padding keeps the entry dot inside the capsule.
            .padding(.vertical, 6)
            .frame(minWidth: 56, maxWidth: .infinity, minHeight: 48)
            .background {
                if chip.isSelected {
                    Capsule().fill(Color.accentColor)
                } else if chip.isToday {
                    Capsule().strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(chip.isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    /// `.dateTime` with the environment locale, calendar and time zone. Callers add only the fields they show.
    private var formatStyle: Date.FormatStyle {
        var style = Date.FormatStyle.dateTime
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }

    private var weekdayText: String {
        chip.date.formatted(formatStyle.weekday(.abbreviated))
    }

    private var weekdayWideText: String {
        chip.date.formatted(formatStyle.weekday(.wide))
    }

    private var dayText: String {
        chip.date.formatted(formatStyle.day())
    }

    private var accessibilityLabel: String {
        var parts = ["\(weekdayWideText) \(dayText)"]
        if chip.isToday { parts.append(String(localized: "oggi")) }
        if chip.hasEntries { parts.append(String(localized: "ha voci")) }
        return parts.joined(separator: ", ")
    }

    /// `diary.day.<yyyy-MM-dd>` in Gregorian with `en_US_POSIX` digits, so it does not depend on the device language.
    private var identifier: String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: chip.date)
        return String(
            format: "diary.day.%04ld-%02ld-%02ld",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

#Preview("Settimana: selezionato, oggi, voci") {
    WeekStripPreviewHost()
        .padding(.vertical)
        .background(Color(.systemGroupedBackground))
        .modelContainer(WeekStripPreviewHost.container)
}

#Preview("Settimana: testo grande") {
    WeekStripPreviewHost()
        .padding(.vertical)
        .background(Color(.systemGroupedBackground))
        .modelContainer(WeekStripPreviewHost.container)
        .environment(\.dynamicTypeSize, .accessibility2)
}

/// Sample state for the previews: yesterday is selected (filled), today is outlined, and yesterday and three days
/// ago have entries (dots). Tapping a chip moves the selection; paging moves the visible week.
private struct WeekStripPreviewHost: View {
    @State private var selectedDay: Date = Day.adding(-1, to: Day.today())
    @State private var visibleWeekOffset = 0

    private let today = Day.today()

    var body: some View {
        WeekStripView(
            selectedDay: $selectedDay,
            today: today,
            anchorWeekStart: WeekStrip.weekStart(containing: today, calendar: .current),
            visibleWeekOffset: $visibleWeekOffset)
    }

    @MainActor
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: DiaryEntry.self, Food.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            let food = Food(
                name: "Yogurt greco 0%",
                nutrients: Nutrients(kcal: 57, fat: 0.4, carbs: 3.6, protein: 10),
                source: .manual)
            container.mainContext.insert(food)
            for offset in [-1, -3] {
                container.mainContext.insert(
                    DiaryEntry(
                        day: Day.adding(offset, to: Day.today()), mealSlot: .breakfast, food: food,
                        quantity: 150, unit: .g, nutrientsSnapshot: food.nutrients.forAmount(150),
                        origin: .manual))
            }
            return container
        } catch {
            fatalError("Preview container: \(error)")
        }
    }()
}
