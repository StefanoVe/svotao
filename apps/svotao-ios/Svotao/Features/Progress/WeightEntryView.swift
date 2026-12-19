import NutritionCore
import SwiftData
import SwiftUI

struct WeightEntryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kg: Double = 70
    @State private var day: Date = Day.today()
    @State private var message: String?

    private var kgIsValid: Bool { WeightLog.kgRange.contains(kg) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Peso") {
                        HStack {
                            TextField("Peso", value: $kg, format: .number.precision(.fractionLength(0...1)))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                            Text("kg").foregroundStyle(.secondary)
                        }
                    }
                    FieldError(kgIsValid ? nil : "Inserisci un valore tra 25 e 350 kg.")
                    DatePicker("Giorno", selection: $day, in: ...Day.today(), displayedComponents: .date)
                } footer: {
                    Text("Una misura per giorno: una nuova sostituisce quella del giorno.")
                }
                if let message {
                    Section { FieldError(message) }
                }
            }
            .navigationTitle("Registra peso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .disabled(!kgIsValid)
                }
            }
            .onAppear(perform: prefill)
        }
    }

    private func prefill() {
        if let latest = try? TargetRepository(context: context).latestWeight() {
            kg = latest.kg
        }
    }

    private func save() {
        do {
            let when = Calendar.current.isDateInToday(day) ? Date.now : day
            try TargetRepository(context: context).logWeight(kg: kg, on: when)
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
