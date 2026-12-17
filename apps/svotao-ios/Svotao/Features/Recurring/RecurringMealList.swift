import SwiftData
import SwiftUI

/// All recurring meals: edit, pause, delete (T058). Pushed from the settings or diary navigation.
struct RecurringMealList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \RecurringMeal.name) private var meals: [RecurringMeal]
    @State private var editing: RecurringMeal?
    @State private var creating = false
    @State private var feedback: InlineFeedback?

    var body: some View {
        List {
            if meals.isEmpty {
                ContentUnavailableView(
                    "Nessun pasto ricorrente",
                    systemImage: "arrow.triangle.2.circlepath",
                    description: Text("Crea un pasto che si ripete in certi giorni: ti chiederemo di confermarlo."))
            }
            ForEach(meals) { meal in
                HStack {
                    Button { editing = meal } label: {
                        VStack(alignment: .leading) {
                            Text(meal.name)
                            Text("\(meal.mealSlot.localizedName) · \(RecurringWeekdays.summary(meal.weekdays))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Toggle("Attivo", isOn: Binding(
                        get: { meal.isActive },
                        set: { active in
                            meal.isActive = active
                            meal.updatedAt = .now
                            save()
                        }))
                    .labelsHidden()
                }
                .swipeActions {
                    SvotaoButton(.delete, role: .destructive) {
                        context.delete(meal)
                        save()
                    }
                }
            }
        }
        .inlineFeedback($feedback)
        .navigationTitle("Pasti ricorrenti")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SvotaoButton(.add) { creating = true }
                    .accessibilityLabel("Nuovo pasto ricorrente")
            }
        }
        .sheet(item: $editing) { meal in
            NavigationStack { RecurringMealEditor(meal: meal) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { RecurringMealEditor(meal: nil) }
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            feedback = InlineFeedback(message: "Salvataggio non riuscito: \(error.localizedDescription)")
        }
    }
}
