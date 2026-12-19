import Foundation
import MealAssistant
import SwiftUI

enum PortionEditMessage {
    static var weightOutOfRange: String {
        String(localized: "Inserisci un peso tra 1 e 5000")
    }
}

struct FoodPortionSection: View {
    private let food: RequestedFood
    private let isDeciding: Bool
    private let onChange: (RequestedPortion) -> Void

    init(food: RequestedFood, isDeciding: Bool, onChange: @escaping (RequestedPortion) -> Void) {
        self.food = food
        self.isDeciding = isDeciding
        self.onChange = onChange
    }

    var body: some View {
        if showsSection {
            GroupedSection("Quantità") {
                if isDeciding {
                    FoodBusyIndicator(index: food.index, label: "Calcolo la porzione…", identifier: "portionBusy")
                } else if let portion = food.portion {
                    FoodPortionControl(portion: portion, reason: food.portionReason, index: food.index, onChange: onChange)
                } else {
                    FoodPortionToSetControl(fallback: food.portionFallback, index: food.index, onChange: onChange)
                }
            }
        }
    }

    private var showsSection: Bool {
        if food.state == .alternatives {
            return false
        }
        if isDeciding || food.portion != nil {
            return true
        }
        return [FoodCardState.proposed, .estimate].contains(food.state)
    }
}

struct FoodPortionToSetControl: View {
    @FocusState private var isWeightFocused: Bool
    @State private var weightText = ""
    @State private var isWeightRejected = false
    private let fallback: PortionFallback?
    private let index: Int
    private let onChange: (RequestedPortion) -> Void

    init(fallback: PortionFallback?, index: Int, onChange: @escaping (RequestedPortion) -> Void) {
        self.fallback = fallback
        self.index = index
        self.onChange = onChange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Porzione da impostare")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityLabel("Porzione da impostare")
                .accessibilityIdentifier("assistant.card.\(index).portion")
            FieldError(note)
                .accessibilityIdentifier("assistant.card.\(index).portionToSet")
            weightRow
        }
        .onAppear {
            isWeightFocused = true
        }
        .onChange(of: isWeightFocused) { _, focused in
            if !focused {
                commitWeight()
            }
        }
    }

    private var note: String {
        switch fallback {
        case .bridgeUnavailable:
            String(localized: "Non ho potuto chiedere la porzione a Claude. Inserisci tu il peso.")
        case .invalidAnswer:
            String(localized: "Claude non ha dato una porzione valida. Inserisci tu il peso.")
        case nil:
            String(localized: "Inserisci il peso della porzione.")
        }
    }

    private var weightRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("Peso in grammi", text: $weightText)
                    .keyboardType(.numbersAndPunctuation)
                    .submitLabel(.done)
                    .textFieldStyle(.roundedBorder)
                    .focused($isWeightFocused)
                    .onSubmit { commitWeight() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("assistant.card.\(index).portion.field")
                Text("g")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            FieldError(isWeightRejected ? PortionEditMessage.weightOutOfRange : nil)
        }
    }

    private var enteredGrams: Double? {
        Double(weightText.replacingOccurrences(of: ",", with: "."))
    }

    private func commitWeight() {
        guard !weightText.isEmpty else { return }
        guard let grams = enteredGrams,
              let portion = PortionResolver.edited(quantity: grams, unit: .g, perUnitGrams: nil)
        else {
            isWeightRejected = true
            return
        }
        isWeightRejected = false
        onChange(portion)
    }
}
