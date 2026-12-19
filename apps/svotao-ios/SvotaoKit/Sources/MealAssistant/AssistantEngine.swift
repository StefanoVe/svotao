import FoodLookup
import Foundation
import NutritionCore

struct FoodSearcher: Sendable {
    private static let stages: [Set<ProviderID>] = [[.library, .yazio], [.openFoodFacts]]

    private let search: OneShotSearch

    init(search: OneShotSearch) {
        self.search = search
    }

    func find(_ food: RequestedFood) async -> RequestedFood {
        var found = await lookup(food.query)
        for alternative in food.altQueries where found.rows.isEmpty {
            found = Self.combined(found, await lookup(alternative))
        }
        var result = food
        result.candidates = found.rows
        result.sourceOutcomes = found.outcomes
        return result
    }

    private func lookup(_ query: String) async -> OneShotResult {
        await search.search(query, stages: Self.stages) { CandidateSelector.isDecisive(among: $0, query: query) }
    }

    private static func combined(_ first: OneShotResult, _ second: OneShotResult) -> OneShotResult {
        OneShotResult(
            rows: first.rows + second.rows,
            outcomes: first.outcomes.merging(second.outcomes) { previous, next in
                if case .answered = previous {
                    return next
                }
                return previous
            })
    }
}

private enum EngineLimits {
    static let parallelSearches = 3
    static let answerAttempts = 2
}

public enum PhotoRoute: Equatable, Sendable {
    case barcode(digits: String?)
    case nutritionTable
}

@MainActor
public final class AssistantEngine<Time: Clock<Duration>> {
    public private(set) var request: AssistantRequest?
    public private(set) var photoRoute: PhotoRoute?
    public var stageObserver: ((RequestStage) -> Void)?

    private let availability: AssistantAvailability
    private let makeClient: () -> BridgeClient
    private let searcher: FoodSearcher
    private let clock: Time
    private let calendar: Calendar
    private let now: () -> Date
    private var task: Task<Void, Never>?

    public init(
        availability: AssistantAvailability,
        makeClient: @escaping () -> BridgeClient,
        search: OneShotSearch,
        clock: Time,
        calendar: Calendar,
        now: @escaping () -> Date
    ) {
        self.availability = availability
        self.makeClient = makeClient
        self.searcher = FoodSearcher(search: search)
        self.clock = clock
        self.calendar = calendar
        self.now = now
    }

    @discardableResult
    public func start(text: String, diaryDay: Date, screenMeal: MealSlot) -> Task<Void, Never> {
        begin(.text(text), diaryDay: diaryDay, screenMeal: screenMeal)
    }

    @discardableResult
    public func start(photo: EncodedPhoto, note: String?, diaryDay: Date, screenMeal: MealSlot) -> Task<Void, Never> {
        begin(.photo(photo, note: note), diaryDay: diaryDay, screenMeal: screenMeal)
    }

    private func begin(_ input: AssistantInput, diaryDay: Date, screenMeal: MealSlot) -> Task<Void, Never> {
        cancel()
        let next = AssistantRequest(input: input, diaryDay: diaryDay, screenMeal: screenMeal)
        request = next
        photoRoute = nil
        guard availability == .available else {
            terminate(next.id, with: availability == .notConfigured ? .unauthorized : .unreachable)
            return Task {}
        }
        let client = makeClient()
        let started = Task { await run(next.id, input: input, client: client) }
        task = started
        return started
    }

    public func cancel() {
        task?.cancel()
        task = nil
        guard let current = request, current.stage.canMove(to: .cancelled) else { return }
        update(current.id) { request in
            request.stage = .cancelled
            request.input = nil
        }
    }

    public var canConfirmFoods: Bool {
        let kept = request?.foods.filter { !Self.isRemoved($0.state) } ?? []
        return !kept.isEmpty && kept.allSatisfy { $0.state == .proposed || $0.state == .estimate }
    }

    public func alternatives(forFood foodIndex: Int) -> [Candidate] {
        guard let food = request?.foods.first(where: { $0.index == foodIndex }) else { return [] }
        return CandidateSelector.alternatives(for: food)
    }

    @discardableResult
    public func reject(foodIndex: Int) -> Bool {
        moveFood(foodIndex, to: .alternatives) { food in
            if let chosen = food.chosen {
                food.rejectedIds.insert(chosen.id)
            }
            food.chosen = nil
            food.estimate = nil
        }
    }

    @discardableResult
    public func pickAlternative(foodIndex: Int, candidateId: Candidate.ID) -> Bool {
        guard let candidate = alternatives(forFood: foodIndex).first(where: { $0.id == candidateId }) else {
            return false
        }
        return moveFood(foodIndex, to: .proposed) { food in
            food.chosen = candidate
            food.estimate = nil
            food.portion = PortionResolver.resolve(food.portion, candidate: candidate)
        }
    }

    @discardableResult
    public func remove(foodIndex: Int) -> Bool {
        guard let count = request?.foods.count, count > 1, let state = foodState(foodIndex) else { return false }
        return moveFood(foodIndex, to: .removed(previous: state))
    }

    @discardableResult
    public func restore(foodIndex: Int) -> Bool {
        guard case let .removed(previous)? = foodState(foodIndex) else { return false }
        return moveFood(foodIndex, to: previous)
    }

    @discardableResult
    public func searchAgain(foodIndex: Int, refine: String?) -> Task<Void, Never> {
        guard let current = request, current.stage == .proposals,
              let food = current.foods.first(where: { $0.index == foodIndex }),
              [.alternatives, .error].contains(food.state)
        else { return Task {} }
        update(current.id) { request in
            request.stage = .searching
            setFoodState(.busy, at: foodIndex, in: &request)
        }
        let started = Task { await rerunSearch(current.id, foodIndex: foodIndex, refine: refine) }
        task = started
        return started
    }

    private func run(_ id: UUID, input: AssistantInput, client: BridgeClient) async {
        do {
            switch input {
            case let .text(text):
                try await runText(id, text, client)
            case let .photo(photo, note: note):
                try await runPhoto(id, photo, note: note, client)
            }
        } catch {
            guard let failure = Self.failure(for: error) else { return }
            fail(id, with: failure)
        }
    }

    private func runText(_ id: UUID, _ text: String, _ client: BridgeClient) async throws {
        move(id, to: .understanding)
        let interpretation = try await answer(id, client, AssistantPrompts.interpretRequest(text: text)) {
            try AssistantAnswers.interpret($0)
        }
        guard case let .foods(interpreted) = interpretation else {
            fail(id, with: .noFood)
            return
        }
        try await resolve(
            id, client, foods: interpreted, origin: .text, descriptions: [], context: .request(text))
    }

    private func runPhoto(_ id: UUID, _ photo: EncodedPhoto, note: String?, _ client: BridgeClient) async throws {
        move(id, to: .lookingAtPhoto)
        let described = try await answer(id, client, AssistantPrompts.describeRequest(photo: photo, note: note)) {
            try AssistantAnswers.describe($0)
        }
        update(id) { $0.input = nil }
        switch described.kind {
        case .barcode:
            switchRoute(id, to: .barcode(digits: described.barcode))
        case .nutritionTable:
            switchRoute(id, to: .nutritionTable)
        case .food:
            guard !described.foods.isEmpty else {
                fail(id, with: .noFood)
                return
            }
            let descriptions = described.foods.enumerated().map {
                FoodDescription(foodIndex: $0.offset, text: $0.element.description)
            }
            try await resolve(
                id, client, foods: described.foods.map(\.food), origin: .photo, descriptions: descriptions,
                context: .descriptions(descriptions))
        }
    }

    private func resolve(
        _ id: UUID, _ client: BridgeClient, foods interpreted: [InterpretedFood], origin: FoodOrigin,
        descriptions: [FoodDescription], context: ChooseContext
    ) async throws {
        let claims = interpreted.map(Self.claim(for:))
        var foods = plannedFoods(interpreted, origin: origin, descriptions: descriptions)
        update(id) { $0.foods = foods }

        move(id, to: .searching)
        foods = try await searchFoods(id, foods)

        var pending: [ChooseFood] = []
        var unmatched: [Int] = []
        for position in foods.indices {
            switch CandidateSelector.decide(for: foods[position]) {
            case let .decided(candidate):
                foods[position].chosen = candidate
            case let .needsChoice(options):
                pending.append(
                    ChooseFood(
                        foodIndex: foods[position].index, displayName: foods[position].displayName,
                        query: foods[position].query, rejectedIds: [], candidates: options))
            case .noUsableCandidate:
                unmatched.append(position)
            }
        }

        if !pending.isEmpty {
            move(id, to: .choosing)
            let choices = try await answer(
                id, client, AssistantPrompts.chooseRequest(context: context, foods: pending)
            ) {
                try AssistantAnswers.choices($0, for: pending)
            }
            apply(choices, to: &foods, pending: pending)
        }

        for position in foods.indices {
            foods[position].portion = PortionResolver.resolve(claims[position], candidate: foods[position].chosen)
            foods[position].state = foods[position].chosen == nil ? .error : .proposed
        }
        await estimateUnmatched(id, client, foods: &foods, positions: unmatched)
        finish(id, foods: foods)
    }

    private func estimateUnmatched(
        _ id: UUID, _ client: BridgeClient, foods: inout [RequestedFood], positions: [Int]
    ) async {
        let eligible = positions.filter { Self.answeredEverySourceAsked(foods[$0]) }
        guard !eligible.isEmpty else { return }
        move(id, to: .estimating)
        for position in eligible {
            Self.advance(&foods[position], to: .busy)
            let estimate = await estimateRound(id, client, food: foods[position], automatic: true)
            foods[position].estimate = estimate
            Self.advance(&foods[position], to: estimate == nil ? .error : .estimate)
        }
    }

    private func estimateRound(
        _ id: UUID, _ client: BridgeClient, food: RequestedFood, automatic: Bool
    ) async -> Estimate? {
        do {
            let reply = try await answer(id, client, AssistantPrompts.estimateRequest(food: food)) {
                try AssistantAnswers.estimate($0)
            }
            return Estimate(
                name: reply.name, basis: reply.basis, per100: reply.per100, portionGrams: reply.portionGrams,
                automatic: automatic, sourcesAsked: Self.askedSources(food))
        } catch {
            return nil
        }
    }

    @discardableResult
    public func estimate(foodIndex: Int) -> Task<Void, Never> {
        guard let current = request, current.stage == .proposals,
              let food = current.foods.first(where: { $0.index == foodIndex }),
              [.proposed, .alternatives, .error].contains(food.state),
              beginEstimate(current.id, foodIndex: foodIndex)
        else { return Task {} }
        let started = Task { await runEstimate(current.id, foodIndex: foodIndex) }
        task = started
        return started
    }

    private func beginEstimate(_ id: UUID, foodIndex: Int) -> Bool {
        var began = false
        update(id) { request in
            guard request.stage.canMove(to: .estimating),
                  let position = request.foods.firstIndex(where: { $0.index == foodIndex }),
                  request.foods[position].state.canMove(to: .busy)
            else { return }
            request.stage = .estimating
            request.foods[position].state = .busy
            began = true
        }
        return began
    }

    private static func advance(_ food: inout RequestedFood, to next: FoodCardState) {
        if food.state.canMove(to: next) {
            food.state = next
        }
    }

    private func runEstimate(_ id: UUID, foodIndex: Int) async {
        guard let current = request, current.id == id,
              let food = current.foods.first(where: { $0.index == foodIndex })
        else { return }
        let client = makeClient()
        let estimate = await estimateRound(id, client, food: food, automatic: false)
        commitEstimate(id, foodIndex: foodIndex, estimate)
    }

    private func commitEstimate(_ id: UUID, foodIndex: Int, _ estimate: Estimate?) {
        update(id) { current in
            guard current.stage.canMove(to: .proposals),
                  let position = current.foods.firstIndex(where: { $0.index == foodIndex })
            else { return }
            if let estimate {
                current.foods[position].estimate = estimate
                current.foods[position].state = .estimate
            } else {
                current.foods[position].state = .error
            }
            current.stage = .proposals
        }
    }

    private static func answeredEverySourceAsked(_ food: RequestedFood) -> Bool {
        let outcomes = food.sourceOutcomes.values.filter { $0 != .disabled }
        return !outcomes.isEmpty && outcomes.allSatisfy { !isUnanswered($0) }
    }

    private static func askedSources(_ food: RequestedFood) -> Set<ProviderID> {
        Set(food.sourceOutcomes.filter { $0.value != .disabled }.keys)
    }

    private func rerunSearch(_ id: UUID, foodIndex: Int, refine: String?) async {
        guard let current = request, current.id == id,
              let food = current.foods.first(where: { $0.index == foodIndex })
        else { return }
        let client = makeClient()
        let prompt = AssistantPrompts.requeryRequest(
            context: requeryContext(current), food: food.displayName, refine: refine,
            rejectedNames: food.candidates.filter { food.rejectedIds.contains($0.id) }.map(Self.label(for:)))
        do {
            let rephrased = try await answer(id, client, prompt) { try AssistantAnswers.requery($0) }
            var refined = food
            refined.query = rephrased.query
            refined.altQueries = rephrased.altQueries
            let searched = try await charged(id) { await searcher.find(refined) }
            commitRerun(id, foodIndex: foodIndex, Self.replacingSearch(of: food, with: searched))
        } catch BridgeError.cancelled {
            return
        } catch {
            commitRerun(id, foodIndex: foodIndex, nil)
        }
    }

    private func commitRerun(_ id: UUID, foodIndex: Int, _ replacement: RequestedFood?) {
        update(id) { current in
            guard current.stage.canMove(to: .proposals),
                  let position = current.foods.firstIndex(where: { $0.index == foodIndex })
            else { return }
            if let replacement {
                current.foods[position] = replacement
            } else {
                current.foods[position].state = .error
            }
            current.stage = .proposals
        }
    }

    private func requeryContext(_ current: AssistantRequest) -> ChooseContext {
        if case let .text(text)? = current.input {
            return .request(text)
        }
        let descriptions = current.foods.compactMap { food in
            food.description.map { FoodDescription(foodIndex: food.index, text: $0) }
        }
        return .descriptions(descriptions)
    }

    private static func replacingSearch(of food: RequestedFood, with searched: RequestedFood) -> RequestedFood {
        var result = food
        result.query = searched.query
        result.altQueries = searched.altQueries
        result.candidates = searched.candidates.filter { !food.rejectedIds.contains($0.id) }
            + food.candidates.filter { food.rejectedIds.contains($0.id) }
        result.sourceOutcomes = searched.sourceOutcomes
        result.chosen = nil
        result.estimate = nil
        result.alternativeOrder = []
        let failed = searched.sourceOutcomes.values.contains(where: Self.isUnanswered)
        result.state = failed ? .error : .alternatives
        return result
    }

    private static func isUnanswered(_ outcome: SourceOutcome) -> Bool {
        switch outcome {
        case .failed, .noBudget: true
        case .answered, .disabled: false
        }
    }

    private static func label(for candidate: Candidate) -> String {
        [candidate.name, candidate.brand ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func isRemoved(_ state: FoodCardState) -> Bool {
        if case .removed = state {
            return true
        }
        return false
    }

    private func foodState(_ foodIndex: Int) -> FoodCardState? {
        request?.foods.first { $0.index == foodIndex }?.state
    }

    private func moveFood(
        _ foodIndex: Int, to next: FoodCardState, change: (inout RequestedFood) -> Void = { _ in }
    ) -> Bool {
        guard var current = request, current.stage == .proposals,
              let position = current.foods.firstIndex(where: { $0.index == foodIndex }),
              current.foods[position].state.canMove(to: next)
        else { return false }
        change(&current.foods[position])
        current.foods[position].state = next
        request = current
        return true
    }

    private func setFoodState(_ state: FoodCardState, at foodIndex: Int, in request: inout AssistantRequest) {
        guard let position = request.foods.firstIndex(where: { $0.index == foodIndex }) else { return }
        request.foods[position].state = state
    }

    private func switchRoute(_ id: UUID, to route: PhotoRoute) {
        guard isActive(id) else { return }
        photoRoute = route
        update(id) { current in
            current.stage = .cancelled
            current.input = nil
        }
    }

    private func plannedFoods(
        _ interpreted: [InterpretedFood], origin: FoodOrigin, descriptions: [FoodDescription]
    ) -> [RequestedFood] {
        guard let current = request else { return [] }
        let today = now()
        return interpreted.enumerated().map { index, item in
            RequestedFood(
                index: index, query: item.query, altQueries: item.altQueries, displayName: item.displayName,
                portion: PortionResolver.resolve(Self.claim(for: item), candidate: nil),
                meal: item.meal ?? current.screenMeal,
                day: DayResolver(calendar: calendar, now: today).resolve(item.day, diaryDay: current.diaryDay),
                description: descriptions.first { $0.foodIndex == index }?.text,
                origin: origin)
        }
    }

    private func searchFoods(_ id: UUID, _ foods: [RequestedFood]) async throws -> [RequestedFood] {
        var searched: [RequestedFood] = []
        for batchStart in stride(from: 0, to: foods.count, by: EngineLimits.parallelSearches) {
            let batch = Array(foods[batchStart..<min(batchStart + EngineLimits.parallelSearches, foods.count)])
            let searcher = searcher
            let results = try await charged(id) {
                await withTaskGroup(of: RequestedFood.self) { group in
                    for food in batch {
                        group.addTask { await searcher.find(food) }
                    }
                    var collected: [RequestedFood] = []
                    for await result in group {
                        collected.append(result)
                    }
                    return collected
                }
            }
            searched += results
        }
        return searched.sorted { $0.index < $1.index }
    }

    private func answer<T>(
        _ id: UUID, _ client: BridgeClient, _ prompt: BridgeChatRequest, parse: (String) throws -> T
    ) async throws -> T {
        for attempt in 0..<EngineLimits.answerAttempts {
            let text = try await ask(id, client, attempt == 0 ? prompt : AssistantPrompts.afterInvalidAnswer(prompt))
            if let value = try? parse(text) {
                return value
            }
        }
        throw BridgeError.failed
    }

    private func ask(_ id: UUID, _ client: BridgeClient, _ prompt: BridgeChatRequest) async throws -> String {
        let remaining = remainingBudget(for: id)
        guard remaining > .zero else { throw BridgeError.unreachable }
        return try await charged(id) {
            try await client.chat(prompt, budget: remaining)
        }
    }

    private func charged<T>(_ id: UUID, _ work: () async throws -> T) async throws -> T {
        let started = clock.now
        defer { charge(id, started.duration(to: clock.now)) }
        let value = try await work()
        guard isActive(id) else { throw BridgeError.cancelled }
        return value
    }

    private func remainingBudget(for id: UUID) -> Duration {
        guard let current = request, current.id == id else { return .zero }
        return max(.zero, AssistantRequest.activeWorkBudget - current.budgetUsed)
    }

    private func apply(_ choices: [FoodChoice], to foods: inout [RequestedFood], pending: [ChooseFood]) {
        for choice in choices {
            guard
                let position = foods.firstIndex(where: { $0.index == choice.foodIndex }),
                let options = pending.first(where: { $0.foodIndex == choice.foodIndex })?.sentCandidates
            else { continue }
            foods[position].chosen = CandidateSelector.accept(claudeChoice: choice.candidateId, from: options)
            foods[position].alternativeOrder = choice.alternativeIds
        }
    }

    private func finish(_ id: UUID, foods: [RequestedFood]) {
        update(id) { current in
            guard current.stage.canMove(to: .proposals) else { return }
            current.foods = foods
            current.stage = .proposals
        }
    }

    private func move(_ id: UUID, to next: RequestStage) {
        update(id) { current in
            if current.stage.canMove(to: next) {
                current.stage = next
            }
        }
    }

    private func fail(_ id: UUID, with failure: AssistantFailure) {
        guard isActive(id) else { return }
        terminate(id, with: failure)
    }

    private func terminate(_ id: UUID, with failure: AssistantFailure) {
        update(id) { current in
            current.stage = .failed(failure)
            current.failure = failure
            current.input = nil
        }
    }

    private func charge(_ id: UUID, _ elapsed: Duration) {
        update(id) { $0.budgetUsed += elapsed }
    }

    private func isActive(_ id: UUID) -> Bool {
        guard let current = request, current.id == id else { return false }
        return current.stage.isActive
    }

    private func update(_ id: UUID, _ change: (inout AssistantRequest) -> Void) {
        guard var current = request, current.id == id else { return }
        let previous = current.stage
        change(&current)
        request = current
        if current.stage != previous {
            stageObserver?(current.stage)
        }
    }

    private static func claim(for item: InterpretedFood) -> RequestedPortion {
        let isMassOrVolume = item.unit == .g || item.unit == .ml
        return RequestedPortion(
            quantity: isMassOrVolume ? item.grams : (item.quantity ?? 1), unit: item.unit, grams: item.grams,
            portionAssumed: item.portionAssumed)
    }

    private static func failure(for error: any Error) -> AssistantFailure? {
        guard let bridgeError = error as? BridgeError else { return .failed }
        switch bridgeError {
        case .unreachable: return .unreachable
        case .unauthorized: return .unauthorized
        case .failed: return .failed
        case .cancelled: return nil
        }
    }
}
