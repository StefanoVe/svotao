import NutritionCore
import SwiftData
import SwiftUI

/// The Diary's list for one day (T020, R4, R13; T034, T040, T044, T045, T049). `DiaryDayView` builds it per day with
/// `.id(day)`, so the day-range queries, the expanded meal cards and the sheets are rebuilt on a day change.
///
/// Rows, top to bottom: the week strip, the goal card, the macro tiles, the water card, the suggestions, the recurring
/// cards, then one section per meal slot in `MealSlot.allCases` order. Each meal section starts with its `MealCardView`
/// header; the entry rows follow only while the slot is expanded (FR-018).
///
/// State: `expanded`, `addingSlot`, `copying` and `editing` live here. `day`, `today`, `anchorWeekStart` and
/// `visibleWeekOffset` come from `DiaryDayView`, so they survive a day change and a chip tap.
struct DiaryDayContent: View {
    @Binding var day: Date
    /// Active energy of `day`, loaded by `DiaryDayView` and added to the budget (FR-033).
    let activeEnergyKcal: Double
    /// Start of today, owned by `DiaryDayView` (R5).
    let today: Date
    /// The week that the strip's offset 0 shows, owned by `DiaryDayView`.
    let anchorWeekStart: Date
    /// Whole weeks the strip is paged from `anchorWeekStart`, owned by `DiaryDayView` (FR-011).
    @Binding var visibleWeekOffset: Int

    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var entries: [DiaryEntry]
    @Query private var waterLogs: [WaterLog]
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]
    @AppStorage(AppDependencies.waterTrackerEnabledKey, store: UserDefaults(suiteName: PersistenceController.appGroupIdentifier))
    private var waterEnabled = true
    @State private var editing: DiaryEntry?
    /// Meal slots whose entry rows are shown. It starts empty, so every card is collapsed on first display (FR-018).
    @State private var expanded: Set<MealSlot> = []
    @State private var addingSlot: MealSlot?
    @State private var copying: MealSlot?

    init(
        day: Binding<Date>,
        activeEnergyKcal: Double,
        today: Date,
        anchorWeekStart: Date,
        visibleWeekOffset: Binding<Int>
    ) {
        _day = day
        self.activeEnergyKcal = activeEnergyKcal
        self.today = today
        self.anchorWeekStart = anchorWeekStart
        _visibleWeekOffset = visibleWeekOffset
        _entries = Query(DiaryFetch.entries(on: day.wrappedValue))
        _waterLogs = Query(DiaryFetch.water(on: day.wrappedValue))
    }

    private var target: TargetSet? { targets.first { $0.effectiveFrom <= day } }

    /// Everything the goal card, the tiles and the header show for this day (T027, data-model.md `DaySummary`).
    private var summary: DaySummary {
        DaySummary.make(
            day: day,
            snapshots: entries.map(\.nutrientsSnapshot),
            target: target?.targetValues,
            activeEnergyKcal: activeEnergyKcal,
            waterMl: waterLogs.reduce(0) { $0 + $1.ml },
            calendar: calendar)
    }

    /// The day's eaten kcal: the sum of every meal card's kcal, so each meal's gauge shows its share.
    private var dayMealKcal: Int {
        MealSlot.allCases.reduce(0) { total, slot in
            total + MealCardSummary.make(
                slot: slot,
                items: entries.filter { $0.mealSlot == slot }.map(\.mealItemInput),
                locale: locale
            ).kcal
        }
    }

    /// "Oggi", "Ieri" or a short date (contracts/diary-ui.md › Header).
    private var titleText: String {
        switch WeekStrip.titleKind(for: day, today: today, calendar: calendar) {
        case .today: String(localized: "diary.today", defaultValue: "Oggi")
        case .yesterday: String(localized: "Ieri")
        case .other: day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    var body: some View {
        List {
            Section {
                WeekStripView(
                    selectedDay: $day,
                    today: today,
                    anchorWeekStart: anchorWeekStart,
                    visibleWeekOffset: $visibleWeekOffset
                )
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            // L2: the goal card and the macro tiles form one block (kcal and macros), so they share a section.
            Section {
                GoalCardView(summary: summary, activeEnergyKcal: activeEnergyKcal, slotKcal: Dictionary(uniqueKeysWithValues: MealSlot.allCases.map { slot in (slot, MealCardSummary.make(slot: slot, items: entries.filter { $0.mealSlot == slot }.map(\.mealItemInput), locale: locale).kcal) }))
                    #if DEBUG
                    // DEBUG-only Q6 timing hook (see `DiaryDayView.Perf`). Inert without `-diaryPerf`.
                    .onAppear { DiaryDayView.Perf.contentAppeared() }
                    #endif
                MacroTilesView(summary: summary)
            }
            if waterEnabled {
                Section {
                    WaterCardView(day: day, targetMl: summary.waterTargetMl)
                }
            }
            SuggestionsSection(day: day)
            RecurringCardsSection(day: day)
            ForEach(MealSlot.allCases, id: \.self) { slot in
                let slotEntries = entries.filter { $0.mealSlot == slot }
                let isExpanded = expanded.contains(slot)
                Section {
                    MealCardView(
                        summary: MealCardSummary.make(
                            slot: slot,
                            items: slotEntries.map(\.mealItemInput),
                            locale: locale),
                        dayKcal: dayMealKcal,
                        isExpanded: isExpanded,
                        onToggle: { toggle(slot) },
                        onAdd: { addingSlot = slot },
                        onCopy: { copying = slot })
                    if isExpanded {
                        ForEach(slotEntries) { entry in
                            Button { editing = entry } label: {
                                EntryRow(entry: entry).accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("diary.entry")
                                .swipeActions {
                                    Button("Elimina", role: .destructive) {
                                        try? DiaryRepository(context: context).delete(entry)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .navigationTitle(titleText)
        .navigationBarTitleDisplayMode(.large)
        .navigationSubtitle(DiaryStatusText.line(for: summary.status))
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background { DiaryHeaderBackground() }
        .sheet(item: $editing) { EntryEditView(entry: $0) }
        .sheet(item: $addingSlot) { AddFoodSheet(day: day, slot: $0) }
        .sheet(item: $copying) { slot in
            NavigationStack { CopyMealView(day: day, slot: slot) }
        }
    }

    /// Tapping a meal card. A meal with entries expands or collapses. A meal with no entries has nothing to show,
    /// so the tap opens `AddFoodSheet` for that meal instead, the same as its "+" (FR-016).
    /// The expand animation is `.snappy`, and none under Reduce Motion (FR-032).
    private func toggle(_ slot: MealSlot) {
        guard entries.contains(where: { $0.mealSlot == slot }) else {
            addingSlot = slot
            return
        }
        withAnimation(reduceMotion ? nil : .snappy) {
            if expanded.contains(slot) {
                expanded.remove(slot)
            } else {
                expanded.insert(slot)
            }
        }
    }
}

extension DiaryEntry {
    /// The input a meal card needs for this entry (data-model.md `MealItemInput`, R8).
    /// Identity is the food's id, else the recipe's id, else the entry's own id.
    var mealItemInput: MealItemInput {
        MealItemInput(
            identity: food?.id ?? recipe?.id ?? id,
            name: displayName,
            kcal: nutrientsSnapshot.kcal,
            loggedAt: loggedAt,
            categoryKey: food?.categoryKey)
    }
}

extension TargetSet {
    /// The plain values `DaySummary` uses (data-model.md `TargetValues`).
    var targetValues: TargetValues {
        TargetValues(kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG, waterMl: waterMl)
    }
}
