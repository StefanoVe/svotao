import NutritionCore
import SwiftData
import SwiftUI

/// One diary day, grouped by meal slot, with totals against the current targets (T017, FR-003, FR-004).
struct DiaryDayView: View {
    @Binding var day: Date
    @Environment(\.modelContext) private var context
    @Query private var allEntries: [DiaryEntry]
    @Query(sort: \TargetSet.effectiveFrom, order: .reverse) private var targets: [TargetSet]
    @State private var editing: DiaryEntry?
    @State private var addingSlot: MealSlot?
    @State private var showingAddFood = false

    private var entries: [DiaryEntry] {
        let start = Day.start(of: day)
        let end = Day.adding(1, to: start)
        return allEntries.filter { $0.day >= start && $0.day < end }.sorted { $0.loggedAt < $1.loggedAt }
    }

    private var target: TargetSet? { targets.first { $0.effectiveFrom <= day } }

    var body: some View {
        List {
            Section {
                ActiveEnergyLoader(day: day) { kcal in
                    DayHeaderView(
                        day: day, eaten: Nutrients.total(entries.map(\.nutrientsSnapshot)),
                        target: target, activeEnergyKcal: kcal)
                }
                WaterCard(day: day, targetMl: target?.waterMl ?? 2000)
            }
            SuggestionsSection(day: day)
            RecurringCardsSection(day: day)
            ForEach(MealSlot.allCases, id: \.self) { slot in
                let slotEntries = entries.filter { $0.mealSlot == slot }
                Section {
                    ForEach(slotEntries) { entry in
                        Button { editing = entry } label: { EntryRow(entry: entry) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Elimina", role: .destructive) {
                                    try? DiaryRepository(context: context).delete(entry)
                                }
                            }
                    }
                    Button { addingSlot = slot } label: {
                        Label("Aggiungi", systemImage: "plus")
                    }
                    .accessibilityIdentifier("diary.addMeal.\(slot.rawValue)")
                    CopyMealButton(day: day, slot: slot)
                } header: {
                    HStack {
                        Text(slot.localizedName)
                        Spacer()
                        let kcal = Nutrients.total(slotEntries.map(\.nutrientsSnapshot)).kcal
                        Text("\(Int(kcal.rounded())) kcal").monospacedDigit()
                    }
                }
            }
        }
        .navigationTitle(day.formatted(.dateTime.weekday(.wide).day().month()))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SvotaoButton(.add) { showingAddFood = true }
                    .accessibilityLabel("Aggiungi alimento")
                    .accessibilityIdentifier("diary.addFood")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { day = Day.adding(-1, to: day) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Giorno precedente")
                DatePicker("Giorno", selection: $day, displayedComponents: .date).labelsHidden()
                Button { day = Day.adding(1, to: day) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Giorno successivo")
            }
        }
        .onChange(of: day) { _, new in
            let start = Day.start(of: new)
            if start != new { day = start }
        }
        .sheet(item: $editing) { EntryEditView(entry: $0) }
        .sheet(item: $addingSlot) { AddFoodSheet(day: day, slot: $0) }
        .sheet(isPresented: $showingAddFood) { AddFoodSheet(day: day) }
    }
}

struct EntryRow: View {
    let entry: DiaryEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(entry.displayName)
                Text(entry.quantityDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if entry.isEstimate {
                Image(systemName: "questionmark.circle")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Stima")
            }
            Text("\(Int(entry.nutrientsSnapshot.kcal.rounded())) kcal").monospacedDigit()
        }
        .contentShape(Rectangle())
    }
}

extension DiaryEntry {
    var quantityDescription: String {
        let q = quantity.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .g: return "\(q) g"
        case .ml: return "\(q) ml"
        case .serving: return "\(q) × \(servingLabel ?? String(localized: "porzione"))"
        }
    }
}

extension MealSlot: @retroactive Identifiable {
    public var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .breakfast: String(localized: "Colazione")
        case .lunch: String(localized: "Pranzo")
        case .dinner: String(localized: "Cena")
        case .snack: String(localized: "Spuntino")
        }
    }
}
