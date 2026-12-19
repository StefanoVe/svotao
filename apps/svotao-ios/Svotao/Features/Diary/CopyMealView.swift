import NutritionCore
import SwiftData
import SwiftUI

struct CopyMealView: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void = {}
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var sourceDay: Date
    @State private var sourceSlot: MealSlot
    @State private var wholeDay = false
    @State private var targetDay: Date
    @State private var targetSlot: MealSlot
    @State private var error: String?

    init(day: Date, slot: MealSlot, onDone: @escaping () -> Void = {}) {
        self.day = day
        self.slot = slot
        self.onDone = onDone
        _sourceDay = State(initialValue: Day.adding(-1, to: Day.start(of: day)))
        _sourceSlot = State(initialValue: slot)
        _targetDay = State(initialValue: Day.start(of: day))
        _targetSlot = State(initialValue: slot)
    }

    private var sourceEntries: [DiaryEntry] {
        let all = (try? DiaryRepository(context: context).entries(on: sourceDay)) ?? []
        return wholeDay ? all : all.filter { $0.mealSlot == sourceSlot }
    }

    private var isSameTarget: Bool {
        guard Day.start(of: sourceDay) == Day.start(of: targetDay) else { return false }
        return wholeDay || sourceSlot == targetSlot
    }

    var body: some View {
        let entries = sourceEntries
        Form {
            Section("Origine") {
                DatePicker("Giorno", selection: $sourceDay, displayedComponents: .date)
                Toggle("Tutta la giornata", isOn: $wholeDay)
                if !wholeDay {
                    Picker("Pasto", selection: $sourceSlot) {
                        ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                    }
                }
            }
            Section("Destinazione") {
                DatePicker("Giorno", selection: $targetDay, displayedComponents: .date)
                if !wholeDay {
                    Picker("Pasto", selection: $targetSlot) {
                        ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                    }
                }
            }
            Section("Da copiare") {
                if entries.isEmpty {
                    Text("Nessuna voce in questo giorno e pasto.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { EntryRow(entry: $0) }
                }
            }
            if isSameTarget {
                Section {
                    Text("Origine e destinazione coincidono: scegli un altro giorno o pasto.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Copia pasto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Copia") { copy(entries) }
                    .disabled(entries.isEmpty || isSameTarget)
            }
        }
    }

    private func copy(_ entries: [DiaryEntry]) {
        do {
            try DiaryRepository(context: context).copy(
                entries, to: Day.start(of: targetDay), slot: wholeDay ? nil : targetSlot)
            onDone()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CopyMealButton: View {
    let day: Date
    let slot: MealSlot
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Copia da un altro giorno", systemImage: "doc.on.doc")
        }
        .sheet(isPresented: $showing) {
            NavigationStack {
                CopyMealView(day: day, slot: slot, onDone: {})
            }
        }
    }
}
