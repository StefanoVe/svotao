import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

/// The single add-food screen (spec 002 T028, contracts/ui-flows.md "Add sheet: search"). One search field
/// over the library, Open Food Facts and YAZIO; the bottom bar holds the scan and describe actions.
struct AddFoodSheet: View {
    let day: Date
    /// Called after a food is logged from this sheet, before the sheet closes.
    var onLogged: (() -> Void)? = nil
    @State private var slot: MealSlot
    @State private var text = ""
    @State private var search: MergedSearch?
    @State private var route: Route?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appDependencies) private var deps

    /// Screens pushed from the bottom bar and the empty state.
    private enum Route: Identifiable, Hashable {
        case barcode, label, assistant, manual, recipes

        var id: Self { self }
    }

    /// `slot == nil` uses the meal for the current time.
    init(day: Date, slot: MealSlot? = nil, onLogged: (() -> Void)? = nil) {
        self.day = day
        self.onLogged = onLogged
        _slot = State(initialValue: slot ?? Self.mealForNow())
    }

    var body: some View {
        NavigationStack {
            SearchResultsList(
                state: search?.state ?? MergedSearchState(),
                search: search,
                day: day,
                slot: slot,
                onManual: { route = .manual },
                onRecipes: { route = .recipes },
                onBarcode: { route = .barcode },
                onLabel: { route = .label },
                onLogged: {
                    onLogged?()
                    dismiss()
                }
            )
            .searchable(text: $text, prompt: "Cerca alimenti")
            .searchToolbarBehavior(.minimize)
            .navigationTitle(slot.localizedName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SvotaoButton(.close, role: .close) { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { route = .manual } label: { Label(SvotaoAction.manualEntry) }
                        Button { route = .recipes } label: { Label(SvotaoAction.recipes) }
                    } label: {
                        Label(SvotaoAction.more)
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    mealMenu
                    SvotaoButton(.scanBarcode) { route = .barcode }
                    SvotaoButton(.scanLabel) { route = .label }
                    SvotaoButton(.describeMeal) { route = .assistant }
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
                DefaultToolbarItem(kind: .search, placement: .bottomBar)
            }
            .navigationDestination(item: $route) { route in
                switch route {
                case .barcode:
                    BarcodeScanView(day: day, slot: slot, onDone: { dismiss() })
                case .label:
                    LabelScanFlow(day: day, slot: slot, onDone: { dismiss() })
                case .assistant:
                    AssistantView(day: day, onDone: { dismiss() })
                case .manual:
                    FoodFormView(mode: .createAndLog(day: day, slot: slot), onDone: { dismiss() })
                case .recipes:
                    RecipeListView(day: day, slot: slot, onDone: { dismiss() })
                }
            }
            .task {
                let merged = deps.makeMergedSearch(context: modelContext)
                merged.update(query: text)
                search = merged
            }
            .onChange(of: text, initial: true) { _, newValue in
                search?.update(query: newValue)
            }
        }
    }

    /// The target meal, first in the bottom bar so it stays visible while search is active.
    private var mealMenu: some View {
        Menu {
            ForEach(MealSlot.allCases) { meal in
                Button(meal.localizedName) { slot = meal }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: slot.iconName)
                    .foregroundStyle(slot.tint)
                Text(slot.localizedName)
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
            }
        }
        .accessibilityLabel("Pasto: \(slot.localizedName)")
        .accessibilityIdentifier("addFood.meal")
    }

    /// Meal for a time of day: before 10:30 breakfast, before 15:00 lunch, before 18:30 snack, else dinner.
    static func mealForNow(_ now: Date = .now) -> MealSlot {
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        switch minute {
        case ..<630: return .breakfast
        case ..<900: return .lunch
        case ..<1110: return .snack
        default: return .dinner
        }
    }
}
