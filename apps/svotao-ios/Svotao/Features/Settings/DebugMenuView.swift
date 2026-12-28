#if DEBUG
import NutritionCore
import SwiftData
import SwiftUI

struct DebugMenuView: View {
    @Environment(\.modelContext) private var context
    @State private var days = 14
    @State private var message: String?
    @State private var simulatedCode = ""
    @State private var showingSimulatedScan = false

    var body: some View {
        Form {
            Section("Dati demo") {
                Stepper("Giorni: \(days)", value: $days, in: 1...120)
                Button { seed() } label: {
                    SettingsActionLabel("Genera storico demo", systemImage: "clock.arrow.circlepath")
                }
            }
            Section {
                TextField("Codice a barre", text: $simulatedCode)
                    .keyboardType(.numberPad)
                Button { showingSimulatedScan = true } label: {
                    SettingsActionLabel("Simula codice a barre", systemImage: "barcode.viewfinder")
                }
                .disabled(trimmedSimulatedCode.isEmpty)
            } header: {
                Text("Simula codice a barre")
            } footer: {
                Text("Esegue lo stesso flusso di una scansione: libreria, fonti online, poi registrazione.")
            }
            Section {
                Button(role: .destructive) { erase() } label: {
                    SettingsActionLabel("Cancella archivio", systemImage: "trash", isDestructive: true)
                }
            }
            if let message { Text(message).font(.footnote) }
        }
        .diaryScreenStyle()
        .navigationTitle("Debug")
        .navigationDestination(isPresented: $showingSimulatedScan) {
            BarcodeResultView(
                code: trimmedSimulatedCode, day: Day.today(), slot: slotNow,
                onDone: { showingSimulatedScan = false })
        }
    }

    private var trimmedSimulatedCode: String {
        simulatedCode.trimmingCharacters(in: .whitespaces)
    }

    private var slotNow: MealSlot {
        MealSlot.defaultSlot(
            minuteOfDay: Calendar.current.component(.hour, from: .now) * 60
                + Calendar.current.component(.minute, from: .now))
    }

    private func seed() {
        let cal = Calendar.current
        let breakfast = Food(name: "Yogurt greco", basis: .per100g,
                             nutrients: Nutrients(kcal: 97, fat: 5, carbs: 3.6, protein: 9),
                             servings: [Serving(label: "vasetto", grams: 170)], source: .manual)
        let lunch = Food(name: "Pasta al pomodoro", nutrients: Nutrients(kcal: 160, fat: 3, carbs: 29, protein: 5),
                         source: .manual)
        let dinner = Food(name: "Petto di pollo", nutrients: Nutrients(kcal: 110, fat: 1.2, carbs: 0, protein: 23),
                          source: .manual)
        [breakfast, lunch, dinner].forEach(context.insert)
        let today = Day.today()
        for offset in 1...days {
            let day = Day.adding(-offset, to: today)
            let weekday = cal.component(.weekday, from: day)
            func at(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: day) ?? day }
            func add(_ food: Food, _ qty: Double, _ unit: QuantityUnit, _ slot: MealSlot, _ time: Date, label: String? = nil) {
                guard let snap = DiaryRepository.snapshot(food: food, recipe: nil, quantity: qty, unit: unit, servingLabel: label) else { return }
                let e = DiaryEntry(day: day, mealSlot: slot, food: food, quantity: qty, unit: unit,
                                   servingLabel: label, nutrientsSnapshot: snap, origin: .manual)
                e.loggedAt = time
                context.insert(e)
            }
            if (2...6).contains(weekday) { add(breakfast, 1, .serving, .breakfast, at(7, 45), label: "vasetto") }
            add(lunch, 120, .g, .lunch, at(13, 30))
            add(dinner, 150, .g, .dinner, at(20, 0))
            context.insert(WaterLog(day: day, ml: 1500, origin: .manual))
            if offset % 4 == 0 {
                context.insert(WeightLog(day: day, measuredAt: at(7, 0), kg: 78 + Double(offset) * 0.05, source: .svotao))
            }
        }
        try? context.save()
        message = String(localized: "Generati \(days) giorni.")
    }

    private func erase() {
        for model in SvotaoSchema.models {
            try? context.delete(model: model)
        }
        try? context.save()
        message = String(localized: "Archivio cancellato.")
    }
}
#endif
