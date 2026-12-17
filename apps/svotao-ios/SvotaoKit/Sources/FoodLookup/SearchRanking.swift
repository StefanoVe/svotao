import Foundation
import NutritionCore

/// Folding used for names and queries: case, diacritics, surrounding and repeated whitespace.
public enum SearchText {
    public static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}

/// Same-product rule, dedup survivor choice and online ranking (contract "Merging", FR-004, FR-008).
enum SearchRanking {
    /// Relative kcal tolerance of the same-product rule.
    static let kcalTolerance = 0.03

    /// Two rows are the same product when their barcodes are equal, or when the folded names and bases are
    /// equal and kcal per 100 differ by at most 3%. The brand is not compared.
    static func isSameProduct(_ a: SearchCandidate, _ b: SearchCandidate) -> Bool {
        if let x = nonEmpty(a.barcode), let y = nonEmpty(b.barcode), x == y { return true }
        guard SearchText.fold(a.name) == SearchText.fold(b.name), a.basis == b.basis else { return false }
        let ka = a.nutrients.kcal
        let kb = b.nutrients.kcal
        return abs(ka - kb) <= kcalTolerance * max(ka, kb)
    }

    /// Groups duplicates in input order (each candidate joins the first group whose first member matches it),
    /// and keeps one survivor per group.
    static func deduplicate(_ items: [SearchCandidate]) -> [SearchCandidate] {
        var groups: [[SearchCandidate]] = []
        for item in items {
            if let index = groups.firstIndex(where: { isSameProduct($0[0], item) }) {
                groups[index].append(item)
            } else {
                groups.append([item])
            }
        }
        return groups.map { group in
            group.dropFirst().reduce(group[0]) { best, candidate in
                precedes(candidate, best) ? candidate : best
            }
        }
    }

    /// Survivor order: library, then OFF, then YAZIO; among YAZIO, verified first, then higher `rankScore`.
    static func precedes(_ a: SearchCandidate, _ b: SearchCandidate) -> Bool {
        let rankA = providerRank(a.provider)
        let rankB = providerRank(b.provider)
        if rankA != rankB { return rankA < rankB }
        guard a.provider == .yazio else { return false }
        if a.isVerified != b.isVerified { return a.isVerified }
        return a.rankScore > b.rankScore
    }

    /// Band 0: name equals the query, 1: prefix, 2: contains, 3: others (all on folded text).
    static func band(_ candidate: SearchCandidate, query: String) -> Int {
        let name = SearchText.fold(candidate.name)
        if name == query { return 0 }
        if name.hasPrefix(query) { return 1 }
        if name.contains(query) { return 2 }
        return 3
    }

    /// Band, then complete before incomplete, then OFF before YAZIO, then `rankScore` descending, then input order.
    static func rank(_ items: [SearchCandidate], query: String) -> [SearchCandidate] {
        let q = SearchText.fold(query)
        return items.enumerated().sorted { lhs, rhs in
            let a = lhs.element
            let b = rhs.element
            let bandA = band(a, query: q)
            let bandB = band(b, query: q)
            if bandA != bandB { return bandA < bandB }
            if a.isComplete != b.isComplete { return a.isComplete }
            let providerA = providerRank(a.provider)
            let providerB = providerRank(b.provider)
            if providerA != providerB { return providerA < providerB }
            if a.rankScore != b.rankScore { return a.rankScore > b.rankScore }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// True when the two values differ enough to be worth showing as a "newer values" hint.
    static func valuesDiffer(_ saved: SearchCandidate, _ online: SearchCandidate) -> Bool {
        if saved.basis != online.basis { return true }
        let x = saved.nutrients
        let y = online.nutrients
        return abs(x.kcal - y.kcal) > 0.5
            || abs(x.fat - y.fat) > 0.5
            || abs(x.carbs - y.carbs) > 0.5
            || abs(x.protein - y.protein) > 0.5
    }

    struct Merged: Equatable {
        /// Library rows first (repository order), then the ranked online survivors.
        var rows: [SearchCandidate]
        /// Library row id to the online candidate with differing values (FR-009a).
        var newerValues: [String: SearchCandidate]
    }

    /// Merging rules 1 to 4 of the contract.
    static func merge(library: [SearchCandidate], online: [SearchCandidate], query: String) -> Merged {
        var newerValues: [String: SearchCandidate] = [:]
        var remaining: [SearchCandidate] = []
        for candidate in online {
            if let saved = library.first(where: { isSameProduct($0, candidate) }) {
                if newerValues[saved.id] == nil, valuesDiffer(saved, candidate) {
                    newerValues[saved.id] = candidate
                }
            } else {
                remaining.append(candidate)
            }
        }
        let ranked = rank(deduplicate(remaining), query: query)
        return Merged(rows: library + ranked, newerValues: newerValues)
    }

    static func providerRank(_ provider: ProviderID) -> Int {
        switch provider {
        case .library: 0
        case .openFoodFacts: 1
        case .yazio: 2
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}
