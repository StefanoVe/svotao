import NutritionCore
import SwiftData
import SwiftUI

struct DiaryDayContent: View {
    @Binding var day: Date
    let activeEnergyKcal: Double
    let today: Date
    let anchorWeekStart: Date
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
    @State private var pendingReplacement: DiaryEntry?
    @State private var replacing: DiaryEntry?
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

    private var summary: DaySummary {
        DaySummary.make(
            day: day,
            snapshots: entries.map(\.nutrientsSnapshot),
            target: target?.targetValues,
            activeEnergyKcal: activeEnergyKcal,
            waterMl: waterLogs.reduce(0) { $0 + $1.ml },
            calendar: calendar)
    }

    private var dayMealKcal: Int {
        MealSlot.allCases.reduce(0) { total, slot in
            total + MealCardSummary.make(
                slot: slot,
                items: entries.filter { $0.mealSlot == slot }.map(\.mealItemInput),
                locale: locale
            ).kcal
        }
    }

    private var titleText: String {
        switch WeekStrip.titleKind(for: day, today: today, calendar: calendar) {
        case .today: String(localized: "diary.today", defaultValue: "Oggi")
        case .yesterday: String(localized: "Ieri")
        case .other: day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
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
                Section {
                    GoalCardView(summary: summary, activeEnergyKcal: activeEnergyKcal, slotKcal: Dictionary(uniqueKeysWithValues: MealSlot.allCases.map { slot in (slot, MealCardSummary.make(slot: slot, items: entries.filter { $0.mealSlot == slot }.map(\.mealItemInput), locale: locale).kcal) }))
                        #if DEBUG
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
                                let row = EntryRow(entry: entry)
                                Button { editing = entry } label: {
                                    row
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(row.accessibilityText)
                                .accessibilityIdentifier("diary.entry")
                                    .swipeActions {
                                        Button("Elimina", role: .destructive) {
                                            try? DiaryRepository(context: context).delete(entry)
                                        }
                                    }
                            }
                        }
                    }
                    .id(slot)
                }
            }
            .navigationTitle(titleText)
            .navigationBarTitleDisplayMode(.large)
            .navigationSubtitle(DiaryStatusText.line(for: summary.status))
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            .background { DiaryHeaderBackground() }
            .onChange(of: entries.map(\.persistentModelID)) { previous, _ in
                let addedSlots = entries
                    .filter { !previous.contains($0.persistentModelID) }
                    .map(\.mealSlot)
                expanded.formUnion(addedSlots)
                if let slot = addedSlots.last {
                    proxy.scrollTo(slot, anchor: .top)
                }
            }
            .sheet(item: $editing, onDismiss: presentPendingReplacement) { entry in
                EntryEditView(entry: entry, onReplaceFood: {
                    pendingReplacement = entry
                    editing = nil
                })
            }
            .sheet(item: $replacing) { entry in
                AddFoodSheet(day: day, slot: entry.mealSlot, replacing: entry)
            }
            .sheet(item: $addingSlot) { AddFoodSheet(day: day, slot: $0) }
            .sheet(item: $copying) { slot in
                NavigationStack { CopyMealView(day: day, slot: slot) }
            }
        }
    }

    private func presentPendingReplacement() {
        replacing = pendingReplacement
        pendingReplacement = nil
    }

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
    var targetValues: TargetValues {
        TargetValues(kcal: kcal, proteinG: proteinG, carbsG: carbsG, fatG: fatG, waterMl: waterMl)
    }
}
