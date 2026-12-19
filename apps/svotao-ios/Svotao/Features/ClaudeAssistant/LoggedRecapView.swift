import FoodLookup
import NutritionCore
import SwiftUI

struct LoggedRecapItem: Identifiable, Equatable {
    let id: UUID
    let name: String
    let meal: MealSlot
    let day: Date
    let grams: Double
    let nutrients: Nutrients
    let provider: ProviderID?
    let nutritionEstimated: Bool
}

struct LoggedRecapView: View {
    private let items: [LoggedRecapItem]
    private let kcalLeftDays: [KcalLeftDay]
    private let onUndo: () -> Void
    private let onAddMore: () -> Void
    private let onDone: () -> Void

    init(
        items: [LoggedRecapItem],
        kcalLeftDays: [KcalLeftDay],
        onUndo: @escaping () -> Void,
        onAddMore: @escaping () -> Void,
        onDone: @escaping () -> Void
    ) {
        self.items = items
        self.kcalLeftDays = kcalLeftDays
        self.onUndo = onUndo
        self.onAddMore = onAddMore
        self.onDone = onDone
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupedSection("Registrato") {
                ForEach(Array(items.enumerated()), id: \.element.id) { position, item in
                    if position > 0 {
                        Divider()
                    }
                    LoggedRecapRow(item: item)
                }
                if !kcalLeftDays.isEmpty {
                    Divider()
                    kcalLeftLines
                }
            }
            GroupedSection {
                actions
            }
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier("assistant.recap")
    }

    private var accessibilityLabel: String {
        ([String(localized: "Registrato")] + items.map(\.accessibilityLabel))
            .joined(separator: ", ")
    }

    private var kcalLeftLines: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(kcalLeftDays, id: \.day) { kcalLeftDay in
                kcalLeftLine(for: kcalLeftDay)
            }
        }
    }

    @ViewBuilder
    private func kcalLeftLine(for kcalLeftDay: KcalLeftDay) -> some View {
        let dayName = recapDayName(kcalLeftDay.day)
        switch kcalLeftDay.progress.state {
        case .left(let kcal):
            kcalLeftText(String(localized: "Restano \(kcal) kcal per \(dayName)"), isSecondary: false)
        case .over(let kcal):
            kcalLeftText(String(localized: "Oltre di \(kcal) kcal per \(dayName)"), isSecondary: false)
        case .noTarget:
            kcalLeftText(String(localized: "Obiettivo non impostato"), isSecondary: true)
        }
    }

    private func kcalLeftText(_ text: String, isSecondary: Bool) -> some View {
        Text(text)
            .font(isSecondary ? .subheadline : .subheadline.weight(.semibold))
            .foregroundStyle(isSecondary ? .secondary : .primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityIdentifier("assistant.recap.kcalLeft")
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button("Fatto", action: onDone)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("assistant.recap.done")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    secondaryButtons
                }
                VStack(spacing: 10) {
                    secondaryButtons
                }
            }
        }
    }

    private var secondaryButtons: some View {
        Group {
            Button("Annulla registrazione", action: onUndo)
                .accessibilityIdentifier("assistant.recap.undo")
            Button("Aggiungi altro", action: onAddMore)
                .accessibilityIdentifier("assistant.recap.addMore")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
    }
}

private struct LoggedRecapRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let item: LoggedRecapItem

    init(item: LoggedRecapItem) {
        self.item = item
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            nameAndBadgeLayout {
                Text(item.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                sourceBadge
            }
            Text("\(item.grams, format: .number) g · \(item.meal.localizedName) · \(dayName)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            figures
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.accessibilityLabel)
    }

    private func nameAndBadgeLayout<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            content()
        }
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if item.nutritionEstimated {
            EstimateBadge()
        } else if let provider = item.provider {
            SourceBadge(provider: provider)
        }
    }

    private var figures: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                kcalText
                macroTexts
            }
            VStack(alignment: .leading, spacing: 4) {
                kcalText
                macroTexts
            }
        }
    }

    private var kcalText: some View {
        Text("\(item.nutrients.kcal, format: .number) kcal")
            .font(.body.weight(.semibold))
            .monospacedDigit()
    }

    private var macroTexts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                macroValues
            }
            VStack(alignment: .leading, spacing: 2) {
                macroValues
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }

    @ViewBuilder
    private var macroValues: some View {
        Text("P \(item.nutrients.protein, format: .number) g")
        Text("C \(item.nutrients.carbs, format: .number) g")
        Text("G \(item.nutrients.fat, format: .number) g")
    }

    private var dayName: String {
        recapDayName(item.day)
    }
}

private extension LoggedRecapItem {
    var accessibilityLabel: String {
        let kcalText = nutrients.kcal.formatted(.number)
        let gramsText = grams.formatted(.number)
        return [name, sourceLabel, "\(gramsText) g", "\(kcalText) kcal"]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    var sourceLabel: String {
        if nutritionEstimated { return "Stima" }
        guard let provider else { return "" }
        return FoodFigures.sourceTitle(provider)
    }
}

private func recapDayName(_ day: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(day) || calendar.isDateInYesterday(day) {
        return day.formatted(.relative(presentation: .named, unitsStyle: .wide))
    }
    return day.formatted(.dateTime.day().month(.abbreviated))
}

#Preview("Registrato") {
    LoggedRecapView(
        items: [
            LoggedRecapItem(
                id: UUID(),
                name: "Soffio alla granella di pistacchio",
                meal: .dinner,
                day: .now,
                grams: 30,
                nutrients: Nutrients(kcal: 156, fat: 8, carbs: 17, protein: 2),
                provider: .yazio,
                nutritionEstimated: false
            )
        ],
        kcalLeftDays: KcalLeft.perDay(
            [KcalEntry(day: .now, kcal: 156)],
            target: 1296,
            calendar: .current
        ),
        onUndo: {},
        onAddMore: {},
        onDone: {}
    )
}
