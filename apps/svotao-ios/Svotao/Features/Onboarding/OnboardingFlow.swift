import NutritionCore
import SwiftData
import SwiftUI

/// First-run profile setup (T031, US2-1). RootView shows it full-screen while no Profile exists.
/// Nothing is written until "Inizia": saving the Profile would close the cover before the summary
/// is seen, so the summary only displays values computed from the draft.
struct OnboardingFlow: View {
    @Environment(\.modelContext) private var context
    @State private var step: Step = .sex
    @State private var sex: Sex = .female
    @State private var birthDate: Date = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    @State private var heightCm: Double = 170
    @State private var weightKg: Double = 70
    @State private var activity: ActivityLevel = .moderate
    @State private var goal: Goal = .maintain
    @State private var weeklyRateKg: Double = 0.5
    @State private var errorMessage: String?

    enum Step: Int, CaseIterable {
        case sex, birthDate, height, weight, activity, goal, summary

        var title: String {
            switch self {
            case .sex: "Sesso"
            case .birthDate: "Data di nascita"
            case .height: "Altezza"
            case .weight: "Peso"
            case .activity: "Attività"
            case .goal: "Obiettivo"
            case .summary: "Il tuo piano"
            }
        }
    }

    // MARK: - Draft values

    private var birthDateRange: ClosedRange<Date> {
        let calendar = Calendar.current
        let oldest = calendar.date(byAdding: .year, value: -Profile.ageRange.upperBound, to: .now) ?? .distantPast
        let youngest = calendar.date(byAdding: .year, value: -Profile.ageRange.lowerBound, to: .now) ?? .now
        return oldest...youngest
    }

    /// 0 for maintain; otherwise the slider value rounded to 0.1 kg (data-model.md `Profile.weeklyRateKg`).
    private var rateKg: Double {
        goal == .maintain ? 0 : (weeklyRateKg * 10).rounded() / 10
    }

    private var input: TargetInput {
        TargetInput(
            sex: sex, birthDate: birthDate, heightCm: heightCm, weightKg: weightKg,
            activityLevel: activity, goal: goal, weeklyRateKg: rateKg)
    }

    private var stepIsValid: Bool {
        switch step {
        case .height: Profile.heightRange.contains(heightCm)
        case .weight: WeightLog.kgRange.contains(weightKg)
        default: true
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                stepContent
            }
            .navigationTitle(step.title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { navigationBar }
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case .sex: sexStep
        case .birthDate: birthDateStep
        case .height:
            Section {
                RangedNumberField(title: "Altezza", unit: "cm", value: $heightCm, range: Profile.heightRange)
            } footer: {
                Text("Da 120 a 230 cm.")
            }
        case .weight:
            Section {
                RangedNumberField(title: "Peso attuale", unit: "kg", value: $weightKg, range: WeightLog.kgRange)
            } footer: {
                Text("Da 25 a 350 kg. È il primo peso del diario; i valori successivi si registrano dalla scheda Progressi.")
            }
        case .activity: activityStep
        case .goal: goalStep
        case .summary: summaryStep
        }
    }

    private var sexStep: some View {
        Section {
            Picker("Sesso", selection: $sex) {
                Text("Femmina").tag(Sex.female)
                Text("Maschio").tag(Sex.male)
            }
            .pickerStyle(.inline)
        } footer: {
            Text("Serve per il metabolismo basale. I dati restano sul dispositivo.")
        }
    }

    private var birthDateStep: some View {
        Section {
            DatePicker("Data di nascita", selection: $birthDate, in: birthDateRange, displayedComponents: .date)
        } footer: {
            Text("Età consentita: da 14 a 100 anni.")
        }
    }

    private var activityStep: some View {
        Section {
            Picker("Attività", selection: $activity) {
                ForEach(ActivityLevel.allCases, id: \.self) { level in
                    Text(Self.activityName(level)).tag(level)
                }
            }
            .pickerStyle(.inline)
        } footer: {
            Text("Il fabbisogno è il metabolismo basale moltiplicato per questo fattore.")
        }
    }

    private var goalStep: some View {
        Section {
            Picker("Obiettivo", selection: $goal) {
                Text("Perdere peso").tag(Goal.lose)
                Text("Mantenere").tag(Goal.maintain)
                Text("Aumentare peso").tag(Goal.gain)
            }
            .pickerStyle(.inline)
            if goal != .maintain {
                Slider(value: $weeklyRateKg, in: Profile.weeklyRateRange, step: 0.1) {
                    Text("Ritmo settimanale")
                }
                LabeledContent("Ritmo") {
                    Text("\(rateKg.formatted(.number.precision(.fractionLength(1)))) kg a settimana")
                        .monospacedDigit()
                }
            }
        } footer: {
            Text(goal == .maintain
                 ? "Il target resta pari al fabbisogno."
                 : "Tra 0,1 e 1,0 kg a settimana.")
        }
    }

    private var summaryStep: some View {
        let targets = TargetCalculator.compute(input, now: .now)
        let age = TargetCalculator.age(birthDate: birthDate, now: .now)
        let dailyDelta = rateKg * TargetCalculator.kcalPerKgFat / 7
        return Group {
            Section("Obiettivo giornaliero") {
                LabeledContent("Energia") {
                    Text("\(targets.kcal) kcal").bold().monospacedDigit()
                }
                LabeledContent("Proteine", value: "\(targets.proteinG) g")
                LabeledContent("Carboidrati", value: "\(targets.carbsG) g")
                LabeledContent("Grassi", value: "\(targets.fatG) g")
                if targets.flooredAt1200 {
                    Text("Il calcolo risulta sotto 1200 kcal e viene portato a 1200. Puoi cambiarlo in Impostazioni, Obiettivi.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Come è calcolato") {
                Text("Metabolismo basale con la formula Mifflin-St Jeor: 10 × peso + 6,25 × altezza − 5 × età + 5 per gli uomini, e la stessa cifra − 161 per le donne.")
                Text("Con i tuoi dati (età \(age), \(Int(heightCm.rounded())) cm, \(weightKg.formatted(.number.precision(.fractionLength(0...1)))) kg): \(Int(targets.bmr.rounded())) kcal al giorno.")
                Text("Fabbisogno = metabolismo basale × fattore di attività: \(Int(targets.tdee.rounded())) kcal al giorno.")
                if goal != .maintain {
                    Text("Per \(goal == .lose ? "perdere" : "aumentare") \(rateKg.formatted(.number.precision(.fractionLength(1)))) kg a settimana si \(goal == .lose ? "sottraggono" : "aggiungono") circa \(Int(dailyDelta.rounded())) kcal al giorno (7700 kcal per kg).")
                }
                Text("Proteine: 1,6 g per kg se perdi peso, 1,2 g altrimenti. Grassi: 30% delle kcal. Carboidrati: il resto.")
            }
            .font(.callout)
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
    }

    private var navigationBar: some View {
        VStack(spacing: 12) {
            ProgressView(value: Double(step.rawValue), total: Double(Step.allCases.count - 1))
                .progressViewStyle(.linear)
            HStack {
                if step != .sex {
                    Button("Indietro") { step = Step(rawValue: step.rawValue - 1) ?? .sex }
                        .buttonStyle(.bordered)
                }
                Spacer()
                if step == .summary {
                    Button("Inizia") { finish() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Avanti") { step = Step(rawValue: step.rawValue + 1) ?? .summary }
                        .buttonStyle(.borderedProminent)
                        .disabled(!stepIsValid)
                }
            }
        }
        .padding()
        .background(.bar)
    }

    // MARK: - Actions

    /// Writes the Profile and the first weight; `logWeight` also saves the automatic TargetSet.
    private func finish() {
        let profile = Profile(
            sex: sex.rawValue, birthDate: birthDate, heightCm: heightCm,
            activityLevel: activity.rawValue, goal: goal.rawValue, weeklyRateKg: rateKg)
        context.insert(profile)
        do {
            try TargetRepository(context: context).logWeight(kg: weightKg)
        } catch {
            context.delete(profile)
            errorMessage = error.localizedDescription
        }
    }

    private static func activityName(_ level: ActivityLevel) -> String {
        switch level {
        case .sedentary: "Sedentario (poco o nessun esercizio)"
        case .light: "Leggero (esercizio 1–3 giorni a settimana)"
        case .moderate: "Moderato (esercizio 3–5 giorni a settimana)"
        case .active: "Attivo (esercizio 6–7 giorni a settimana)"
        case .veryActive: "Molto attivo (lavoro fisico o doppio allenamento)"
        }
    }
}

/// Numeric field that follows the device locale (so "72,5" works) and shows the allowed range.
private struct RangedNumberField: View {
    let title: LocalizedStringKey
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, value: $value, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(.secondary)
            }
        }
        if !range.contains(value) {
            Text("Inserisci un valore tra \(range.lowerBound.formatted()) e \(range.upperBound.formatted()) \(unit).")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}
