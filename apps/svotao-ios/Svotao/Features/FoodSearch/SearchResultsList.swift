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
            Button(action: onManual) {
                Label(SvotaoAction.manualEntry)
            }
            .buttonStyle(.borderedProminent)
            Button(action: onRecipes) {
                Label(SvotaoAction.recipes)
            }
            .buttonStyle(.bordered)
            Button(action: onBarcode) {
                Label(SvotaoAction.scanBarcode)
            }
            .buttonStyle(.bordered)
            Button(action: onLabel) {
                Label(SvotaoAction.scanLabel)
            }
            .buttonStyle(.bordered)
        }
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
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isLoading {
                ProgressView()
            } else {
                markers
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let brand = candidate.brand.flatMap { $0.isEmpty ? nil : $0 }
        let unit = candidate.basis == .per100ml ? "100 ml" : "100 g"
        // Missing required values are stored as 0, so the kcal is shown as a dash instead.
        let kcal = candidate.isComplete
            ? "\(candidate.nutrients.kcal.formatted(.number.precision(.fractionLength(0)))) kcal"
            : "— kcal"
        return [brand, kcal, unit].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private var markers: some View {
        HStack(spacing: 8) {
            if !candidate.isComplete {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Color("Warning"))
                    .accessibilityLabel("Valori da completare")
            }
            switch candidate.provider {
            case .library:
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Salvato")
            case .openFoodFacts:
                Text("OFF")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                    .accessibilityLabel("Open Food Facts")
            case .yazio:
                Text("YAZIO")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("YAZIO, fonte non ufficiale")
            }
        }
    }
}
