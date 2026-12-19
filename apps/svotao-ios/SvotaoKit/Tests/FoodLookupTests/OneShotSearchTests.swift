import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

final class CountingProvider: SearchProvider, @unchecked Sendable {
    let id: ProviderID
    let debounce: Duration = .zero
    let items: [SearchCandidate]
    let budget: Bool
    let delay: Duration
    private let lock = NSLock()
    private var calls = 0

    init(id: ProviderID, items: [SearchCandidate] = [], budget: Bool = true, delay: Duration = .zero) {
        self.id = id
        self.items = items
        self.budget = budget
        self.delay = delay
    }

    var callCount: Int { lock.withLock { calls } }

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        lock.withLock { calls += 1 }
        if delay > .zero {
            try? await Task.sleep(for: delay)
        }
        return SearchPage(items: items)
    }

    func hasBudget() async -> Bool { budget }
}

func usableCandidate(
    _ provider: ProviderID, _ name: String, id: String = UUID().uuidString, kcal: Double = 250,
    missing: Set<NutrientKey> = []
) -> SearchCandidate {
    SearchCandidate(
        provider: provider, name: name, productId: id, basis: .per100g,
        nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 30, protein: 8),
        missingFields: missing)
}

@Suite struct OneShotSearchTests {
    private let clock = ContinuousClock()

    private func search(
        _ providers: [CountingProvider], query: String, stages: [Set<ProviderID>],
        disabled: Set<ProviderID> = [], timeout: Duration = .seconds(5),
        decisive: @escaping @Sendable ([SearchCandidate]) -> Bool = { _ in false }
    ) async -> OneShotResult {
        let search = OneShotSearch(
            providers: providers, disabled: disabled, timeout: timeout, clock: clock)
        return await search.search(query, stages: stages, isDecisive: decisive)
    }

    @Test func outcomesArePerSourceResultsOrEmpty() async {
        let library = CountingProvider(id: .library, items: [usableCandidate(.library, "Mela")])
        let off = CountingProvider(id: .openFoodFacts)
        let result = await search(
            [library, off], query: "mela", stages: [[.library, .openFoodFacts]])
        #expect(result.outcomes[.library] == .answered(count: 1))
        #expect(result.outcomes[.openFoodFacts] == .answered(count: 0))
        #expect(result.rows.map(\.name) == ["Mela"])
    }

    @Test func providerWithoutBudgetIsNoBudgetAndNotCalled() async {
        let off = CountingProvider(id: .openFoodFacts, items: [usableCandidate(.openFoodFacts, "Mela")], budget: false)
        let result = await search([off], query: "mela", stages: [[.openFoodFacts]])
        #expect(result.outcomes[.openFoodFacts] == .noBudget)
        #expect(off.callCount == 0)
        #expect(result.rows.isEmpty)
    }

    @Test func timeoutCountsAsFailed() async {
        let slow = CountingProvider(id: .openFoodFacts, delay: .seconds(2))
        let result = await search(
            [slow], query: "mela", stages: [[.openFoodFacts]], timeout: .milliseconds(50))
        #expect(result.outcomes[.openFoodFacts] == .failed(.timeout))
    }

    @Test func unusableRowsAreDroppedAndDoNotCountAsResults() async {
        let noKcal = usableCandidate(.openFoodFacts, "Mela senza energia", kcal: 0)
        let missingFat = usableCandidate(.openFoodFacts, "Mela incompleta", missing: [.fat])
        let off = CountingProvider(id: .openFoodFacts, items: [noKcal, missingFat])
        let result = await search([off], query: "mela", stages: [[.openFoodFacts]])
        #expect(result.outcomes[.openFoodFacts] == .answered(count: 0))
        #expect(result.rows.isEmpty)
    }

    @Test func waterWithZeroKcalIsUsable() async {
        let water = usableCandidate(.library, "Acqua naturale", kcal: 0)
        let library = CountingProvider(id: .library, items: [water])
        let result = await search([library], query: "acqua", stages: [[.library]])
        #expect(result.outcomes[.library] == .answered(count: 1))
    }

    @Test func rowsMatchMergedSearchRankingAndDeduplication() async {
        let saved = usableCandidate(.library, "Yogurt greco", id: "saved", kcal: 60)
        let sameOnline = usableCandidate(.openFoodFacts, "Yogurt greco", id: "off-same", kcal: 60)
        let otherOnline = usableCandidate(.openFoodFacts, "Yogurt greco 0%", id: "off-other", kcal: 45)
        let library = CountingProvider(id: .library, items: [saved])
        let off = CountingProvider(id: .openFoodFacts, items: [sameOnline, otherOnline])
        let result = await search(
            [library, off], query: "yogurt greco", stages: [[.library], [.openFoodFacts]])
        let expected = SearchRanking.merge(
            library: [saved], online: [sameOnline, otherOnline], query: "yogurt greco").rows
        #expect(result.rows.map(\.id) == expected.map(\.id))
    }

    @Test func yazioIsSkippedWhenDisabled() async {
        let library = CountingProvider(id: .library, items: [usableCandidate(.library, "Mela")])
        let yazio = CountingProvider(id: .yazio, items: [usableCandidate(.yazio, "Mela")])
        let off = CountingProvider(id: .openFoodFacts)
        let result = await search(
            [library, yazio, off], query: "mela", stages: [[.library, .yazio], [.openFoodFacts]],
            disabled: [.yazio])
        #expect(yazio.callCount == 0)
        #expect(result.outcomes[.yazio] == nil)
        #expect(result.outcomes[.library] == .answered(count: 1))
        #expect(off.callCount == 1)
    }

    @Test func decisiveLibraryHitSkipsOpenFoodFacts() async {
        let library = CountingProvider(id: .library, items: [usableCandidate(.library, "Mela")])
        let off = CountingProvider(id: .openFoodFacts, items: [usableCandidate(.openFoodFacts, "Mela rossa")])
        let result = await search(
            [library, off], query: "mela", stages: [[.library], [.openFoodFacts]],
            decisive: { rows in rows.first?.provider == .library })
        #expect(off.callCount == 0)
        #expect(result.outcomes[.openFoodFacts] == nil)
    }

    @Test func yazioCandidatesAreReplacedByTheirDetail() async {
        let listed = usableCandidate(.yazio, "Soffio", id: "abc", kcal: 500)
        let yazio = CountingProvider(id: .yazio, items: [listed])
        let detailed = usableCandidate(.yazio, "Soffio", id: "abc", kcal: 520)
        let oneShot = OneShotSearch(
            providers: [yazio], disabled: [], timeout: .seconds(5), clock: clock,
            detail: { candidate in candidate.id == listed.id ? detailed : nil })
        let result = await oneShot.search("soffio", stages: [[.yazio]], isDecisive: { _ in false })
        #expect(result.rows.map(\.nutrients.kcal) == [520])
    }
}
