import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

final class TestClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol, Hashable {
        var offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private struct Sleeper {
        let id: UUID
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [Sleeper] = []
    private var cancelledIDs: Set<UUID> = []

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                enum Action { case resume, fail, park }
                let action: Action = lock.withLock {
                    if cancelledIDs.remove(id) != nil { return .fail }
                    if deadline <= current { return .resume }
                    sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    return .park
                }
                switch action {
                case .resume: continuation.resume()
                case .fail: continuation.resume(throwing: CancellationError())
                case .park: break
                }
            }
        } onCancel: {
            let sleeper: Sleeper? = lock.withLock {
                if let index = sleepers.firstIndex(where: { $0.id == id }) { return sleepers.remove(at: index) }
                cancelledIDs.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    func advance(by duration: Duration) async {
        await settle()
        let due: [Sleeper] = lock.withLock {
            current = current.advanced(by: duration)
            let ready = sleepers.filter { $0.deadline <= current }
            sleepers.removeAll { $0.deadline <= current }
            return ready
        }
        for sleeper in due { sleeper.continuation.resume() }
        await settle()
    }

    private func settle() async {
        for _ in 0..<30 {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(2))
        }
    }
}

actor StubProvider: SearchProvider {
    nonisolated let id: ProviderID
    nonisolated let debounce: Duration
    nonisolated let timeout: Duration
    nonisolated let minimumCharacters: Int

    private let clock: TestClock
    private let latency: Duration
    private let ignoresCancellation: Bool
    private let pages: [String: SearchPage]
    private let failure: LookupError?
    private var budget = true
    private(set) var calls: [String] = []

    init(id: ProviderID, debounce: Duration, clock: TestClock, timeout: Duration = .seconds(5), minimumCharacters: Int = 2,
        latency: Duration = .zero, ignoresCancellation: Bool = false, pages: [String: SearchPage] = [:],
        failure: LookupError? = nil
    ) {
        self.id = id
        self.debounce = debounce
        self.timeout = timeout
        self.minimumCharacters = minimumCharacters
        self.clock = clock
        self.latency = latency
        self.ignoresCancellation = ignoresCancellation
        self.pages = pages
        self.failure = failure
    }

    func hasBudget() async -> Bool { budget }

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        calls.append("\(query)#\(page)")
        if latency > .zero && ignoresCancellation {
            await Task { [clock, latency] in _ = try? await clock.sleep(for: latency) }.value
        } else if latency > .zero {
            do { try await clock.sleep(for: latency) } catch { throw .offline }
        }
        if let failure { throw failure }
        return pages["\(query)#\(page)"] ?? SearchPage(items: [], hasMore: false)
    }
}

func candidate(_ provider: ProviderID, _ name: String, kcal: Double = 500, brand: String? = nil, barcode: String? = nil,
    productId: String? = nil, complete: Bool = true, verified: Bool = false, score: Double = 0, basis: Basis = .per100g
) -> SearchCandidate {
    SearchCandidate(provider: provider, name: name, brand: brand, barcode: barcode,
        productId: productId ?? name.lowercased().replacingOccurrences(of: " ", with: "-"), basis: basis,
        nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 50, protein: 5), missingFields: complete ? [] : [.fat],
        rankScore: score, isVerified: verified)
}

private func page(_ items: [SearchCandidate], more: Bool = false) -> SearchPage {
    SearchPage(items: items, hasMore: more)
}

@MainActor
struct SearchRig {
    let clock: TestClock
    let search: MergedSearch

    init(_ clock: TestClock, _ providers: [any SearchProvider]) {
        self.clock = clock
        search = MergedSearch(providers: providers, clock: clock)
    }

    func type(_ query: String, advance: Duration? = nil) async {
        search.update(query: query)
        if let advance { await clock.advance(by: advance) }
    }

    var names: [String] { search.state.rows.map(\.name) }
}

typealias SearchIdentityCase = (left: SearchCandidate, right: SearchCandidate, isSameProduct: Bool)
typealias SurvivorCase = (candidates: [SearchCandidate], expected: [SearchCandidate])

@Suite("Search text folding and same-product rule")
struct SearchRuleTests {
    static let yazioLow = candidate(.yazio, "Riso", verified: false, score: 10)
    static let yazioHigh = candidate(.yazio, "Riso", verified: false, score: 90)
    static let yazioVerified = candidate(.yazio, "Riso", verified: true, score: 1)
    static let riceOpenFoodFacts = candidate(.openFoodFacts, "Riso", score: 0)

    static let identityCases: [Row<SearchIdentityCase>] = [
        .init("same barcode is same product whatever the name",
              (candidate(.library, "Yogurt greco 0%", barcode: "8000123"), candidate(.openFoodFacts, "Greek yogurt", kcal: 90, barcode: "8000123"), true)),
        .init("empty barcodes do not match each other",
              (candidate(.library, "Pane", kcal: 260, barcode: ""), candidate(.openFoodFacts, "Pane bianco", kcal: 300, barcode: ""), false)),
        .init("same folded name and kcal within 3 percent is same product whatever the brand",
              (candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero"), candidate(.yazio, "nutélla", kcal: 545, brand: "Nutella"), true)),
        .init("same name with kcal 4 percent apart is not same product",
              (candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero"), candidate(.yazio, "NUTELLA", kcal: 515, brand: ""), false)),
        .init("different basis is not same product",
              (candidate(.openFoodFacts, "Latte", kcal: 64, basis: .per100ml), candidate(.yazio, "Latte", kcal: 64, basis: .per100g), false)),
    ]

    static let survivorCases: [Row<SurvivorCase>] = [
        .init("verified yazio beats unverified yazio", ([yazioLow, yazioVerified], [yazioVerified])),
        .init("higher score beats lower among unverified yazio", ([yazioHigh, yazioLow], [yazioHigh])),
        .init("open food facts beats yazio", ([yazioVerified, riceOpenFoodFacts], [riceOpenFoodFacts])),
    ]

    @Test func foldLowercasesRemovesDiacriticsAndCollapsesWhitespace() {
        #expect(SearchText.fold("  Crème   BRÛLÉE \t ") == "creme brulee")
        #expect(SearchText.fold("") == "")
    }

    @Test(arguments: identityCases)
    func sameProductRule(_ testCase: Row<SearchIdentityCase>) {
        #expect(SearchRanking.isSameProduct(testCase.value.left, testCase.value.right) == testCase.value.isSameProduct)
    }

    @Test(arguments: survivorCases)
    func deduplicateKeepsTheSurvivor(_ testCase: Row<SurvivorCase>) {
        #expect(SearchRanking.deduplicate(testCase.value.candidates) == testCase.value.expected)
    }

    @Test func rankingOrdersExactThenPrefixThenContainsThenCompleteThenOFFThenScore() {
        let contains = candidate(.openFoodFacts, "Cous pasta", score: 99)
        let incompletePrefix = candidate(.openFoodFacts, "Pasta integrale", complete: false, score: 99)
        let prefixLow = candidate(.yazio, "Pastasciutta", score: 10)
        let prefixHigh = candidate(.yazio, "Pasta fresca", score: 50)
        let exact = candidate(.yazio, "Pasta", score: 1)
        let ranked = SearchRanking.rank([contains, incompletePrefix, prefixLow, prefixHigh, exact], query: "Pasta")
        #expect(ranked.map(\.name) == ["Pasta", "Pasta fresca", "Pastasciutta", "Pasta integrale", "Cous pasta"])
    }

    @Test func offBeforeYazioOnTiesInTheSameBand() {
        let yazio = candidate(.yazio, "Pasta fresca", score: 80)
        let off = candidate(.openFoodFacts, "Pasta fresca", score: 0)
        #expect(SearchRanking.rank([yazio, off], query: "pasta").map(\.provider) == [.openFoodFacts, .yazio])
    }
}

@Suite("Merged search", .serialized)
@MainActor
struct MergedSearchTests {
    @Test func typingWithinTheDebounceQueriesOnlyTheSettledQuery() async {
        let clock = TestClock()
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock)
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock)
        let rig = SearchRig(clock, [off, yazio])
        await rig.type("y", advance: .milliseconds(100))
        await rig.type("yo", advance: .milliseconds(100))
        await rig.type("yog", advance: .milliseconds(300))
        #expect(await yazio.calls == ["yog#1"])
        #expect(await off.calls.isEmpty)
        await clock.advance(by: .milliseconds(700))
        #expect(await off.calls == ["yog#1"])
        #expect(await yazio.calls == ["yog#1"])
    }

    @Test func slowAnswerForAnOlderQueryIsIgnored() async {
        let clock = TestClock()
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock, latency: .seconds(3), ignoresCancellation: true,
            pages: ["pa#1": page([candidate(.openFoodFacts, "Pane")]), "pasta#1": page([candidate(.openFoodFacts, "Pasta")])])
        let rig = SearchRig(clock, [off])
        await rig.type("pa", advance: .seconds(1))
        await rig.type("pasta", advance: .seconds(1))
        await clock.advance(by: .seconds(2))
        #expect(await off.calls.contains("pa#1"))
        #expect(!rig.names.contains("Pane"))
        #expect(rig.search.state.rows.isEmpty)
        #expect(rig.search.state.pending.contains(.openFoodFacts))
        await clock.advance(by: .seconds(1))
        #expect(rig.names == ["Pasta"])
        #expect(rig.search.state.pending.isEmpty)
    }

    @Test func libraryRowWithSameBarcodeWinsAndKeepsNewerValuesHint() async {
        let clock = TestClock()
        let library = StubProvider(id: .library, debounce: .zero, clock: clock, minimumCharacters: 0,
            pages: ["yogurt#1": page([candidate(.library, "Yogurt greco 0%", kcal: 60, barcode: "8000123", productId: "food-1")])])
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["yogurt#1": page([candidate(.openFoodFacts, "Yogurt greco", kcal: 70, brand: "Brand", barcode: "8000123", productId: "8000123")])])
        let rig = SearchRig(clock, [library, off])
        await rig.type("yogurt", advance: .seconds(1))
        #expect(rig.search.state.rows.count == 1)
        #expect(rig.search.state.rows.first?.provider == .library)
        #expect(rig.search.state.newerValues["library:food-1"]?.provider == .openFoodFacts)
        #expect(rig.search.state.note == .none)
    }

    @Test func offAndYazioWithSameNameAndKcalAreOneRowFromOFF() async {
        let clock = TestClock()
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["nutella#1": page([candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero")])])
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["nutella#1": page([candidate(.yazio, "Nutella", kcal: 545, brand: "Nutella", verified: true)])])
        let rig = SearchRig(clock, [off, yazio])
        await rig.type("nutella", advance: .seconds(2))
        #expect(rig.search.state.rows.count == 1)
        #expect(rig.search.state.rows.first?.provider == .openFoodFacts)
    }

    @Test func nutellaFixtureAloneDeduplicatesTo38RowsWithOneVerifiedNutella() async throws {
        let clock = TestClock()
        let transport = MockTransport(replies: [.init(status: 200, body: try fixtureData("search-text-nutella", in: "yazio-api"))])
        let yazio = YazioSearchProvider(lookup: YazioClient(appVersion: "0.1.0", locale: Locale(identifier: "it_IT"), transport: transport))
        let rig = SearchRig(clock, [yazio])
        await rig.type("nutella", advance: .milliseconds(300))
        let folded = rig.search.state.rows.filter { SearchText.fold($0.name) == "nutella" }
        #expect(rig.search.state.rows.count == 38)
        #expect(folded.count == 1)
        #expect(folded.first?.isVerified == true)
    }

    @Test func yazioAnswersFirstThenOFFReplacesItWhenTheUserDoesNotTouch() async {
        let clock = TestClock()
        let (off, yazio) = nutellaStubs(clock)
        let rig = SearchRig(clock, [off, yazio])
        await rig.type("nutella", advance: .milliseconds(300))
        #expect(rig.names == ["Nutella", "Crema nutella"])
        #expect(rig.search.state.rows.first?.provider == .yazio)
        await clock.advance(by: .milliseconds(700))
        #expect(rig.names == ["Nutella", "Nutella biscuits", "Crema nutella"])
        #expect(rig.search.state.rows.map(\.provider) == [.openFoodFacts, .openFoodFacts, .yazio])
        #expect(rig.search.state.rows.first?.barcode == "3017620422003")
    }

    @Test func aScrollAt500msFreezesYazioRowsAndAppendsNewOFFRowsBelow() async {
        let clock = TestClock()
        let (off, yazio) = nutellaStubs(clock)
        let rig = SearchRig(clock, [off, yazio])
        await rig.type("nutella", advance: .milliseconds(300))
        await clock.advance(by: .milliseconds(200))
        rig.search.markInteracted()
        await clock.advance(by: .milliseconds(500))
        #expect(rig.names == ["Nutella", "Crema nutella", "Nutella biscuits"])
        #expect(rig.search.state.rows.map(\.provider) == [.yazio, .yazio, .openFoodFacts])
    }

    @Test func offTimeoutKeepsOtherRowsShowsSourcesMissingAndCoolsOFFDownFor60s() async {
        let clock = TestClock()
        let library = StubProvider(id: .library, debounce: .zero, clock: clock, minimumCharacters: 0,
            pages: ["pasta#1": page([candidate(.library, "Pasta locale", barcode: "1")])])
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock, pages: ["pasta#1": page([candidate(.yazio, "Pasta yazio")])])
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock, timeout: .seconds(5), latency: .seconds(10),
            pages: ["pasta#1": page([candidate(.openFoodFacts, "Pasta off")])])
        let rig = SearchRig(clock, [library, yazio, off])
        await rig.type("pasta", advance: .seconds(1))
        await clock.advance(by: .seconds(5))
        #expect(rig.names == ["Pasta locale", "Pasta yazio"])
        #expect(rig.search.state.note == .sourcesMissing)
        #expect(rig.search.state.pending.isEmpty)
        await rig.type("pastas", advance: .seconds(2))
        #expect(await off.calls == ["pasta#1"])
        #expect(rig.search.state.note == .none)
        await clock.advance(by: .seconds(57))
        await rig.type("pastasa", advance: .seconds(1))
        #expect(await off.calls == ["pasta#1"])
        await clock.advance(by: .seconds(1))
        await rig.type("pastasb", advance: .seconds(1))
        #expect(await off.calls == ["pasta#1", "pastasb#1"])
    }

    @Test func disabledYazioIsNeverQueried() async {
        let clock = TestClock()
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock)
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock)
        let rig = SearchRig(clock, [off, yazio])
        rig.search.setEnabled(.yazio, false)
        await rig.type("yog", advance: .seconds(2))
        #expect(await yazio.calls.isEmpty)
        #expect(await off.calls == ["yog#1"])
        #expect(rig.search.state.note == .none)
    }

    @Test func emptySearchBucketMeansNoOFFRequestAndNoErrorState() async {
        let clock = TestClock()
        let now = ContinuousClock.now
        let bucket = TokenBucket(capacity: 1, refillPer: .seconds(60), now: { now })
        _ = await bucket.take()
        let transport = MockTransport(replies: [])
        let client = OFFClient(configuration: OFFConfiguration(environment: .production, appVersion: "0.1.0", contact: "test"),
            transport: transport, searchBucket: bucket)
        let library = StubProvider(id: .library, debounce: .zero, clock: clock, minimumCharacters: 0)
        let rig = SearchRig(clock, [library, OFFSearchProvider(client: client)])
        await rig.type("nutella", advance: .seconds(2))
        #expect(await transport.requests.isEmpty)
        #expect(rig.search.state.note == .none)
        #expect(rig.search.state.phase == .empty)
    }

    @Test func offlineSetsTheOfflineNoteWithoutCooldown() async {
        let clock = TestClock()
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock, failure: .offline)
        let rig = SearchRig(clock, [off])
        await rig.type("pasta", advance: .seconds(1))
        #expect(rig.search.state.note == .offline)
        await rig.type("pastax", advance: .seconds(1))
        #expect(await off.calls == ["pasta#1", "pastax#1"])
    }

    @Test func cachedQueryIsServedWithoutAnyNewRequest() async {
        let clock = TestClock()
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock, pages: ["pasta#1": page([candidate(.openFoodFacts, "Pasta")])])
        let rig = SearchRig(clock, [off])
        await rig.type("pasta", advance: .seconds(1))
        rig.search.update(query: "pastax")
        rig.search.update(query: "pasta")
        #expect(rig.names == ["Pasta"])
        await clock.advance(by: .seconds(2))
        #expect(await off.calls == ["pasta#1"])
    }

    @Test func loadMoreFetchesTheNextOFFPage() async {
        let clock = TestClock()
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["pasta#1": page([candidate(.openFoodFacts, "Pasta 1")], more: true), "pasta#2": page([candidate(.openFoodFacts, "Pasta 2")])])
        let rig = SearchRig(clock, [off])
        await rig.type("pasta", advance: .seconds(1))
        #expect(rig.search.state.canLoadMore)
        rig.search.loadMore()
        await clock.advance(by: .zero)
        #expect(await off.calls == ["pasta#1", "pasta#2"])
        #expect(rig.names == ["Pasta 1", "Pasta 2"])
        #expect(!rig.search.state.canLoadMore)
        #expect(!rig.search.state.isLoadingMore)
    }

    private func nutellaStubs(_ clock: TestClock) -> (StubProvider, StubProvider) {
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["nutella#1": page([candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero", barcode: "3017620422003"),
                candidate(.openFoodFacts, "Nutella biscuits", kcal: 515),
            ])])
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["nutella#1": page([candidate(.yazio, "Nutella", kcal: 539, brand: "Ferrero", verified: true, score: 100),
                candidate(.yazio, "Crema nutella", kcal: 500, score: 60),
            ])])
        return (off, yazio)
    }
}
