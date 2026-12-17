import Foundation
import NutritionCore
import Observation

/// One page of a provider's results.
public struct SearchPage: Sendable, Equatable {
    public var items: [SearchCandidate]
    public var hasMore: Bool

    public init(items: [SearchCandidate], hasMore: Bool = false) {
        self.items = items
        self.hasMore = hasMore
    }
}

/// A catalogue the merged search queries. The library provider lives in the app.
///
/// `hasBudget()` is checked before each request: when the provider's own request budget is empty the
/// provider is skipped silently (no request, no cooldown, no note). Tests use it to stub the budget.
public protocol SearchProvider: Sendable {
    var id: ProviderID { get }
    var debounce: Duration { get }
    var timeout: Duration { get }
    /// Folded query length needed before the provider is queried. Library: 0, online: 2.
    var minimumCharacters: Int { get }
    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage
    func hasBudget() async -> Bool
}

extension SearchProvider {
    public var timeout: Duration { .seconds(5) }
    public var minimumCharacters: Int { 2 }
    public func hasBudget() async -> Bool { true }
}

/// Per-provider cooldown after a failure. Times are measured on the search's clock.
public struct ProviderHealth: Equatable, Sendable {
    /// Cooldown after a timeout, a server error or a decoding error (rate limits use `Retry-After`).
    public static let defaultCooldown: Duration = .seconds(60)

    /// The clock time at which each cooling provider may be queried again.
    public private(set) var cooldownUntil: [ProviderID: Duration] = [:]

    public init() {}

    public func isCoolingDown(_ id: ProviderID, at now: Duration) -> Bool {
        guard let until = cooldownUntil[id] else { return false }
        return now < until
    }

    public mutating func startCooldown(_ id: ProviderID, at now: Duration, for duration: Duration) {
        cooldownUntil[id] = now + duration
    }
}

/// What the Add sheet shows for the current query.
public struct MergedSearchState: Equatable, Sendable {
    public enum Phase: Sendable, Equatable { case idle, searching, results, empty }
    public enum Note: Sendable, Equatable { case none, offline, sourcesMissing }

    public var generation = 0
    public var phase = Phase.idle
    public var rows: [SearchCandidate] = []
    public var pending: Set<ProviderID> = []
    public var canLoadMore = false
    public var isLoadingMore = false
    public var note = Note.none
    /// Library row id to an online candidate whose values differ from the saved food (FR-009a).
    public var newerValues: [String: SearchCandidate] = [:]

    public init() {}
}

/// Merged search over several providers (contract `merged-search.md`).
///
/// Every query change bumps `generation`, cancels the pending debounces and requests, and starts each enabled
/// provider after its own debounce. Results of older generations are dropped. Per normalised query, online
/// results are cached for the life of the instance.
@MainActor
@Observable
public final class MergedSearch {
    public private(set) var state = MergedSearchState()

    @ObservationIgnored private let providers: [any SearchProvider]
    @ObservationIgnored private let clock: any Clock<Duration>
    /// Time on `clock` since this instance was created.
    @ObservationIgnored private let elapsed: @Sendable () -> Duration
    @ObservationIgnored private var health = ProviderHealth()
    @ObservationIgnored private var enabled: Set<ProviderID>
    @ObservationIgnored private var rawQuery = ""
    /// The query sent to providers: raw text with whitespace collapsed (diacritics kept).
    @ObservationIgnored private var searchText = ""
    /// The folded query of the current generation. Used for ranking and as the cache key.
    @ObservationIgnored private var query = ""
    @ObservationIgnored private var generation = 0
    /// Online results per folded query: all pages fetched so far, in order.
    @ObservationIgnored private var cache: [String: [ProviderID: [SearchPage]]] = [:]
    /// Pages received for the current generation.
    @ObservationIgnored private var results: [ProviderID: [SearchPage]] = [:]
    @ObservationIgnored private var tasks: [ProviderID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pending: Set<ProviderID> = []
    /// Providers that failed or were in cooldown while eligible for the current query.
    @ObservationIgnored private var missing: Set<ProviderID> = []
    @ObservationIgnored private var offlineSeen = false
    @ObservationIgnored private var loadFailed = false
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var interacted = false
    /// Rows on screen after the first scroll or touch. Only rows below them are appended.
    @ObservationIgnored private var frozen: [SearchCandidate] = []

    public init(providers: [any SearchProvider], clock: any Clock<Duration>) {
        self.providers = providers
        self.clock = clock
        self.elapsed = Self.elapsedClock(clock)
        self.enabled = Set(providers.map(\.id))
    }

    /// Measures time on `clock` from the moment it is called, without storing the clock's own instant type.
    private static func elapsedClock<C: Clock<Duration>>(_ clock: C) -> @Sendable () -> Duration {
        let start = clock.now
        return { start.duration(to: clock.now) }
    }

    // MARK: - Public API

    /// Called on every keystroke with the raw field text.
    public func update(query raw: String) {
        cancelWork()
        generation += 1
        rawQuery = raw
        searchText = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        query = SearchText.fold(raw)
        results = [:]
        pending = []
        missing = []
        offlineSeen = false
        loadFailed = false
        interacted = false
        frozen = []
        startProviders()
        publish()
    }

    /// Next page of the online list. Only OpenFoodFacts pages; called when the last row appears.
    public func loadMore() {
        guard loadTask == nil, enabled.contains(.openFoodFacts), !loadFailed,
              let provider = providers.first(where: { $0.id == .openFoodFacts }),
              let pages = results[.openFoodFacts], let last = pages.last, last.hasMore,
              !health.isCoolingDown(.openFoodFacts, at: elapsed())
        else { return }

        let gen = generation
        let text = searchText
        let key = query
        let page = pages.count + 1
        let clock = self.clock
        loadTask = Task {
            var outcome: Result<SearchPage, LookupError>?
            if await provider.hasBudget() {
                outcome = await Self.fetch(provider, text, page: page, clock: clock)
            }
            guard self.isCurrent(gen) else { return }
            self.loadTask = nil
            switch outcome {
            case .success(let next)?:
                self.results[.openFoodFacts, default: []].append(next)
                self.cache[key, default: [:]][.openFoodFacts] = self.results[.openFoodFacts]
            case .failure(let error)?:
                self.record(error, for: .openFoodFacts)
                self.loadFailed = true
            case nil:
                break
            }
            self.publish()
        }
        publish()
    }

    /// Enables or disables a provider. The current query is searched again. The library cannot be disabled.
    public func setEnabled(_ id: ProviderID, _ on: Bool) {
        guard id != .library, enabled.contains(id) != on else { return }
        if on { enabled.insert(id) } else { enabled.remove(id) }
        update(query: rawQuery)
    }

    /// The first scroll or touch in this generation: rows on screen stop moving.
    public func markInteracted() {
        guard !interacted else { return }
        interacted = true
        frozen = state.rows
    }

    // MARK: - Starting and finishing requests

    private func cancelWork() {
        for task in tasks.values { task.cancel() }
        tasks = [:]
        loadTask?.cancel()
        loadTask = nil
    }

    private func startProviders() {
        for provider in providers where enabled.contains(provider.id) {
            let id = provider.id
            guard query.count >= provider.minimumCharacters else { continue }
            if id != .library, let cached = cache[query]?[id] {
                results[id] = cached
                continue
            }
            // A provider in cooldown is not queried. Its absence adds the note only through the failure that set it.
            if health.isCoolingDown(id, at: elapsed()) { continue }
            schedule(provider)
        }
    }

    private func schedule(_ provider: any SearchProvider) {
        let id = provider.id
        let gen = generation
        let text = searchText
        let key = query
        let clock = self.clock
        pending.insert(id)
        tasks[id] = Task {
            do { try await clock.sleep(for: provider.debounce) } catch { return }
            guard self.isCurrent(gen) else { return }
            guard await provider.hasBudget() else {
                if self.isCurrent(gen) { self.skip(id) }
                return
            }
            guard self.isCurrent(gen) else { return }
            let outcome = await Self.fetch(provider, text, page: 1, clock: clock)
            guard self.isCurrent(gen) else { return }
            self.complete(id, key: key, outcome: outcome)
        }
    }

    private func isCurrent(_ gen: Int) -> Bool {
        gen == generation && !Task.isCancelled
    }

    private func skip(_ id: ProviderID) {
        tasks[id] = nil
        pending.remove(id)
        publish()
    }

    private func complete(_ id: ProviderID, key: String, outcome: Result<SearchPage, LookupError>) {
        tasks[id] = nil
        pending.remove(id)
        switch outcome {
        case .success(let page):
            results[id] = [page]
            if id != .library { cache[key, default: [:]][id] = [page] }
        case .failure(let error):
            record(error, for: id)
        }
        publish()
    }

    /// Sends one request with the provider's timeout on `clock`. The first of the search and the timeout wins.
    nonisolated private static func fetch(
        _ provider: any SearchProvider, _ text: String, page: Int, clock: any Clock<Duration>
    ) async -> Result<SearchPage, LookupError> {
        let timeout = provider.timeout
        return await withTaskGroup(of: Result<SearchPage, LookupError>?.self) { group in
            group.addTask {
                do throws(LookupError) {
                    return .success(try await provider.search(text, page: page))
                } catch {
                    return .failure(error)
                }
            }
            group.addTask {
                do {
                    try await clock.sleep(for: timeout)
                } catch {
                    return nil
                }
                return .failure(.timeout)
            }
            var outcome: Result<SearchPage, LookupError>?
            while let next = await group.next() {
                if let next {
                    outcome = next
                    break
                }
            }
            group.cancelAll()
            return outcome ?? .failure(.offline)
        }
    }

    /// Offline sets the offline note. Timeouts, server, decoding and rate-limit errors start a cooldown
    /// (60 s, or `Retry-After` for rate limits) and mark the provider missing.
    private func record(_ error: LookupError, for id: ProviderID) {
        switch error {
        case .offline:
            offlineSeen = true
        case .invalidBarcode:
            missing.insert(id)
        case .timeout, .server, .decoding:
            health.startCooldown(id, at: elapsed(), for: ProviderHealth.defaultCooldown)
            missing.insert(id)
        case .rateLimited(let retryAfter):
            health.startCooldown(id, at: elapsed(), for: retryAfter)
            missing.insert(id)
        }
    }

    // MARK: - Publishing

    private func publish() {
        let library = results[.library]?.flatMap(\.items) ?? []
        var online: [SearchCandidate] = []
        for provider in providers where provider.id != .library {
            for page in results[provider.id] ?? [] {
                online += page.items
            }
        }

        let merged = SearchRanking.merge(library: library, online: online, query: query)
        var rows = merged.rows
        if interacted {
            // Rows already on screen keep their place. Only new rows that are not duplicates are appended.
            let appended = merged.rows.filter { row in
                !frozen.contains { $0.id == row.id || SearchRanking.isSameProduct($0, row) }
            }
            rows = frozen + appended
            frozen = rows
        }

        let phase: MergedSearchState.Phase
        if query.isEmpty {
            phase = .idle
        } else if !pending.isEmpty {
            phase = .searching
        } else if rows.isEmpty {
            phase = .empty
        } else {
            phase = .results
        }

        let note: MergedSearchState.Note
        if offlineSeen {
            note = .offline
        } else if !missing.isEmpty {
            note = .sourcesMissing
        } else {
            note = .none
        }

        var next = MergedSearchState()
        next.generation = generation
        next.phase = phase
        next.rows = rows
        next.pending = pending
        next.canLoadMore = enabled.contains(.openFoodFacts)
            && (results[.openFoodFacts]?.last?.hasMore ?? false)
            && !loadFailed
        next.isLoadingMore = loadTask != nil
        next.note = note
        next.newerValues = merged.newerValues
        state = next
    }
}

// MARK: - Provider adapters

/// Open Food Facts text search: one page per `loadMore()`, 1 s debounce.
public struct OFFSearchProvider: SearchProvider {
    public let debounce: Duration = .seconds(1)

    private let client: any FoodLookupClient

    public init(client: any FoodLookupClient) {
        self.client = client
    }

    public var id: ProviderID { .openFoodFacts }

    public func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        let remote = try await client.search(text: query, page: page)
        return SearchPage(
            items: remote.items.map { SearchCandidate(remote: $0, provider: .openFoodFacts) },
            hasMore: page < remote.pageCount)
    }

    public func hasBudget() async -> Bool {
        await client.hasSearchBudget()
    }
}

/// YAZIO text search: one page (the API has no paging), 300 ms debounce.
public struct YazioSearchProvider: SearchProvider {
    public let debounce: Duration = .milliseconds(300)

    private let lookup: any YazioLookup

    public init(lookup: any YazioLookup) {
        self.lookup = lookup
    }

    public var id: ProviderID { .yazio }

    public func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        guard page == 1 else { return SearchPage(items: [], hasMore: false) }
        return SearchPage(items: try await lookup.search(text: query), hasMore: false)
    }

    public func hasBudget() async -> Bool {
        await lookup.hasSearchBudget()
    }
}
