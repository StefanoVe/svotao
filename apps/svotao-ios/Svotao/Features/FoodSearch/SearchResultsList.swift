import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

/// What the search list pushes when a row is tapped. The payload is a model or a product, so equality
/// and hashing use the stable id only (required by `navigationDestination(item:)`).
struct OpenRoute: Identifiable, Hashable {
    enum Payload {
        case food(Food)
        case remote(RemoteProduct)
    }

    let id: String
    let payload: Payload

    init(payload: Payload) {
        self.payload = payload
        switch payload {
        case .food(let food):
            id = "food:\(food.id.uuidString)"
        case .remote(let product):
            id = "remote:\(product.source.rawValue):\(product.barcode):\(product.sourceProductId ?? "")"
        }
    }

    static func == (lhs: OpenRoute, rhs: OpenRoute) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Renders a `MergedSearchState` (spec 002 T029, T030): the idle list of favourites and recents, one list of
/// results from every source, the empty state, and the offline and missing-source notes.
struct SearchResultsList: View {
    let state: MergedSearchState
    /// The merged search that produced `state`. Used for `loadMore()` and `markInteracted()`.
    let search: MergedSearch?
    let day: Date
    let slot: MealSlot
    var onManual: () -> Void
    var onRecipes: () -> Void
    var onBarcode: () -> Void
    var onLabel: () -> Void
    var onLogged: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.appDependencies) private var deps
    @State private var opened: OpenRoute?
    @State private var loadingYazioId: String?
    @State private var feedback: InlineFeedback?

    var body: some View {
        Group {
            if state.phase == .empty {
                emptyView
            } else {
                list
            }
        }
        .navigationDestination(item: $opened) { route in
            switch route.payload {
            case .food(let food):
                LogFoodScreen(subject: .food(food), day: day, slot: slot, origin: .search, onLogged: onLogged)
            case .remote(let product):
                LogFoodScreen(subject: .remote(product), day: day, slot: slot, origin: .search, onLogged: onLogged)
            }
        }
        .inlineFeedback($feedback)
    }

    // MARK: - List

    private var list: some View {
        List {
            if state.note == .offline {
                Section {
                    Label("Offline: solo alimenti salvati", systemImage: "wifi.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                if state.phase == .idle && state.rows.isEmpty {
                    Text("Nessun alimento salvato ancora.")
                        .foregroundStyle(.secondary)
                }
                ForEach(state.rows) { row in
                    rowButton(row)
                }
                if !state.pending.isEmpty || state.isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            } header: {
                if state.phase == .idle {
                    Text("Recenti")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }

            if state.note == .sourcesMissing {
                Section {
                    Label("Alcuni risultati online non sono disponibili", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(DiaryHeaderBackground())
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { _ in
            search?.markInteracted()
        })
    }

    private func rowButton(_ row: SearchCandidate) -> some View {
        Button {
            open(row)
        } label: {
            SearchRow(candidate: row, isLoading: loadingYazioId == row.id)
        }
        .buttonStyle(.plain)
        .disabled(loadingYazioId != nil)
        .onAppear {
            if state.canLoadMore, row.id == state.rows.last?.id {
                search?.loadMore()
            }
        }
    }

    // MARK: - Empty state

    private var emptyView: some View {
        ContentUnavailableView {
            Label("Nessun risultato", systemImage: "magnifyingglass")
        } description: {
            VStack(spacing: 6) {
                if state.note == .offline {
                    Label("Offline: solo alimenti salvati", systemImage: "wifi.slash")
                }
                if state.note == .sourcesMissing {
                    Label("Alcuni risultati online non sono disponibili", systemImage: "exclamationmark.triangle")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        } actions: {
            VStack(spacing: 10) {
                Button(action: onManual) {
                    Label(SvotaoAction.manualEntry)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button(action: onRecipes) {
                    Label(SvotaoAction.recipes)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(action: onBarcode) {
                    Label(SvotaoAction.scanBarcode)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(action: onLabel) {
                    Label(SvotaoAction.scanLabel)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .frame(maxWidth: 320)
        }
        .background(DiaryHeaderBackground())
    }

    // MARK: - Opening rows

    private func open(_ row: SearchCandidate) {
        search?.markInteracted()
        switch row.provider {
        case .library:
            guard let uuid = UUID(uuidString: row.productId), let food = libraryFood(id: uuid) else {
                feedback = InlineFeedback(message: String(localized: "Alimento non trovato nella libreria."))
                return
            }
            opened = OpenRoute(payload: .food(food))
        case .openFoodFacts:
            opened = OpenRoute(payload: .remote(offProduct(from: row)))
        case .yazio:
            loadYazio(row)
        }
    }

    private func libraryFood(id: UUID) -> Food? {
        var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? modelContext.fetch(descriptor).first
    }

    /// Open Food Facts rows are opened from the candidate, without a second request. Quantity and serving
    /// size text are not in the candidate, so they stay empty.
    private func offProduct(from row: SearchCandidate) -> RemoteProduct {
        RemoteProduct(
            barcode: row.barcode ?? row.productId,
            name: row.name,
            brand: row.brand,
            quantity: nil,
            servingSize: nil,
            servingGrams: row.servings.first?.grams,
            basis: row.basis,
            nutrients: row.nutrients,
            missingFields: row.missingFields,
            source: .openFoodFacts,
            secondarySource: nil,
            sourceProductId: row.productId,
            servings: row.servings,
            conflicts: [],
            categoryKey: row.categoryKey)
    }

    /// YAZIO rows need the full detail (eans, servings, all nutrients) before the logging screen opens.
    private func loadYazio(_ row: SearchCandidate) {
        guard loadingYazioId == nil else { return }
        loadingYazioId = row.id
        Task {
            defer { loadingYazioId = nil }
            do throws(LookupError) {
                let product = try await deps.yazio.product(id: row.productId)
                opened = OpenRoute(payload: .remote(product))
            } catch {
                feedback = InlineFeedback(message: error.userMessage)
            }
        }
    }
}

// MARK: - Row

private struct SearchRow: View {
    let candidate: SearchCandidate
    let isLoading: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            FoodCategoryIconView(name: candidate.categoryKey ?? FoodCategoryIcon.fallback)
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    sourceTag
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isLoading {
                ProgressView()
            } else {
                kcalBlock
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var brand: String? {
        candidate.brand.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The default serving (first one with a positive amount). When present, kcal and the unit refer to it.
    private var serving: Serving? {
        candidate.servings.first(where: { $0.grams > 0 })
    }

    private var measure: String {
        candidate.basis == .per100ml ? "ml" : "g"
    }

    private var unit: String {
        guard let serving else { return "100 \(measure)" }
        let whole = String(Int(serving.grams.rounded()))
        if serving.label.contains(whole) { return serving.label }
        let amount = serving.grams.formatted(.number.precision(.fractionLength(0...1)))
        return "\(serving.label) (\(amount) \(measure))"
    }

    private var subtitle: String {
        [brand, unit].compactMap { $0 }.joined(separator: " · ")
    }

    private var kcalNumber: String {
        let kcal = if let serving {
            candidate.nutrients.kcal * serving.grams / 100
        } else {
            candidate.nutrients.kcal
        }
        return kcal.formatted(.number.precision(.fractionLength(0)))
    }

    private var kcalBlock: some View {
        HStack(spacing: 8) {
            if !candidate.isComplete {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color("Warning"))
                    .accessibilityLabel("Valori da completare")
            }
            // Missing required values are stored as 0, so the kcal is shown as a dash instead.
            VStack(alignment: .trailing, spacing: 0) {
                Text(candidate.isComplete ? kcalNumber : "—")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                Text("kcal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Source tag shown next to the unit for non-library providers only.
    @ViewBuilder private var sourceTag: some View {
        switch candidate.provider {
        case .library:
            EmptyView()
        case .openFoodFacts:
            tagText("OFF")
        case .yazio:
            tagText("YAZIO")
        }
    }

    private func tagText(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: Capsule())
            .accessibilityHidden(true)
    }

    /// One VoiceOver label for the whole row, including the source and the missing-values state.
    private var accessibilityText: String {
        var parts: [String] = [candidate.name]
        if let brand { parts.append(brand) }
        parts.append(candidate.isComplete ? "\(kcalNumber) kcal" : "Valori da completare")
        parts.append(unit)
        switch candidate.provider {
        case .library: parts.append("Salvato")
        case .openFoodFacts: parts.append("Open Food Facts")
        case .yazio: parts.append("YAZIO, fonte non ufficiale")
        }
        return parts.joined(separator: ", ")
    }
}
