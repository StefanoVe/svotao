import FoodLookup
import Foundation
import NutritionCore

public enum CandidateDecision: Equatable, Sendable {
    case decided(Candidate)
    case needsChoice([Candidate])
    case noUsableCandidate
}

public enum CandidateSelector {
    public static let choiceLimit = 10
    public static let alternativeLimit = 5

    private static let requiredKeys: Set<NutrientKey> = [.kcal, .fat, .carbs, .protein]
    private static let zeroEnergyMarkers = ["acqua", "water", "caffe"]

    public static func decide(for food: RequestedFood) -> CandidateDecision {
        let query = SearchText.fold(food.query)
        let usable = food.candidates.filter { isUsable($0) && !food.rejectedIds.contains($0.id) }
        guard let first = usable.first else { return .noUsableCandidate }
        if isDecisive(usable, query: query) {
            return .decided(first)
        }
        return .needsChoice(Array(usable.prefix(choiceLimit)))
    }

    public static func alternatives(for food: RequestedFood) -> [Candidate] {
        let excluded = food.rejectedIds.union(food.chosen.map { [$0.id] } ?? [])
        let usable = food.candidates.filter { isUsable($0) && !excluded.contains($0.id) }
        let preferred = food.alternativeOrder.compactMap { id in usable.first { $0.id == id } }
        let ranked = usable.filter { !food.alternativeOrder.contains($0.id) }
        return Array((preferred + ranked).prefix(alternativeLimit))
    }

    public static func isDecisive(among candidates: [Candidate], query: String) -> Bool {
        let usable = candidates.filter(isUsable)
        guard !usable.isEmpty else { return false }
        return isDecisive(usable, query: SearchText.fold(query))
    }

    public static func accept(claudeChoice candidateId: Candidate.ID?, from options: [Candidate]) -> Candidate? {
        guard let candidateId else { return nil }
        return options.first { $0.id == candidateId }
    }

    public static func scaledValues(of candidate: Candidate, grams: Double) -> Nutrients {
        candidate.nutrients.forAmount(grams)
    }

    private static func isDecisive(_ usable: [Candidate], query: String) -> Bool {
        let first = usable[0]
        if band(first, query: query) == 0, usable.filter({ band($0, query: query) == 0 }).count == 1 {
            return true
        }
        let nextIsOnline = usable.dropFirst().first?.provider != .library
        return first.provider == .library && band(first, query: query) <= 1 && nextIsOnline
    }

    private static func band(_ candidate: Candidate, query: String) -> Int {
        let name = SearchText.fold(candidate.name)
        if name == query { return 0 }
        if name.hasPrefix(query) { return 1 }
        if name.contains(query) { return 2 }
        return 3
    }

    private static func isUsable(_ candidate: Candidate) -> Bool {
        guard candidate.missingFields.isDisjoint(with: requiredKeys) else { return false }
        return candidate.nutrients.kcal > 0 || isZeroEnergy(candidate.name)
    }

    private static func isZeroEnergy(_ name: String) -> Bool {
        let folded = SearchText.fold(name)
        return zeroEnergyMarkers.contains { folded.contains($0) }
    }
}
