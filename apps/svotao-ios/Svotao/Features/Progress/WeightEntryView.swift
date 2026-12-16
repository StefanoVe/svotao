import NutritionCore
import SwiftData
import SwiftUI

/// Logs one Svotao body weight for a day (T035, FR-005). `logWeight` keeps one Svotao weight per day
/// and recomputes the automatic targets.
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
                    if !kgIsValid {
                        Text("Inserisci un valore tra 25 e 350 kg.")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    DatePicker("Giorno", selection: $day, in: ...Day.today(), displayedComponents: .date)
                } footer: {
                    Text("Una sola misura per giorno: salvarne un'altra sostituisce quella del giorno.")
                }
                if let message {
                    Section { Text(message).foregroundStyle(.red) }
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

    /// Starts from the latest weight so small corrections are quick.
    private func prefill() {
        if let latest = try? TargetRepository(context: context).latestWeight() {
            kg = latest.kg
        }
    }

    private func save() {
        do {
            // Today uses the current instant so the measurement sorts after earlier ones that day.
            let when = Calendar.current.isDateInToday(day) ? Date.now : day
            try TargetRepository(context: context).logWeight(kg: kg, on: when)
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
