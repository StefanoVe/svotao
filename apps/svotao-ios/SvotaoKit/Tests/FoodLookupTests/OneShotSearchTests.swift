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

func usableCandidate(_ provider: ProviderID, _ name: String, id: String = UUID().uuidString, kcal: Double = 250, missing: Set<NutrientKey> = []
) -> SearchCandidate {
    SearchCandidate(provider: provider, name: name, productId: id, basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 30, protein: 8),
        missingFields: missing)
}

typealias OneShotCase = (id: ProviderID, query: String, items: [SearchCandidate], budget: Bool, delay: Duration, timeout: Duration,
    expectedOutcome: SourceOutcome, expectedRows: Int, expectedCalls: Int
)

@Suite struct OneShotSearchTests {
    static let outcomeCases: [Row<OneShotCase>] = [
        .init("library answers with its rows",
              (.library, "mela", [usableCandidate(.library, "Mela")], true, .zero, .seconds(5), .answered(count: 1), 1, 1)),
        .init("provider without budget is noBudget and not called",
              (.openFoodFacts, "mela", [usableCandidate(.openFoodFacts, "Mela")], false, .zero, .seconds(5), .noBudget, 0, 0)),
        .init("slow provider counts as failed after timeout", (.openFoodFacts, "mela", [], true, .seconds(2), .milliseconds(50), .failed(.timeout), 0, 1)),
        .init("unusable rows are dropped and do not count as results", (.openFoodFacts, "mela",
               [usableCandidate(.openFoodFacts, "Mela senza energia", kcal: 0), usableCandidate(.openFoodFacts, "Mela incompleta", missing: [.fat])],
               true, .zero, .seconds(5), .answered(count: 0), 0, 1)),
        .init("water with zero kcal is usable",
              (.library, "acqua", [usableCandidate(.library, "Acqua naturale", kcal: 0)], true, .zero, .seconds(5), .answered(count: 1), 1, 1)),
    ]

    private let clock = ContinuousClock()

    private func search(_ providers: [CountingProvider], query: String, stages: [Set<ProviderID>],
        disabled: Set<ProviderID> = [], timeout: Duration = .seconds(5),
        decisive: @escaping @Sendable ([SearchCandidate]) -> Bool = { _ in false }
    ) async -> OneShotResult {
        let search = OneShotSearch(providers: providers, disabled: disabled, timeout: timeout, clock: clock)
        return await search.search(query, stages: stages, isDecisive: decisive)
    }

    @Test(arguments: outcomeCases)
    func providerOutcomes(_ testCase: Row<OneShotCase>) async {
        let provider = CountingProvider(id: testCase.value.id, items: testCase.value.items, budget: testCase.value.budget, delay: testCase.value.delay)
        let result = await search([provider], query: testCase.value.query, stages: [[testCase.value.id]], timeout: testCase.value.timeout)
        #expect(result.outcomes[testCase.value.id] == testCase.value.expectedOutcome)
        #expect(result.rows.count == testCase.value.expectedRows)
        #expect(provider.callCount == testCase.value.expectedCalls)
    }

    @Test func rowsMatchMergedSearchRankingAndDeduplication() async {
        let saved = usableCandidate(.library, "Yogurt greco", id: "saved", kcal: 60)
        let sameOnline = usableCandidate(.openFoodFacts, "Yogurt greco", id: "off-same", kcal: 60)
        let otherOnline = usableCandidate(.openFoodFacts, "Yogurt greco 0%", id: "off-other", kcal: 45)
        let library = CountingProvider(id: .library, items: [saved])
        let off = CountingProvider(id: .openFoodFacts, items: [sameOnline, otherOnline])
        let result = await search([library, off], query: "yogurt greco", stages: [[.library], [.openFoodFacts]])
        let expected = SearchRanking.merge(library: [saved], online: [sameOnline, otherOnline], query: "yogurt greco").rows
        #expect(result.rows.map(\.id) == expected.map(\.id))
    }

    @Test func yazioIsSkippedWhenDisabled() async {
        let library = CountingProvider(id: .library, items: [usableCandidate(.library, "Mela")])
        let yazio = CountingProvider(id: .yazio, items: [usableCandidate(.yazio, "Mela")])
        let off = CountingProvider(id: .openFoodFacts)
        let result = await search([library, yazio, off], query: "mela", stages: [[.library, .yazio], [.openFoodFacts]], disabled: [.yazio])
        #expect(yazio.callCount == 0)
        #expect(result.outcomes[.yazio] == nil)
        #expect(result.outcomes[.library] == .answered(count: 1))
        #expect(off.callCount == 1)
    }

    @Test func decisiveLibraryHitSkipsOpenFoodFacts() async {
        let library = CountingProvider(id: .library, items: [usableCandidate(.library, "Mela")])
        let off = CountingProvider(id: .openFoodFacts, items: [usableCandidate(.openFoodFacts, "Mela rossa")])
        let result = await search([library, off], query: "mela", stages: [[.library], [.openFoodFacts]], decisive: { rows in rows.first?.provider == .library })
        #expect(off.callCount == 0)
        #expect(result.outcomes[.openFoodFacts] == nil)
    }

    @Test func yazioCandidatesAreReplacedByTheirDetail() async {
        let listed = usableCandidate(.yazio, "Soffio", id: "abc", kcal: 500)
        let yazio = CountingProvider(id: .yazio, items: [listed])
        let detailed = usableCandidate(.yazio, "Soffio", id: "abc", kcal: 520)
        let oneShot = OneShotSearch(providers: [yazio], disabled: [], timeout: .seconds(5), clock: clock,
            detail: { candidate in candidate.id == listed.id ? detailed : nil })
        let result = await oneShot.search("soffio", stages: [[.yazio]], isDecisive: { _ in false })
        #expect(result.rows.map(\.nutrients.kcal) == [520])
    }
}
