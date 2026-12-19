import MealAssistant
import SwiftUI

struct AssistantContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appDependencies) private var deps
    @ScaledMetric(relativeTo: .title) private var introTopPadding: CGFloat = 80
    private let session: AssistantSession
    private let onSearchManually: () -> Void
    private let onSearchManuallyWithText: ((String) -> Void)?
    private let onAddMore: () -> Void
    private let onDone: () -> Void

    init(
        session: AssistantSession,
        onSearchManually: @escaping () -> Void,
        onSearchManuallyWithText: ((String) -> Void)? = nil,
        onAddMore: @escaping () -> Void,
        onDone: @escaping () -> Void
    ) {
        self.session = session
        self.onSearchManually = onSearchManually
        self.onSearchManuallyWithText = onSearchManuallyWithText
        self.onAddMore = onAddMore
        self.onDone = onDone
    }

    var body: some View {
        if let request = session.request, isActive(request.stage) {
            VStack(spacing: 12) {
                content(for: request)
            }
        } else {
            intro
        }
    }

    private func isActive(_ stage: RequestStage) -> Bool {
        switch stage {
        case .idle, .closed, .cancelled: false
        default: true
        }
    }

    private var intro: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Chiedi a Claude")
                .font(.title2.bold())
            Text("Scrivi cosa hai mangiato, per esempio «due uova e un caffè», oppure scatta una foto.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.top, introTopPadding)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("assistant.intro")
    }

    @ViewBuilder
    private func content(for request: AssistantRequest) -> some View {
        switch request.stage {
        case .proposals:
            proposals(for: request)
        case .recap:
            LoggedRecapView(
                items: session.recapItems,
                kcalLeftDays: session.kcalLeftDays,
                onUndo: { session.undoRecap() },
                onAddMore: {
                    session.cancel()
                    onAddMore()
                },
                onDone: onDone)
        case let .failed(failure):
            AssistantFailureNote(
                failure: failure,
                onRetry: { session.retry() },
                onSearchManually: {
                    session.cancel()
                    onSearchManually()
                },
                onDismiss: { session.cancel() })
        case .understanding, .lookingAtPhoto, .searching, .choosing, .estimating, .logging:
            if session.hasFoodsOnScreen {
                VStack(spacing: 12) {
                    proposals(for: request)
                    cancelRow
                }
            } else {
                thinkingRow(for: request.stage)
            }
        case .idle, .closed, .cancelled:
            EmptyView()
        }
    }

    @ViewBuilder
    private func proposals(for request: AssistantRequest) -> some View {
        if let food = request.foods.first, request.foods.count == 1 {
            VStack(spacing: 12) {
                ProposalCardView(
                    food: food,
                    diaryDay: request.diaryDay,
                    latestDay: latestDay,
                    alternatives: alternatives(for: food),
                    onPortionChange: { session.updatePortion(food.index, $0) },
                    onMealChange: { session.updateMeal(food.index, $0) },
                    onDayChange: { session.updateDay(food.index, $0) },
                    onLog: { session.logAll() },
                    onReject: { session.reject(food.index) },
                    onPickAlternative: { session.pickAlternative(food.index, $0) },
                    onSearchAgain: { session.searchAgain(food.index, refine: $0) },
                    onEstimateAnyway: { session.estimate(food.index) },
                    onManualSearch: { searchManually(for: food) },
                    onRetry: { session.retryFood(food.index) })
                if food.state == .busy {
                    FoodBusyIndicator(index: food.index, label: thinkingLabel(for: request.stage))
                        .padding(.horizontal, 30)
                }
            }
        } else {
            MultiFoodRecapView(
                foods: request.foods,
                diaryDay: request.diaryDay,
                latestDay: latestDay,
                busyLabel: thinkingLabel(for: request.stage),
                alternativesByFood: alternativesByFood(for: request.foods),
                onPortionChange: { session.updatePortion($0, $1) },
                onMealChange: { session.updateMeal($0, $1) },
                onDayChange: { session.updateDay($0, $1) },
                onLog: { session.logAll() },
                onReject: { session.reject($0) },
                onRemove: { session.remove($0) },
                onRestore: { session.restore($0) },
                onPickAlternative: { session.pickAlternative($0, $1) },
                onSearchAgain: { session.searchAgain($0, refine: $1) },
                onEstimateAnyway: { session.estimate($0) },
                onManualSearch: { index in
                    guard let food = request.foods.first(where: { $0.index == index }) else { return }
                    searchManually(for: food)
                },
                onRetry: { session.retryFood($0) })
        }
    }

    private func alternatives(for food: RequestedFood) -> [Candidate] {
        food.state == .alternatives ? session.alternatives(forFood: food.index) : []
    }

    private func alternativesByFood(for foods: [RequestedFood]) -> [Int: [Candidate]] {
        Dictionary(
            uniqueKeysWithValues: foods.filter { $0.state == .alternatives }.map {
                ($0.index, session.alternatives(forFood: $0.index))
            })
    }

    private func searchManually(for food: RequestedFood) {
        let text = food.query
        session.cancel()
        if let onSearchManuallyWithText {
            onSearchManuallyWithText(text)
        } else {
            onSearchManually()
        }
    }

    private var cancelRow: some View {
        HStack {
            Spacer(minLength: 0)
            Button("Annulla") { session.cancel() }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityIdentifier("assistant.cancel")
        }
        .padding(.horizontal, 16)
    }

    private func thinkingRow(for stage: RequestStage) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                thinkingIndicator
                thinkingText(for: stage)
                cancelButton
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    thinkingIndicator
                    thinkingText(for: stage)
                }
                cancelButton
            }
        }
        .padding(14)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    private func thinkingText(for stage: RequestStage) -> some View {
        Text(thinkingLabel(for: stage))
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("assistant.thinking")
    }

    private var cancelButton: some View {
        Button("Annulla") { session.cancel() }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)
            .accessibilityIdentifier("assistant.cancel")
    }

    @ViewBuilder
    private var thinkingIndicator: some View {
        if reduceMotion {
            Image(systemName: "ellipsis")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        } else {
            ProgressView()
                .accessibilityHidden(true)
        }
    }

    private func thinkingLabel(for stage: RequestStage) -> LocalizedStringResource {
        switch stage {
        case .lookingAtPhoto:
            return "Guardo la foto…"
        case .searching:
            if deps.yazioSearchEnabled {
                return "Cerco su YAZIO e Open Food Facts…"
            }
            return "Cerco su Open Food Facts…"
        case .choosing:
            return "Scelgo il prodotto…"
        case .estimating:
            return "Preparo la stima…"
        default:
            return "Capisco la richiesta…"
        }
    }

    private var latestDay: Date {
        Day.today()
    }
}
