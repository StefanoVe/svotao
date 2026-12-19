import Foundation
import FoodLookup
import NutritionCore

public typealias Candidate = SearchCandidate

public enum AssistantFailure: Equatable, Sendable {
    case unauthorized
    case unreachable
    case failed
    case noFood
}

public struct EncodedPhoto: Equatable, Sendable {
    public let jpeg: Data

    public init(jpeg: Data) {
        self.jpeg = jpeg
    }
}

public enum AssistantInput: Equatable, Sendable {
    case text(String)
    case photo(EncodedPhoto, note: String?)
}

public enum RequestStage: Equatable, Sendable {
    case idle
    case understanding
    case lookingAtPhoto
    case searching
    case choosing
    case decidingPortions
    case estimating
    case proposals
    case logging
    case recap
    case closed
    case failed(AssistantFailure)
    case cancelled

    public var isActive: Bool {
        switch self {
        case .understanding, .lookingAtPhoto, .searching, .choosing, .decidingPortions, .estimating, .logging:
            true
        case .idle, .proposals, .recap, .closed, .failed, .cancelled:
            false
        }
    }

    public func canMove(to next: RequestStage) -> Bool {
        switch next {
        case .failed(_):
            isActive
        case .cancelled:
            isActive || self == .proposals
        default:
            successors.contains(next)
        }
    }

    private var successors: [RequestStage] {
        switch self {
        case .idle: [.understanding, .lookingAtPhoto]
        case .understanding, .lookingAtPhoto: [.searching]
        case .searching: [.choosing, .decidingPortions, .proposals, .estimating]
        case .choosing: [.decidingPortions, .proposals, .estimating]
        case .decidingPortions: [.estimating, .proposals]
        case .estimating: [.proposals]
        case .proposals: [.searching, .choosing, .decidingPortions, .estimating, .logging]
        case .logging: [.recap]
        case .recap: [.idle, .closed]
        case .failed, .cancelled: [.idle]
        case .closed: []
        }
    }
}

public enum PortionUnit: String, Equatable, Sendable {
    case g
    case ml
    case serving
    case piece
}

public struct RequestedPortion: Equatable, Sendable {
    public var quantity: Double
    public var unit: PortionUnit
    public var grams: Double
    public var portionAssumed: Bool
    public var servingLabel: String?

    public init(
        quantity: Double, unit: PortionUnit, grams: Double, portionAssumed: Bool, servingLabel: String? = nil
    ) {
        self.quantity = quantity
        self.unit = unit
        self.grams = grams
        self.portionAssumed = portionAssumed
        self.servingLabel = servingLabel
    }
}

public struct RequestedAmount: Equatable, Sendable {
    public var quantity: Double
    public var unit: PortionUnit
    public var quantityAssumed: Bool

    public init(quantity: Double, unit: PortionUnit, quantityAssumed: Bool) {
        self.quantity = quantity
        self.unit = unit
        self.quantityAssumed = quantityAssumed
    }
}

public enum FoodOrigin: String, Equatable, Sendable {
    case text
    case photo
}

public struct Estimate: Equatable, Sendable {
    public var name: String
    public var basis: Basis
    public var per100: Nutrients
    public var portionGrams: Double
    public var automatic: Bool
    public var sourcesAsked: Set<ProviderID>
    public var reason: String?

    public init(
        name: String, basis: Basis, per100: Nutrients, portionGrams: Double,
        automatic: Bool, sourcesAsked: Set<ProviderID>, reason: String? = nil
    ) {
        self.name = name
        self.basis = basis
        self.per100 = per100
        self.portionGrams = portionGrams
        self.automatic = automatic
        self.sourcesAsked = sourcesAsked
        self.reason = reason
    }
}

public indirect enum FoodCardState: Equatable, Sendable {
    case proposed
    case alternatives
    case busy
    case estimate
    case error
    case removed(previous: FoodCardState)
    case logged

    public var successors: [FoodCardState] {
        switch self {
        case .proposed: [.logged, .alternatives, .busy, .removed(previous: self)]
        case .alternatives: [.proposed, .logged, .busy, .removed(previous: self)]
        case .busy: [.alternatives, .estimate, .error]
        case .estimate: [.logged, .alternatives, .removed(previous: self)]
        case .error: [.busy, .removed(previous: self)]
        case let .removed(previous): [previous]
        case .logged: []
        }
    }

    public func canMove(to next: FoodCardState) -> Bool {
        successors.contains(next)
    }
}

public struct RequestedFood: Identifiable, Equatable, Sendable {
    public var index: Int
    public var query: String
    public var altQueries: [String]
    public var displayName: String
    public var portion: RequestedPortion?
    public var amount: RequestedAmount?
    public var portionReason: String?
    public var portionFallback: PortionFallback?
    public var meal: MealSlot
    public var day: Date
    public var description: String?
    public var origin: FoodOrigin
    public var candidates: [Candidate]
    public var sourceOutcomes: [ProviderID: SourceOutcome]
    public var chosen: Candidate?
    public var alternativeOrder: [Candidate.ID]
    public var rejectedIds: Set<Candidate.ID>
    public var estimate: Estimate?
    public var state: FoodCardState

    public var id: Int { index }

    public var needsPortion: Bool { portion == nil }

    public func withEditedPortion(_ portion: RequestedPortion) -> RequestedFood {
        var edited = self
        var userPortion = portion
        userPortion.portionAssumed = false
        edited.portion = userPortion
        edited.portionReason = nil
        edited.portionFallback = nil
        return edited
    }

    public init(
        index: Int, query: String, altQueries: [String] = [], displayName: String,
        portion: RequestedPortion? = nil, amount: RequestedAmount? = nil, meal: MealSlot, day: Date,
        description: String? = nil, origin: FoodOrigin, candidates: [Candidate] = [],
        sourceOutcomes: [ProviderID: SourceOutcome] = [:], chosen: Candidate? = nil,
        alternativeOrder: [Candidate.ID] = [], rejectedIds: Set<Candidate.ID> = [],
        estimate: Estimate? = nil, state: FoodCardState = .proposed,
        portionReason: String? = nil, portionFallback: PortionFallback? = nil
    ) {
        self.index = index
        self.query = query
        self.altQueries = altQueries
        self.displayName = displayName
        self.portion = portion
        self.amount = amount
        self.portionReason = portionReason
        self.portionFallback = portionFallback
        self.meal = meal
        self.day = day
        self.description = description
        self.origin = origin
        self.candidates = candidates
        self.sourceOutcomes = sourceOutcomes
        self.chosen = chosen
        self.alternativeOrder = alternativeOrder
        self.rejectedIds = rejectedIds
        self.estimate = estimate
        self.state = state
    }
}

public struct EstimateSnapshot: Equatable, Sendable {
    public let name: String
    public let basis: Basis
    public let per100: Nutrients
    public let portionGrams: Double

    public init(name: String, basis: Basis, per100: Nutrients, portionGrams: Double) {
        self.name = name
        self.basis = basis
        self.per100 = per100
        self.portionGrams = portionGrams
    }
}

public enum EstimateUndo: Equatable, Sendable {
    case created(foodID: UUID)
    case replaced(foodID: UUID, previous: EstimateSnapshot)
}

public struct AssistantRequest: Identifiable, Equatable, Sendable {
    public static let activeWorkBudget: Duration = .seconds(60)

    public let id: UUID
    public var input: AssistantInput?
    public var stage: RequestStage
    public var foods: [RequestedFood]
    public var diaryDay: Date
    public var screenMeal: MealSlot
    public var budgetUsed: Duration
    public var failure: AssistantFailure?
    public var loggedEntryIds: [UUID]
    public var estimateUndo: [EstimateUndo]

    public var hasExhaustedBudget: Bool { budgetUsed >= Self.activeWorkBudget }

    public init(
        id: UUID = UUID(), input: AssistantInput? = nil, stage: RequestStage = .idle,
        foods: [RequestedFood] = [], diaryDay: Date, screenMeal: MealSlot,
        budgetUsed: Duration = .zero, failure: AssistantFailure? = nil,
        loggedEntryIds: [UUID] = [], estimateUndo: [EstimateUndo] = []
    ) {
        self.id = id
        self.input = input
        self.stage = stage
        self.foods = foods
        self.diaryDay = diaryDay
        self.screenMeal = screenMeal
        self.budgetUsed = budgetUsed
        self.failure = failure
        self.loggedEntryIds = loggedEntryIds
        self.estimateUndo = estimateUndo
    }
}
