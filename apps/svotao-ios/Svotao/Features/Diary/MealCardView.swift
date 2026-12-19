import NutritionCore
import SwiftUI

struct MealCardView: View {
    let summary: MealCardSummary
    let dayKcal: Int
    let isExpanded: Bool
    let onToggle: () -> Void
    let onAdd: () -> Void
    let onCopy: () -> Void

    private var slotName: String { summary.slot.localizedName }
    private var slotID: String { summary.slot.rawValue }
    private var hasEntries: Bool { summary.entryCount > 0 }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    toggleButton
                    VStack(alignment: .leading, spacing: 4) {
                        addButton
                        copyMenu
                    }
                }
            } else {
                HStack(spacing: 4) {
                    toggleButton
                    addButton
                }
            }
        }
        .buttonStyle(.borderless)
        .contextMenu {
            Button(action: onCopy) {
                Label(SvotaoAction.copyFromDay)
            }
        }
    }

    private var toggleButton: some View {
        Button(action: onToggle) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            gauge
                            nameBlock
                            Spacer(minLength: 0)
                            chevron
                        }
                        FoodThumbnailStack(
                            thumbnails: summary.thumbnails,
                            overflowCount: summary.overflowCount)
                    }
                } else {
                    HStack(spacing: 10) {
                        gauge
                        nameBlock
                        Spacer(minLength: 0)
                        FoodThumbnailStack(
                            thumbnails: summary.thumbnails,
                            overflowCount: summary.overflowCount)
                        chevron
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headerLabel)
            .accessibilityValue(headerValue)
            .accessibilityHint(headerHint)
        }
        .accessibilityIdentifier("diary.meal.\(slotID)")
    }

    private var gauge: some View {
        GaugeRing(
            progress: dayKcal > 0 ? Double(summary.kcal) / Double(dayKcal) : 0,
            color: summary.slot.tint,
            lineWidth: 5
        ) {
            GaugeIcon(
                systemName: summary.slot.iconName,
                foreground: summary.slot.tint,
                background: Color(.tertiarySystemFill),
                size: 20)
        }
        .frame(width: 44, height: 44)
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(slotName)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Color.primary)
            Text("\(summary.kcal, format: .number) kcal")
                .font(.subheadline)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundStyle(Color.secondary)
        }
    }

    @ViewBuilder
    private var chevron: some View {
        if hasEntries {
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.secondary)
                .accessibilityHidden(true)
        }
    }

    private var headerLabel: String {
        String(localized: "\(slotName), \(summary.kcal) kcal, \(summary.distinctFoodCount) alimenti")
    }

    private var headerValue: String {
        guard hasEntries else { return "" }
        return isExpanded ? String(localized: "espanso") : String(localized: "compresso")
    }

    private var headerHint: String {
        hasEntries
            ? String(localized: "Mostra o nasconde le voci")
            : String(localized: "Aggiunge un alimento a questo pasto")
    }

    private var copyMenu: some View {
        Menu {
            Button(action: onCopy) {
                Label(SvotaoAction.copyFromDay)
            }
        } label: {
            Label(SvotaoAction.more)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .labelStyle(AdaptiveLabelStyle())
        .accessibilityIdentifier("diary.meal.\(slotID).menu")
    }

    private var addButton: some View {
        Button(action: onAdd) {
            Label(String(localized: "Aggiungi a \(slotName)"), systemImage: "plus")
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .labelStyle(AdaptiveLabelStyle())
        .accessibilityShowsLargeContentViewer()
        .accessibilityIdentifier("diary.addMeal.\(slotID)")
    }
}

private struct MealCardPreviewList: View {
    let items: [MealItemInput]
    @State private var isExpanded: Bool

    init(items: [MealItemInput], startsExpanded: Bool) {
        self.items = items
        _isExpanded = State(initialValue: startsExpanded)
    }

    private var summary: MealCardSummary {
        MealCardSummary.make(slot: .lunch, items: items, locale: Locale(identifier: "it_IT"))
    }

    var body: some View {
        List {
            Section {
                MealCardView(
                    summary: summary,
                    dayKcal: 2000,
                    isExpanded: isExpanded,
                    onToggle: { isExpanded.toggle() },
                    onAdd: {},
                    onCopy: {})
                if isExpanded {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Text(item.name)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

private func previewItems(entries: Int, foods: Int) -> [MealItemInput] {
    let names = ["Yogurt greco", "Riso basmati", "Pollo", "Mela", "Pane integrale", "Uova", "Salmone", "Avocado"]
    return (0..<entries).map { index in
        let food = index % foods
        return MealItemInput(
            identity: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", food + 1))!,
            name: names[food % names.count],
            kcal: 80 + Double(food) * 10,
            loggedAt: Date(timeIntervalSince1970: TimeInterval(index) * 60),
            categoryKey: FoodCategoryIcon.fallback)
    }
}

#Preview("Meal card: empty") {
    MealCardPreviewList(items: [], startsExpanded: false)
}

#Preview("Meal card: 2 foods, collapsed") {
    MealCardPreviewList(items: previewItems(entries: 2, foods: 2), startsExpanded: false)
}

#Preview("Meal card: 2 foods, expanded") {
    MealCardPreviewList(items: previewItems(entries: 2, foods: 2), startsExpanded: true)
}

#Preview("Meal card: 30 entries, collapsed") {
    MealCardPreviewList(items: previewItems(entries: 30, foods: 8), startsExpanded: false)
}

#Preview("Meal card: 30 entries, expanded") {
    MealCardPreviewList(items: previewItems(entries: 30, foods: 8), startsExpanded: true)
}
