import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Observation
import SwiftData

@MainActor
@Observable
final class AssistantSession {
    private struct Submission {
        let input: AssistantInput
        let diaryDay: Date
        let screenMeal: MealSlot
    }

    private struct FoodEdit {
        var portion: RequestedPortion?
        var meal: MealSlot?
        var day: Date?
    }

    private(set) var request: AssistantRequest?
    private(set) var hasFoodsOnScreen = false
    private(set) var pendingRoute: PhotoRoute?

    @ObservationIgnored private let dependencies: AppDependencies
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var engine: AssistantEngine<ContinuousClock>?
    @ObservationIgnored private var submission: Submission?
    @ObservationIgnored private var edits: [Int: FoodEdit] = [:]
    @ObservationIgnored private var isDetachedFromEngine = false
    @ObservationIgnored private var logsWhenProposed = false

    init(dependencies: AppDependencies, context: ModelContext) {
        self.dependencies = dependencies
        self.context = context
    }

    var stage: RequestStage? {
        request?.stage
    }

    var isBusy: Bool {
        stage?.isActive ?? false
    }

    var canConfirmFoods: Bool {
        request.map { AssistantEngine<ContinuousClock>.canConfirm(foods: $0.foods) } ?? false
    }

    func alternatives(forFood index: Int) -> [Candidate] {
        engine?.alternatives(forFood: index) ?? []
    }

    func send(text: String, diaryDay: Date, screenMeal: MealSlot) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        start(.text(trimmed), diaryDay: diaryDay, screenMeal: screenMeal)
    }

    func send(photo: EncodedPhoto, note: String?, diaryDay: Date, screenMeal: MealSlot) {
        start(.photo(photo, note: note), diaryDay: diaryDay, screenMeal: screenMeal)
    }

    func retry() {
        guard let submission else { return }
        start(submission.input, diaryDay: submission.diaryDay, screenMeal: submission.screenMeal)
    }

    func retryFood(_ index: Int) {
        searchAgain(index, refine: nil)
    }

    private func start(_ input: AssistantInput, diaryDay: Date, screenMeal: MealSlot) {
        guard !isBusy, let next = dependencies.makeAssistantEngine(context: context) else { return }
        cancel()
        submission = Submission(input: input, diaryDay: diaryDay, screenMeal: screenMeal)
        engine = next
        next.stageObserver = { [weak self] stage in
            self?.engineStageChanged(stage)
        }
        switch input {
        case .text(let text):
            next.start(text: text, diaryDay: diaryDay, screenMeal: screenMeal)
        case .photo(let photo, let note):
            next.start(photo: photo, note: note, diaryDay: diaryDay, screenMeal: screenMeal)
        }
        sync()
    }

    func cancel() {
        engine?.stageObserver = nil
        engine?.cancel()
        pendingRoute = nil
        clearRequest()
    }

    func takePendingRoute() -> PhotoRoute? {
        defer { pendingRoute = nil }
        return pendingRoute
    }

    static func loggableFoods(_ foods: [RequestedFood]) -> [RequestedFood] {
        foods.filter { food in
            if case .removed = food.state {
                return false
            }
            return true
        }
    }

    func reject(_ index: Int) {
        engine?.reject(foodIndex: index)
        edits[index]?.portion = nil
        sync()
    }

    func pickAlternative(_ index: Int, _ candidate: Candidate) {
        guard engine?.pickAlternative(foodIndex: index, candidateId: candidate.id) != nil else { return }
        edits[index]?.portion = nil
        logsWhenProposed = request?.foods.count == 1
        sync()
    }

    func searchAgain(_ index: Int, refine: String?) {
        engine?.searchAgain(foodIndex: index, refine: Self.trimmedOrNil(refine))
        sync()
    }

    func remove(_ index: Int) {
        engine?.remove(foodIndex: index)
        sync()
    }

    func restore(_ index: Int) {
        engine?.restore(foodIndex: index)
        sync()
    }

    func estimate(_ index: Int) {
        engine?.estimate(foodIndex: index)
        sync()
    }

    func updatePortion(_ index: Int, _ portion: RequestedPortion) {
        editFood(index) { $0.portion = portion }
    }

    func updateMeal(_ index: Int, _ meal: MealSlot) {
        editFood(index) { $0.meal = meal }
    }

    func updateDay(_ index: Int, _ day: Date) {
        editFood(index) { $0.day = day }
    }

    func logAll() {
        guard let current = request, current.stage == .proposals, canConfirmFoods else { return }
        let foods = Self.loggableFoods(current.foods)
        guard !foods.isEmpty else { return }
        isDetachedFromEngine = true
        do {
            let result = try AssistantLogger(context: context).log(foods)
            var logged = current
            logged.stage = .recap
            logged.loggedEntryIds = result.entryIds
            logged.estimateUndo = result.estimateUndo
            request = logged
        } catch {
            var failed = current
            failed.stage = .failed(.failed)
            request = failed
        }
    }

    private func engineStageChanged(_ stage: RequestStage) {
        sync()
        guard stage == .proposals, logsWhenProposed else { return }
        logsWhenProposed = false
        logAll()
    }

    private func sync() {
        guard !isDetachedFromEngine, let engine else { return }
        if let route = engine.photoRoute {
            engine.stageObserver = nil
            clearRequest()
            pendingRoute = route
            return
        }
        request = engine.request.map(applyingEdits)
        if request?.stage == .proposals {
            hasFoodsOnScreen = true
        }
    }

    private func clearRequest() {
        engine = nil
        submission = nil
        edits = [:]
        isDetachedFromEngine = false
        logsWhenProposed = false
        hasFoodsOnScreen = false
        request = nil
    }

    private func editFood(_ index: Int, _ change: (inout FoodEdit) -> Void) {
        guard !isDetachedFromEngine else { return }
        var edit = edits[index] ?? FoodEdit()
        change(&edit)
        edits[index] = edit
        sync()
    }

    private func applyingEdits(to current: AssistantRequest) -> AssistantRequest {
        var result = current
        result.foods = current.foods.map { food in
            guard let edit = edits[food.index] else { return food }
            var edited = edit.portion.map { food.withEditedPortion($0) } ?? food
            edited.meal = edit.meal ?? food.meal
            edited.day = edit.day ?? food.day
            return edited
        }
        return result
    }

    private static func trimmedOrNil(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
