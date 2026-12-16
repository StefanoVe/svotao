import NutritionCore
import SwiftData
import SwiftUI

/// Entry points for adding food to the diary. Later stories add label scan (US1),
/// barcode and online search (US3), recipes (US4) and the assistant (US5) here.
struct AddEntrySheet: View {
    let day: Date
    var slot: MealSlot = MealSlot.defaultSlot(
        minuteOfDay: Calendar.current.component(.hour, from: .now) * 60
            + Calendar.current.component(.minute, from: .now))
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        LabelScanFlow(day: day, slot: slot, onDone: { dismiss() })
                    } label: { Label("Scansiona etichetta", systemImage: "text.viewfinder") }
                    NavigationLink {
                        BarcodeScanView(day: day, slot: slot, onDone: { dismiss() })
                    } label: { Label("Scansiona codice a barre", systemImage: "barcode.viewfinder") }
                    NavigationLink {
                        FoodSearchView(day: day, slot: slot, onDone: { dismiss() })
                    } label: { Label("Cerca alimento", systemImage: "magnifyingglass") }
                    NavigationLink {
                        AssistantView(day: day, onDone: { dismiss() })
                    } label: { Label("Descrivi il pasto", systemImage: "text.bubble") }
                }
                Section {
                    NavigationLink {
                        FoodFormView(mode: .createAndLog(day: day, slot: slot), onDone: { dismiss() })
                    } label: { Label("Inserisci a mano", systemImage: "square.and.pencil") }
                    NavigationLink {
                        RecipeListView(day: day, slot: slot, onDone: { dismiss() })
                    } label: { Label("Ricette", systemImage: "fork.knife") }
                }
            }
            .navigationTitle(slot.localizedName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { dismiss() } } }
        }
    }
}

/// Logs an existing food: quantity, unit, slot (shared by search, barcode and library).
struct LogFoodView: View {
    let food: Food
    let day: Date
    @State var slot: MealSlot
    let origin: EntryOrigin
    var onDone: () -> Void
    @Environment(\.modelContext) private var context
    @State private var quantity: Double = 100
    @State private var unit: QuantityUnit = .g
    @State private var servingLabel: String?
    @State private var error: String?

    var body: some View {
        Form {
            Section(food.name) {
                if let brand = food.brand { Text(brand).foregroundStyle(.secondary) }
                QuantityField(quantity: $quantity, unit: $unit, servingLabel: $servingLabel,
                              servings: food.servings, basis: food.basis)
                Picker("Pasto", selection: $slot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
            }
            if let n = DiaryRepository.snapshot(
                food: food, recipe: nil, quantity: quantity, unit: unit, servingLabel: servingLabel)
            {
                Section("Valori") { NutrientSummary(nutrients: n) }
            }
            if food.source == .openFoodFacts {
                Section { Text("Dati prodotto: Open Food Facts, ODbL").font(.footnote).foregroundStyle(.secondary) }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Registra")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Registra") {
                    do {
                        try DiaryRepository(context: context).log(
                            food: food, quantity: quantity, unit: unit, servingLabel: servingLabel,
                            slot: slot, day: day, origin: origin)
                        onDone()
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
        .onAppear {
            if let first = food.servings.first {
                unit = .serving
                servingLabel = first.label
                quantity = 1
            } else {
                unit = food.basis == .per100ml ? .ml : .g
            }
        }
    }
}
