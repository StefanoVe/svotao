import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

// MARK: - Test clock

/// A clock that only moves when the test advances it. Sleepers resume when their deadline passes.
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
                if let index = sleepers.firstIndex(where: { $0.id == id }) {
                    return sleepers.remove(at: index)
                }
                cancelledIDs.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves time forward, wakes the sleepers that are due and lets the woken tasks run.
    func advance(by duration: Duration) async {
        // Tasks started since the last call must register their sleeps before time moves.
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

    /// Woken tasks hop between the main actor and background actors, so give them real time to finish.
    private func settle() async {
        for _ in 0..<30 {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(2))
        }
    }
}

// MARK: - Stubs

/// A provider that answers from canned pages, optionally after a delay on the test clock. It records every call.
actor StubProvider: SearchProvider {
    nonisolated let id: ProviderID
    nonisolated let debounce: Duration
    nonisolated let timeout: Duration
    nonisolated let minimumCharacters: Int

    private let clock: TestClock
    private let latency: Duration
    /// When true the latency is not cancelled with the caller: the stub answers late, like a slow network.
    private let ignoresCancellation: Bool
    private let pages: [String: SearchPage]
    private let failure: LookupError?
    private var budget = true
    private(set) var calls: [String] = []

    /// `pages` is keyed by `"<folded query>#<page>"`. Missing keys answer an empty page.
    init(
        id: ProviderID, debounce: Duration, clock: TestClock, timeout: Duration = .seconds(5),
        minimumCharacters: Int = 2, latency: Duration = .zero, ignoresCancellation: Bool = false,
        pages: [String: SearchPage] = [:], failure: LookupError? = nil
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

    func setBudget(_ available: Bool) { budget = available }

    func hasBudget() async -> Bool { budget }

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        calls.append("\(query)#\(page)")
        if latency > .zero {
            if ignoresCancellation {
                let clock = self.clock
                let delay = latency
                await Task { _ = try? await clock.sleep(for: delay) }.value
            } else {
                do {
                    try await clock.sleep(for: latency)
                } catch {
                    throw .offline
                }
            }
        }
        if let failure { throw failure }
        return pages["\(query)#\(page)"] ?? SearchPage(items: [], hasMore: false)
    }
}

// MARK: - Helpers

func candidate(
    _ provider: ProviderID, _ name: String, kcal: Double = 500, brand: String? = nil, barcode: String? = nil,
    productId: String? = nil, complete: Bool = true, verified: Bool = false, score: Double = 0,
    basis: Basis = .per100g
) -> SearchCandidate {
    SearchCandidate(
        provider: provider, name: name, brand: brand, barcode: barcode,
        productId: productId ?? name.lowercased().replacingOccurrences(of: " ", with: "-"),
        basis: basis,
        nutrients: Nutrients(kcal: kcal, fat: 10, carbs: 50, protein: 5),
        missingFields: complete ? [] : [.fat],
        rankScore: score, isVerified: verified)
}

@MainActor
func makeSearch(_ providers: [any SearchProvider], _ clock: TestClock) -> MergedSearch {
    MergedSearch(providers: providers, clock: clock)
}

@MainActor
func names(_ search: MergedSearch) -> [String] {
    search.state.rows.map(\.name)
}

// MARK: - Suites

@Suite("Search text folding and same-product rule")
struct SearchRuleTests {
    @Test func foldLowercasesRemovesDiacriticsAndCollapsesWhitespace() {
        #expect(SearchText.fold("  Crème   BRÛLÉE \t ") == "creme brulee")
        #expect(SearchText.fold("") == "")
    }

    @Test func sameBarcodeIsSameProductWhateverTheName() {
        let a = candidate(.library, "Yogurt greco 0%", barcode: "8000123")
        let b = candidate(.openFoodFacts, "Greek yogurt", kcal: 90, barcode: "8000123")
        #expect(SearchRanking.isSameProduct(a, b))
    }

    @Test func emptyBarcodesDoNotMatchEachOther() {
        let a = candidate(.library, "Pane", kcal: 260, barcode: "")
        let b = candidate(.openFoodFacts, "Pane bianco", kcal: 300, barcode: "")
        #expect(!SearchRanking.isSameProduct(a, b))
    }

    @Test func sameFoldedNameBasisAndKcalWithinThreePercentIsSameProductWhateverTheBrand() {
        let a = candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero")
        let b = candidate(.yazio, "NUTELLA", kcal: 515, brand: "")
        #expect(!SearchRanking.isSameProduct(a, b))
        let c = candidate(.yazio, "nutélla", kcal: 545, brand: "Nutella")
        #expect(SearchRanking.isSameProduct(a, c))
    }

    @Test func differentBasisIsNotSameProduct() {
        let a = candidate(.openFoodFacts, "Latte", kcal: 64, basis: .per100ml)
        let b = candidate(.yazio, "Latte", kcal: 64, basis: .per100g)
        #expect(!SearchRanking.isSameProduct(a, b))
    }

    @Test func survivorPrefersLibraryThenOFFThenVerifiedYazioThenScore() {
        let yazioLow = candidate(.yazio, "Riso", verified: false, score: 10)
        let yazioVerified = candidate(.yazio, "Riso", verified: true, score: 1)
        #expect(SearchRanking.deduplicate([yazioLow, yazioVerified]) == [yazioVerified])

        let yazioHigh = candidate(.yazio, "Riso", verified: false, score: 90)
        #expect(SearchRanking.deduplicate([yazioHigh, yazioLow]) == [yazioHigh])

        let off = candidate(.openFoodFacts, "Riso", score: 0)
        #expect(SearchRanking.deduplicate([yazioVerified, off]) == [off])
    }

    @Test func rankingOrdersExactThenPrefixThenContainsThenCompleteThenOFFThenScore() {
        let contains = candidate(.openFoodFacts, "Cous pasta", score: 99)
        let incompletePrefix = candidate(.openFoodFacts, "Pasta integrale", complete: false, score: 99)
        let prefixLow = candidate(.yazio, "Pastasciutta", score: 10)
        let prefixHigh = candidate(.yazio, "Pasta fresca", score: 50)
        let exact = candidate(.yazio, "Pasta", score: 1)
        let ranked = SearchRanking.rank(
            [contains, incompletePrefix, prefixLow, prefixHigh, exact], query: "Pasta")
        #expect(ranked.map(\.name) == ["Pasta", "Pasta fresca", "Pastasciutta", "Pasta integrale", "Cous pasta"])
    }

    @Test func offBeforeYazioOnTiesInTheSameBand() {
        let yazio = candidate(.yazio, "Pasta fresca", score: 80)
        let off = candidate(.openFoodFacts, "Pasta fresca", score: 0)
        let ranked = SearchRanking.rank([yazio, off], query: "pasta")
        #expect(ranked.map(\.provider) == [.openFoodFacts, .yazio])
    }
}

@Suite("Merged search", .serialized)
@MainActor
struct MergedSearchTests {
    @Test func typingWithinTheDebounceQueriesOnlyTheSettledQuery() async {
        let clock = TestClock()
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock)
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock)
        let search = makeSearch([off, yazio], clock)

        search.update(query: "y")
        await clock.advance(by: .milliseconds(100))
        search.update(query: "yo")
        await clock.advance(by: .milliseconds(100))
        search.update(query: "yog")
        await clock.advance(by: .milliseconds(300))

        #expect(await yazio.calls == ["yog#1"])
        #expect(await off.calls.isEmpty)

        await clock.advance(by: .milliseconds(700))
        #expect(await off.calls == ["yog#1"])
        #expect(await yazio.calls == ["yog#1"])
    }

    @Test func slowAnswerForAnOlderQueryIsIgnored() async {
        let clock = TestClock()
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock, latency: .seconds(3),
            ignoresCancellation: true,
            pages: [
                "pa#1": SearchPage(items: [candidate(.openFoodFacts, "Pane")]),
                "pasta#1": SearchPage(items: [candidate(.openFoodFacts, "Pasta")]),
            ])
        let search = makeSearch([off], clock)

        // "pa" starts at 1 s and answers at 4 s, after the query has changed.
        search.update(query: "pa")
        await clock.advance(by: .seconds(1))
        search.update(query: "pasta")
        // Advance in steps: a sleep registered after a jump is measured from the new time.
        await clock.advance(by: .seconds(1))
        await clock.advance(by: .seconds(2))

        #expect(await off.calls.contains("pa#1"))
        #expect(!names(search).contains("Pane"))
        #expect(search.state.rows.isEmpty)
        #expect(search.state.pending.contains(.openFoodFacts))

        await clock.advance(by: .seconds(1))
        #expect(names(search) == ["Pasta"])
        #expect(search.state.pending.isEmpty)
    }

    @Test func libraryRowWithSameBarcodeWinsAndKeepsNewerValuesHint() async {
        let clock = TestClock()
        let library = StubProvider(
            id: .library, debounce: .zero, clock: clock, minimumCharacters: 0,
            pages: ["yogurt#1": SearchPage(items: [
                candidate(.library, "Yogurt greco 0%", kcal: 60, barcode: "8000123", productId: "food-1"),
            ])])
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["yogurt#1": SearchPage(items: [
                candidate(.openFoodFacts, "Yogurt greco", kcal: 70, brand: "Brand", barcode: "8000123", productId: "8000123"),
            ])])
        let search = makeSearch([library, off], clock)

        search.update(query: "yogurt")
        await clock.advance(by: .seconds(1))

        #expect(search.state.rows.count == 1)
        #expect(search.state.rows.first?.provider == .library)
        #expect(search.state.newerValues["library:food-1"]?.provider == .openFoodFacts)
        #expect(search.state.note == .none)
    }

    @Test func offAndYazioWithSameNameAndKcalAreOneRowFromOFF() async {
        let clock = TestClock()
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["nutella#1": SearchPage(items: [candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero")])])
        let yazio = StubProvider(
            id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["nutella#1": SearchPage(items: [candidate(.yazio, "Nutella", kcal: 545, brand: "Nutella", verified: true)])])
        let search = makeSearch([off, yazio], clock)

        search.update(query: "nutella")
        await clock.advance(by: .seconds(2))

        #expect(search.state.rows.count == 1)
        #expect(search.state.rows.first?.provider == .openFoodFacts)
    }

    @Test func nutellaFixtureAloneDeduplicatesTo38RowsWithOneVerifiedNutella() async throws {
        let clock = TestClock()
        let transport = MockTransport(replies: [
            .init(status: 200, body: try yazioFixture("search-text-nutella")),
        ])
        let yazio = YazioSearchProvider(lookup: YazioClient(
            appVersion: "0.1.0", locale: Locale(identifier: "it_IT"), transport: transport))
        let search = makeSearch([yazio], clock)

        search.update(query: "nutella")
        await clock.advance(by: .milliseconds(300))

        let folded = search.state.rows.filter { SearchText.fold($0.name) == "nutella" }
        #expect(search.state.rows.count == 38)
        #expect(folded.count == 1)
        #expect(folded.first?.isVerified == true)
    }

    @Test func yazioAnswersFirstThenOFFReplacesItWhenTheUserDoesNotTouch() async {
        let clock = TestClock()
        let (off, yazio) = nutellaStubs(clock)
        let search = makeSearch([off, yazio], clock)

        search.update(query: "nutella")
        await clock.advance(by: .milliseconds(300))
        #expect(names(search) == ["Nutella", "Crema nutella"])
        #expect(search.state.rows.first?.provider == .yazio)

        await clock.advance(by: .milliseconds(700))
        #expect(names(search) == ["Nutella", "Nutella biscuits", "Crema nutella"])
        #expect(search.state.rows.map(\.provider) == [.openFoodFacts, .openFoodFacts, .yazio])
        #expect(search.state.rows.first?.barcode == "3017620422003")
    }

    @Test func aScrollAt500msFreezesYazioRowsAndAppendsNewOFFRowsBelow() async {
        let clock = TestClock()
        let (off, yazio) = nutellaStubs(clock)
        let search = makeSearch([off, yazio], clock)

        search.update(query: "nutella")
        await clock.advance(by: .milliseconds(300))
        await clock.advance(by: .milliseconds(200))
        search.markInteracted()
        await clock.advance(by: .milliseconds(500))

        #expect(names(search) == ["Nutella", "Crema nutella", "Nutella biscuits"])
        #expect(search.state.rows.map(\.provider) == [.yazio, .yazio, .openFoodFacts])
    }

    @Test func rankingPutsExactBeforePrefixBeforeContains() async {
        let clock = TestClock()
        let yazio = StubProvider(
            id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["pasta#1": SearchPage(items: [
                candidate(.yazio, "Cous pasta", score: 90),
                candidate(.yazio, "Pastasciutta", score: 1),
                candidate(.yazio, "Pasta", score: 1),
            ])])
        let search = makeSearch([yazio], clock)

        search.update(query: "pasta")
        await clock.advance(by: .milliseconds(300))
        #expect(names(search) == ["Pasta", "Pastasciutta", "Cous pasta"])
    }

    @Test func offTimeoutKeepsOtherRowsShowsSourcesMissingAndCoolsOFFDownFor60s() async {
        let clock = TestClock()
        let library = StubProvider(
            id: .library, debounce: .zero, clock: clock, minimumCharacters: 0,
            pages: ["pasta#1": SearchPage(items: [candidate(.library, "Pasta locale", barcode: "1")])])
        let yazio = StubProvider(
            id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["pasta#1": SearchPage(items: [candidate(.yazio, "Pasta yazio")])])
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock, timeout: .seconds(5),
            latency: .seconds(10), pages: ["pasta#1": SearchPage(items: [candidate(.openFoodFacts, "Pasta off")])])
        let search = makeSearch([library, yazio, off], clock)

        search.update(query: "pasta")
        await clock.advance(by: .seconds(1))
        await clock.advance(by: .seconds(5))
        #expect(names(search) == ["Pasta locale", "Pasta yazio"])
        #expect(search.state.note == .sourcesMissing)
        #expect(search.state.pending.isEmpty)

        // Still inside the 60 s cooldown at 8 s and at 65 s: OFF is not queried and adds no note.
        search.update(query: "pastas")
        await clock.advance(by: .seconds(2))
        #expect(await off.calls == ["pasta#1"])
        #expect(search.state.note == .none)

        await clock.advance(by: .seconds(57))
        search.update(query: "pastasa")
        await clock.advance(by: .seconds(1))
        #expect(await off.calls == ["pasta#1"])

        // The cooldown ends at 66 s (6 s + 60 s).
        await clock.advance(by: .seconds(1))
        search.update(query: "pastasb")
        await clock.advance(by: .seconds(1))
        #expect(await off.calls == ["pasta#1", "pastasb#1"])
    }

    @Test func disabledYazioIsNeverQueried() async {
        let clock = TestClock()
        let yazio = StubProvider(id: .yazio, debounce: .milliseconds(300), clock: clock)
        let off = StubProvider(id: .openFoodFacts, debounce: .seconds(1), clock: clock)
        let search = makeSearch([off, yazio], clock)

        search.setEnabled(.yazio, false)
        search.update(query: "yog")
        await clock.advance(by: .seconds(2))

        #expect(await yazio.calls.isEmpty)
        #expect(await off.calls == ["yog#1"])
        #expect(search.state.note == .none)
    }

    @Test func emptySearchBucketMeansNoOFFRequestAndNoErrorState() async throws {
        let clock = TestClock()
        let now = ContinuousClock.now
        let bucket = TokenBucket(capacity: 1, refillPer: .seconds(60), now: { now })
        _ = await bucket.take()
        let transport = MockTransport(replies: [])
        let client = OFFClient(
            configuration: OFFConfiguration(environment: .production, appVersion: "0.1.0", contact: "test"),
            transport: transport, searchBucket: bucket)
        let library = StubProvider(id: .library, debounce: .zero, clock: clock, minimumCharacters: 0)
        let search = makeSearch([library, OFFSearchProvider(client: client)], clock)

        search.update(query: "nutella")
        await clock.advance(by: .seconds(2))

        #expect(await transport.requests.isEmpty)
        #expect(search.state.note == .none)
        #expect(search.state.phase == .empty)
    }

    @Test func offlineSetsTheOfflineNoteWithoutCooldown() async {
        let clock = TestClock()
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock, failure: .offline)
        let search = makeSearch([off], clock)

        search.update(query: "pasta")
        await clock.advance(by: .seconds(1))
        #expect(search.state.note == .offline)

        search.update(query: "pastax")
        await clock.advance(by: .seconds(1))
        #expect(await off.calls == ["pasta#1", "pastax#1"])
    }

    @Test func cachedQueryIsServedWithoutAnyNewRequest() async {
        let clock = TestClock()
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["pasta#1": SearchPage(items: [candidate(.openFoodFacts, "Pasta")])])
        let search = makeSearch([off], clock)

        search.update(query: "pasta")
        await clock.advance(by: .seconds(1))
        search.update(query: "pastax")
        search.update(query: "pasta")
        #expect(names(search) == ["Pasta"])
        await clock.advance(by: .seconds(2))
        #expect(await off.calls == ["pasta#1"])
    }

    @Test func loadMoreFetchesTheNextOFFPage() async {
        let clock = TestClock()
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: [
                "pasta#1": SearchPage(items: [candidate(.openFoodFacts, "Pasta 1")], hasMore: true),
                "pasta#2": SearchPage(items: [candidate(.openFoodFacts, "Pasta 2")], hasMore: false),
            ])
        let search = makeSearch([off], clock)

        search.update(query: "pasta")
        await clock.advance(by: .seconds(1))
        #expect(search.state.canLoadMore)

        search.loadMore()
        await clock.advance(by: .zero)
        #expect(await off.calls == ["pasta#1", "pasta#2"])
        #expect(names(search) == ["Pasta 1", "Pasta 2"])
        #expect(!search.state.canLoadMore)
        #expect(!search.state.isLoadingMore)
    }

    // MARK: Fixtures for the timing tests

    /// YAZIO (300 ms): "Nutella" (verified, the same product as the OFF one) and "Crema nutella" (contains).
    /// OFF (1 s): "Nutella" (with barcode) and "Nutella biscuits" (prefix), which outrank "Crema nutella".
    /// Without a touch: [Nutella OFF, Nutella biscuits OFF, Crema nutella YAZIO].
    /// With a touch at 500 ms: [Nutella YAZIO, Crema nutella YAZIO, Nutella biscuits OFF].
    private func nutellaStubs(_ clock: TestClock) -> (StubProvider, StubProvider) {
        let off = StubProvider(
            id: .openFoodFacts, debounce: .seconds(1), clock: clock,
            pages: ["nutella#1": SearchPage(items: [
                candidate(.openFoodFacts, "Nutella", kcal: 539, brand: "Ferrero", barcode: "3017620422003"),
                candidate(.openFoodFacts, "Nutella biscuits", kcal: 515),
            ])])
        let yazio = StubProvider(
            id: .yazio, debounce: .milliseconds(300), clock: clock,
            pages: ["nutella#1": SearchPage(items: [
                candidate(.yazio, "Nutella", kcal: 539, brand: "Ferrero", verified: true, score: 100),
                candidate(.yazio, "Crema nutella", kcal: 500, score: 60),
            ])])
        return (off, yazio)
    }
}
