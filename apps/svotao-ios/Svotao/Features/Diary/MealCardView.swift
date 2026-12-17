import NutritionCore
import SwiftUI

/// The header row of one meal card (T039; research R8; FR-014–FR-016, FR-019, FR-030, FR-031).
///
/// The caller uses it as the first row of the meal's `Section`. When `isExpanded`, the caller shows the
/// entry rows after it. The header has three separate hit targets, each at least 44 × 44 pt:
/// 1. the toggle (name, kcal, thumbnail stack, chevron). With entries it expands or collapses. With none
///    it opens the add sheet (FR-016), so an empty meal has no chevron;
/// 2. a menu with "Copia da un altro giorno";
/// 3. the "+" that adds a food to this meal (`diary.addMeal.<slot>`, presents `AddFoodSheet(day:slot:)`).
/// The same copy action is also in a context menu on the header (FR-019).
///
/// The view holds no state. The caller owns `isExpanded` and the sheets, and animates the toggle.
struct MealCardView: View {
    let summary: MealCardSummary
    /// The day's eaten kcal across all meal slots; the gauge shows this meal's share of it.
    let dayKcal: Int
    let isExpanded: Bool
    /// Called on every tap of the toggle, including an empty meal. The caller decides what that does.
    let onToggle: () -> Void
    /// Presents `AddFoodSheet(day:slot:)` for this meal.
    let onAdd: () -> Void
    /// Presents `CopyMealView(day:slot:)` for this meal.
    let onCopy: () -> Void

    private var slotName: String { summary.slot.localizedName }
    private var slotID: String { summary.slot.rawValue }
    private var hasEntries: Bool { summary.entryCount > 0 }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // H5: at accessibility sizes the toggle takes the full width, and the "+" and the menu sit below it,
                // each with the full row width, so their titles wrap only between words.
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

    // MARK: Toggle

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
            // The button style would tint the label with the accent colour, and hierarchical styles such as
            // `.primary` resolve against that tint. So the name and kcal use the concrete colours (H3); only the
            // menu and the "+" keep the accent.
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(headerLabel)
            .accessibilityValue(headerValue)
            .accessibilityHint(headerHint)
        }
        .accessibilityIdentifier("diary.meal.\(slotID)")
    }

    /// This meal's share of the day's kcal, drawn as a ring around the slot icon.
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

    /// "{pasto}, {kcal} kcal, {n} alimenti": `n` is the distinct food count, with plural variants.
    private var headerLabel: String {
        String(localized: "\(slotName), \(summary.kcal) kcal, \(summary.distinctFoodCount) alimenti")
    }

    /// "espanso" or "compresso", only when there are entries.
    private var headerValue: String {
        guard hasEntries else { return "" }
        return isExpanded ? String(localized: "espanso") : String(localized: "compresso")
    }

    private var headerHint: String {
        hasEntries
            ? String(localized: "Mostra o nasconde le voci")
            : String(localized: "Aggiunge un alimento a questo pasto")
    }

    // MARK: Menu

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

    // MARK: Quick add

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

// MARK: - Previews

/// Preview host: a `List` section with the header, and the entry rows when expanded. The real
/// entry rows are `EntryRow`; plain text stands in for them here.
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

/// Preview-only entries: `entries` rows spread over `foods` distinct foods, with stable identities.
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
