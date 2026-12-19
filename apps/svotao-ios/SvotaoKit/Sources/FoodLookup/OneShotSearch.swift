import Foundation
import NutritionCore

public enum SourceOutcome: Sendable, Equatable {
    case answered(count: Int)
    case failed(LookupError)
    case noBudget
    case disabled
}

public struct OneShotResult: Sendable, Equatable {
    public var rows: [SearchCandidate]
    public var outcomes: [ProviderID: SourceOutcome]

    public init(rows: [SearchCandidate], outcomes: [ProviderID: SourceOutcome]) {
        self.rows = rows
        self.outcomes = outcomes
    }
}

public struct OneShotSearch: Sendable {
    private static let requiredKeys: Set<NutrientKey> = [.kcal, .fat, .carbs, .protein]
    private static let zeroEnergyMarkers = ["acqua", "water", "caffe"]

    private struct SourceAnswer: Sendable {
        let outcome: SourceOutcome
        let items: [SearchCandidate]
    }

    private let providers: [any SearchProvider]
    private let disabled: Set<ProviderID>
    private let timeout: Duration
    private let clock: any Clock<Duration>
    private let detail: @Sendable (SearchCandidate) async -> SearchCandidate?

    public init(
        providers: [any SearchProvider],
        disabled: Set<ProviderID>,
        timeout: Duration,
        clock: any Clock<Duration>,
        detail: @escaping @Sendable (SearchCandidate) async -> SearchCandidate? = { $0 }
    ) {
        self.providers = providers
        self.disabled = disabled
        self.timeout = timeout
        self.clock = clock
        self.detail = detail
    }

    public func search(
        _ query: String,
        stages: [Set<ProviderID>],
        isDecisive: @escaping @Sendable ([SearchCandidate]) -> Bool
    ) async -> OneShotResult {
        let folded = SearchText.fold(query)
        var library: [SearchCandidate] = []
        var online: [SearchCandidate] = []
        var outcomes: [ProviderID: SourceOutcome] = [:]

        for stage in stages {
            let asked = providers.filter { stage.contains($0.id) && !disabled.contains($0.id) }
            for (id, answer) in await answers(asked, query) {
                outcomes[id] = answer.outcome
                if id == .library {
                    library += answer.items
                } else {
                    online += answer.items
                }
            }
            if isDecisive(merged(library, online, folded)) { break }
        }

        return OneShotResult(rows: merged(library, online, folded), outcomes: outcomes)
    }

    private func merged(_ library: [SearchCandidate], _ online: [SearchCandidate], _ query: String) -> [SearchCandidate] {
        SearchRanking.merge(library: library, online: online, query: query).rows
    }

    private func answers(_ asked: [any SearchProvider], _ query: String) async -> [(ProviderID, SourceAnswer)] {
        let collected = await withTaskGroup(of: (ProviderID, SourceAnswer).self) { group in
            for provider in asked {
                group.addTask { (provider.id, await self.answer(from: provider, query)) }
            }
            var byID: [ProviderID: SourceAnswer] = [:]
            for await (id, answer) in group {
                byID[id] = answer
            }
            return byID
        }
        return asked.compactMap { provider in collected[provider.id].map { (provider.id, $0) } }
    }

    private func answer(from provider: any SearchProvider, _ query: String) async -> SourceAnswer {
        guard await provider.hasBudget() else {
            return SourceAnswer(outcome: .noBudget, items: [])
        }
        let fetched = await bounded { await Self.fetch(provider, query) } ?? .failure(.timeout)
        switch fetched {
        case .failure(let error):
            return SourceAnswer(outcome: .failed(error), items: [])
        case .success(let items):
            return await settle(items)
        }
    }

    private func settle(_ items: [SearchCandidate]) async -> SourceAnswer {
        let details = await withDetails(items)
        let usable = details.compactMap { $0 }.filter(Self.isUsable)
        guard details.allSatisfy({ $0 != nil }) else {
            return SourceAnswer(outcome: .failed(.timeout), items: usable)
        }
        return SourceAnswer(outcome: .answered(count: usable.count), items: usable)
    }

    private func withDetails(_ items: [SearchCandidate]) async -> [SearchCandidate?] {
        await withTaskGroup(of: (Int, SearchCandidate?).self) { group in
            for (index, item) in items.enumerated() {
                group.addTask { (index, await self.refined(item)) }
            }
            var slots = [SearchCandidate?](repeating: nil, count: items.count)
            for await (index, value) in group {
                slots[index] = value
            }
            return slots
        }
    }

    private func refined(_ item: SearchCandidate) async -> SearchCandidate? {
        guard item.provider == .yazio else { return item }
        return await bounded { await self.detail(item) }
    }

    private func bounded<T: Sendable>(_ operation: @escaping @Sendable () async -> T?) async -> T? {
        let clock = self.clock
        let timeout = self.timeout
        return await withTaskGroup(of: T?.self) { group in
            group.addTask { await operation() }
            group.addTask {
                try? await clock.sleep(for: timeout)
                return nil
            }
            let first = await group.next()
            group.cancelAll()
            return first ?? nil
        }
    }

    private static func fetch(
        _ provider: any SearchProvider, _ query: String
    ) async -> Result<[SearchCandidate], LookupError> {
        do throws(LookupError) {
            return .success(try await provider.search(query, page: 1).items)
        } catch {
            return .failure(error)
        }
    }

    private static func isUsable(_ candidate: SearchCandidate) -> Bool {
        guard candidate.missingFields.isDisjoint(with: requiredKeys) else { return false }
        return candidate.nutrients.kcal > 0 || isZeroEnergy(candidate.name)
    }

    private static func isZeroEnergy(_ name: String) -> Bool {
        let folded = SearchText.fold(name)
        return zeroEnergyMarkers.contains { folded.contains($0) }
    }
}
