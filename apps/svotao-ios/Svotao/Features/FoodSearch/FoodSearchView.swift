import FoodLookup
import NutritionCore
import SwiftData
import SwiftUI

/// Food search (T048). Local results update as the user types, favourites and recents first.
/// Open Food Facts is queried only on explicit submit ("Cerca online"), with paging and library duplicates removed.
struct FoodSearchView: View {
    let day: Date
    let slot: MealSlot
    var onDone: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.appDependencies) private var dependencies
    @State private var query = ""
    @State private var local: [Food] = []
    @State private var remote: [RemoteProduct] = []
    @State private var remotePage = 0
    @State private var remotePageCount = 0
    @State private var remoteBusy = false
    @State private var remoteError: String?

    var body: some View {
        List {
            localSection
            if !trimmedQuery.isEmpty {
                onlineSection
            }
        }
        .navigationTitle("Cerca alimento")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Nome o marca")
        .onSubmit(of: .search) { startOnlineSearch() }
        .onAppear(perform: refreshLocal)
        .onChange(of: query) {
            refreshLocal()
            remote = []
            remotePage = 0
            remotePageCount = 0
            remoteError = nil
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    // MARK: - Library

    private var localSection: some View {
        Section {
            ForEach(local) { food in
                NavigationLink {
                    LogFoodView(food: food, day: day, slot: slot, origin: .search, onDone: onDone)
                } label: {
                    FoodRow(food: food)
                }
            }
            if local.isEmpty {
                Text(trimmedQuery.isEmpty
                     ? "Nessun alimento salvato ancora."
                     : "Nessun alimento nella libreria corrisponde.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(trimmedQuery.isEmpty ? "Preferiti e recenti" : "Nella tua libreria")
        }
    }

    private func refreshLocal() {
        local = (try? FoodRepository(context: context).search(trimmedQuery)) ?? []
    }

    // MARK: - Online

    private var onlineSection: some View {
        Section {
            if !dependencies.connectivity.isOnline {
                Label("Sei offline: la ricerca online non è disponibile.", systemImage: "wifi.slash")
                    .foregroundStyle(.secondary)
            }
            Button {
                startOnlineSearch()
            } label: {
                Label("Cerca online", systemImage: "globe")
            }
            .disabled(remoteBusy)

            if remoteBusy && remote.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            }
            if let remoteError {
                Label(remoteError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            ForEach(Array(remote.enumerated()), id: \.offset) { _, product in
                NavigationLink {
                    RemoteProductView(product: product, day: day, slot: slot, origin: .search, onDone: onDone)
                } label: {
                    RemoteRow(product: product)
                }
            }
            if remotePage > 0 && remotePage < remotePageCount {
                Button {
                    runOnlineSearch(page: remotePage + 1)
                } label: {
                    Label("Carica altri", systemImage: "arrow.down.circle")
                }
                .disabled(remoteBusy)
            }
        } header: {
            Text("Open Food Facts")
        } footer: {
            if !remote.isEmpty {
                Text("Dati prodotto: Open Food Facts, ODbL")
            }
        }
    }

    private func startOnlineSearch() {
        guard !trimmedQuery.isEmpty, !remoteBusy else { return }
        runOnlineSearch(page: 1)
    }

    private func runOnlineSearch(page: Int) {
        let text = trimmedQuery
        Task {
            remoteBusy = true
            remoteError = nil
            defer { remoteBusy = false }
            let outcome = await dependencies.search(text: text, page: page)
            // The user changed the query while the request was running: these results no longer apply.
            guard text == trimmedQuery else { return }
            switch outcome {
            case .page(let result):
                let known = remote.map(\.barcode)
                let fresh = result.items.filter { product in
                    !known.contains(product.barcode) && !inLibrary(barcode: product.barcode)
                }
                remote = (page == 1 ? [] : remote) + fresh
                remotePage = result.page
                remotePageCount = result.pageCount
            case .offline:
                remoteError = String(localized: "Sei offline. Puoi cercare solo tra gli alimenti salvati o inserire il prodotto a mano.")
            case .failed(let error):
                remoteError = error.userMessage
            }
        }
    }

    private func inLibrary(barcode: String) -> Bool {
        guard !barcode.isEmpty else { return false }
        return (try? FoodRepository(context: context).food(barcode: barcode)) != nil
    }
}

private struct FoodRow: View {
    let food: Food

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(food.name)
                if food.isFavorite {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                        .accessibilityLabel("Preferito")
                }
            }
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var detail: String {
        let unit = food.basis == .per100ml ? "100 ml" : "100 g"
        let kcal = food.nutrients.kcal.formatted(.number.precision(.fractionLength(0)))
        let brand = food.brand.map { " · \($0)" } ?? ""
        return "\(kcal) kcal per \(unit)\(brand)"
    }
}

private struct RemoteRow: View {
    let product: RemoteProduct

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(product.name)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var detail: String {
        let unit = product.basis == .per100ml ? "100 ml" : "100 g"
        let brand = product.brand.map { " · \($0)" } ?? ""
        guard !product.missingFields.contains(.kcal) else {
            return "Valori incompleti\(brand)"
        }
        let kcal = product.nutrients.kcal.formatted(.number.precision(.fractionLength(0)))
        return "\(kcal) kcal per \(unit)\(brand)"
    }
}
