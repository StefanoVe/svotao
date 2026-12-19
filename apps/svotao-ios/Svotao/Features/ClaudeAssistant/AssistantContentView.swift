import MealAssistant
import SwiftUI

struct AssistantContentView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appDependencies) private var deps
    @ScaledMetric(relativeTo: .title) private var introTopPadding: CGFloat = 80
    @ScaledMetric(relativeTo: .title) private var introIconSize: CGFloat = 30
    @ScaledMetric(relativeTo: .title) private var introIconFrame: CGFloat = 72
    private let session: AssistantSession
    private let onSearchManually: () -> Void
    private let onSearchManuallyWithText: ((String) -> Void)?

    init(
        session: AssistantSession,
        onSearchManually: @escaping () -> Void,
        onSearchManuallyWithText: ((String) -> Void)? = nil
    ) {
        self.session = session
        self.onSearchManually = onSearchManually
        self.onSearchManuallyWithText = onSearchManuallyWithText
    }

    var body: some View {
        if let request = session.request, isActive(request.stage) {
            VStack(spacing: 14) {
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
        VStack(spacing: 14) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: introIconSize, weight: .semibold))
                .foregroundStyle(.tint)
                .frame(width: introIconFrame, height: introIconFrame)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
        case let .failed(failure):
            AssistantFailureNote(
                failure: failure,
                onRetry: { session.retry() },
                onSearchManually: {
                    session.cancel()
                    onSearchManually()
                },
                onDismiss: { session.cancel() })
        case .understanding, .lookingAtPhoto, .searching, .choosing, .decidingPortions, .estimating, .logging:
            if session.hasFoodsOnScreen {
                VStack(spacing: 14) {
                    proposals(for: request)
                    cancelRow
                }
            } else {
                thinkingRow(for: request.stage)
            }
        case .idle, .closed, .cancelled, .recap:
            EmptyView()
        }
    }

    @ViewBuilder
    private func proposals(for request: AssistantRequest) -> some View {
        if let food = request.foods.first, request.foods.count == 1 {
            VStack(spacing: 14) {
                ProposalCardView(
                    food: food,
                    diaryDay: request.diaryDay,
                    latestDay: latestDay,
                    isDecidingPortion: isDecidingPortion(food, in: request),
                    alternatives: alternatives(for: food),
                    onPortionChange: { session.updatePortion(food.index, $0) },
                    onDayChange: { session.updateDay(food.index, $0) },
                    onPickAlternative: { session.pickAlternative(food.index, $0) },
                    onSearchAgain: { session.searchAgain(food.index, refine: $0) },
                    onEstimateAnyway: { session.estimate(food.index) },
                    onManualSearch: { searchManually(for: food) },
                    onRetry: { session.retryFood(food.index) })
                if isBusy(food) {
                    GroupedSection {
                        FoodBusyIndicator(index: food.index, label: thinkingLabel(for: request.stage))
                    }
                    .padding(.horizontal, 16)
                }
            }
        } else {
            MultiFoodRecapView(
                foods: request.foods,
                diaryDay: request.diaryDay,
                latestDay: latestDay,
                busyLabel: thinkingLabel(for: request.stage),
                busyFoodIndices: Set(request.foods.filter { isBusy($0) }.map(\.index)),
                decidingPortionIndices: Set(request.foods.filter { isDecidingPortion($0, in: request) }.map(\.index)),
                alternativesByFood: alternativesByFood(for: request.foods),
                onPortionChange: { session.updatePortion($0, $1) },
                onDayChange: { session.updateDay($0, $1) },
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

    private func isBusy(_ food: RequestedFood) -> Bool {
        food.state == .busy
    }

    private func isDecidingPortion(_ food: RequestedFood, in request: AssistantRequest) -> Bool {
        request.stage == .decidingPortions && food.portion == nil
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
            cancelButton
        }
        .padding(.horizontal, 16)
    }

    private func thinkingRow(for stage: RequestStage) -> some View {
        GroupedSection {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    thinkingIndicator
                    thinkingText(for: stage)
                    cancelButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        thinkingIndicator
                        thinkingText(for: stage)
                    }
                    cancelButton
                }
            }
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    private func thinkingText(for stage: RequestStage) -> some View {
        Text(thinkingLabel(for: stage))
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("assistant.thinking")
    }

    private var cancelButton: some View {
        Button("Annulla") { session.cancel() }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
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
        case .decidingPortions:
            return "Decido le porzioni…"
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
