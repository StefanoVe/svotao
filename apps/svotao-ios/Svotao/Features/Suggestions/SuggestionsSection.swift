import Habits
import NutritionCore
import SwiftData
import SwiftUI

struct SuggestionsSection: View {
    let day: Date
    @Environment(\.modelContext) private var context
    @Query private var recent: [DiaryEntry]
    @State private var error: String?

    init(day: Date) {
        self.day = day
        let cutoff = Day.adding(-HabitInput.windowDays, to: Day.today())
        _recent = Query(
            filter: #Predicate<DiaryEntry> { $0.loggedAt >= cutoff },
            sort: \DiaryEntry.loggedAt)
    }

    private struct Row: Identifiable {
        let id: String
        let slot: MealSlot
        let usual: DiaryEntry
        let name: String
        let quantityText: String
    }

    private var rows: [Row] {
        let calendar = Calendar.current
        guard calendar.isDate(day, inSameDayAs: .now) else { return [] }
        let now = Date.now
        let items = HabitInput.loggedItems(recent)
        let patterns = HabitEngine.patterns(
            from: items, now: now, calendar: calendar, windowDays: HabitInput.windowDays)
        let top = HabitEngine.suggestions(patterns: patterns, now: now, calendar: calendar, limit: 5)

        var latest: [String: DiaryEntry] = [:]
        for entry in recent {
            guard let key = HabitInput.key(for: entry) else { continue }
            let id = "\(key)|\(entry.mealSlotRaw)"
            if let current = latest[id], current.loggedAt >= entry.loggedAt { continue }
            latest[id] = entry
        }
        return top.compactMap { pattern in
            let id = "\(pattern.key)|\(pattern.mealSlot.rawValue)"
            guard let usual = latest[id] else { return nil }
            return Row(
                id: id, slot: pattern.mealSlot, usual: usual,
                name: usual.displayName, quantityText: usual.quantityDescription)
        }
    }

    var body: some View {
        let rows = rows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    Button { log(row) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(row.name)
                                Text(row.quantityText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Registra \(row.name)")
                }
            } header: {
                Text(rows.first.map { "Suggerimenti - \($0.slot.localizedName)" } ?? "Suggerimenti")
            } footer: {
                if let error { Text(error).foregroundStyle(.red) }
            }
            Section {
                Divider()
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .accessibilityHidden(true)
            }
        }
    }

    private func log(_ row: Row) {
        do {
            try DiaryRepository(context: context).log(
                food: row.usual.food, recipe: row.usual.recipe,
                quantity: row.usual.quantity, unit: row.usual.unit,
                servingLabel: row.usual.servingLabel, slot: row.slot, day: day,
                origin: .suggestion)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
