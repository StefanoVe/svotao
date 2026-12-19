import NutritionCore
import SwiftData
import SwiftUI

struct WeekStripView: View {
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

    private var scrollPosition: Binding<Int?> {
        Binding(
            get: { visibleWeekOffset },
            set: { newValue in
                if let newValue { visibleWeekOffset = newValue }
            })
    }
}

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

struct DayChipView: View {
    let chip: DayChip
    var onSelect: () -> Void = {}

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    @ScaledMetric(relativeTo: .body) private var circleBase: CGFloat = 40

    private var circleSize: CGFloat { min(circleBase, 52) }

    private var selectedContent: Color {
        colorScheme == .dark && colorSchemeContrast == .increased ? Color.black : Color.white
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 6) {
                Text(weekdayText)
                    .font(.subheadline.weight(chip.isSelected ? .bold : .regular))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                dayCircle
                    .overlay(alignment: .topTrailing) {
                        if chip.hasEntries {
                            checkBadge
                                .offset(x: 3, y: -3)
                        }
                    }
            }
            .padding(.top, 10)
            .padding(.bottom, 5)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
            .background {
                Capsule().fill(Color(.systemBackground).opacity(0.6))
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 1.5)
        .accessibilityShowsLargeContentViewer()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(chip.isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var dayCircle: some View {
        ZStack {
            if chip.isSelected {
                Circle().fill(Color.accentColor)
            } else if chip.isToday {
                Circle().strokeBorder(
                    Color.accentColor,
                    style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            } else {
                Circle().fill(Color(.systemBackground))
            }
            Text(dayText)
                .font(.body.monospacedDigit())
                .fontWeight(chip.isSelected ? .bold : .regular)
                .foregroundStyle(chip.isSelected ? selectedContent : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(width: circleSize, height: circleSize)
    }

    private var checkBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 14, height: 14)
            .background(Circle().fill(Color.accentColor))
            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
            .accessibilityHidden(true)
    }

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
