import SwiftData
import SwiftUI

struct RecurringMealList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \RecurringMeal.name) private var meals: [RecurringMeal]
    @State private var editing: RecurringMeal?
    @State private var creating = false
    @State private var feedback: InlineFeedback?

    var body: some View {
        List {
            if meals.isEmpty {
                ContentUnavailableView {
                    Label("Nessun pasto ricorrente", systemImage: "arrow.triangle.2.circlepath")
                } description: {
                    Text("Crea un pasto che si ripete in certi giorni: ti chiederemo di confermarlo.")
                } actions: {
                    Button("Nuovo pasto ricorrente") { creating = true }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                }
                .listRowBackground(Color.clear)
            }
            ForEach(meals) { meal in
                RecurringMealRow(
                    meal: meal,
                    onEdit: { editing = meal },
                    onActiveChange: { setActive($0, for: meal) }
                )
                .swipeActions {
                    SvotaoButton(.delete, role: .destructive) {
                        context.delete(meal)
                        save()
                    }
                }
            }
        }
        .diaryScreenStyle()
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

    private func setActive(_ active: Bool, for meal: RecurringMeal) {
        meal.isActive = active
        meal.updatedAt = .now
        save()
    }

    private func save() {
        do {
            try context.save()
        } catch {
            feedback = InlineFeedback(message: String(localized: "Salvataggio non riuscito: \(error.localizedDescription)"))
        }
    }
}

private struct RecurringMealRow: View {
    let meal: RecurringMeal
    let onEdit: () -> Void
    let onActiveChange: (Bool) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var scheduledDays: Int {
        meal.weekdays.nonzeroBitCount
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Button(action: onEdit) {
                HStack(spacing: 12) {
                    gauge
                    nameBlock
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Modifica il pasto")
            Toggle(isOn: Binding(get: { meal.isActive }, set: onActiveChange)) {
                Text("Attivo: \(meal.name)")
            }
            .labelsHidden()
        }
    }

    private var gauge: some View {
        GaugeRing(
            progress: Double(scheduledDays) / 7,
            color: meal.mealSlot.tint,
            lineWidth: 5
        ) {
            GaugeIcon(
                systemName: meal.mealSlot.iconName,
                foreground: meal.mealSlot.tint,
                background: Color(.tertiarySystemFill),
                size: 20)
        }
        .frame(width: 44, height: 44)
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(meal.name)
                .font(.headline)
                .foregroundStyle(Color.primary)
            Text("\(meal.mealSlot.localizedName) · \(RecurringWeekdays.summary(meal.weekdays))")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
    }
}
