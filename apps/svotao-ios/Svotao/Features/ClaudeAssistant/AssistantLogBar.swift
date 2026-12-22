import MealAssistant
import SwiftUI

struct AssistantLogBar: View {
    private let session: AssistantSession

    init(session: AssistantSession) {
        self.session = session
    }

    var body: some View {
        if let request = session.request, showsFoods(in: request) {
            actions(for: request)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
        }
    }

    private func showsFoods(in request: AssistantRequest) -> Bool {
        switch request.stage {
        case .proposals:
            true
        case .understanding, .lookingAtPhoto, .searching, .choosing, .decidingPortions, .estimating, .logging:
            session.hasFoodsOnScreen
        default:
            false
        }
    }

    @ViewBuilder
    private func actions(for request: AssistantRequest) -> some View {
        if let food = request.foods.first, request.foods.count == 1 {
            if showsSingleActions(for: food) {
                singleActions(for: food)
            }
        } else {
            registerButton(
                title: multiTitle(for: request),
                accessibilityTitle: multiAccessibilityTitle(for: request),
                accessibilityValue: missingPortionValue(for: request),
                identifier: "assistant.multi.ok",
                isEnabled: canLogMany(request))
        }
    }

    private func showsSingleActions(for food: RequestedFood) -> Bool {
        food.state != .alternatives && food.state != .error
    }

    @ViewBuilder
    private func singleActions(for food: RequestedFood) -> some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                rejectButton(for: food)
                registerSingle(food)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func registerSingle(_ food: RequestedFood) -> some View {
        registerButton(
            title: "Registra",
            accessibilityTitle: "Registra",
            identifier: "assistant.card.\(food.index).ok",
            isEnabled: canLog(food) && food.portion != nil)
    }

    private func rejectButton(for food: RequestedFood) -> some View {
        Button {
            session.reject(food.index)
        } label: {
            Label(.findAlternatives)
                .labelStyle(.iconOnly)
                .frame(minWidth: 28)
                .frame(maxHeight: .infinity)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!canLog(food))
        .accessibilityLabel(Text(SvotaoAction.findAlternatives.title))
        .accessibilityShowsLargeContentViewer()
        .accessibilityIdentifier("assistant.card.\(food.index).no")
    }

    private func canLog(_ food: RequestedFood) -> Bool {
        [FoodCardState.proposed, .estimate].contains(food.state)
    }

    private func canLogMany(_ request: AssistantRequest) -> Bool {
        let remaining = remainingFoods(in: request)
        return !remaining.isEmpty && remaining.allSatisfy { canLog($0) && $0.portion != nil }
    }

    private func missingPortionValue(for request: AssistantRequest) -> String {
        remainingFoods(in: request).contains { $0.portion == nil }
            ? String(localized: "Manca una porzione")
            : ""
    }

    private func multiTitle(for request: AssistantRequest) -> LocalizedStringKey {
        "Registra \(remainingFoods(in: request).count)"
    }

    private func multiAccessibilityTitle(for request: AssistantRequest) -> LocalizedStringKey {
        "Registra \(foodCountTitle(remainingFoods(in: request).count))"
    }

    private func remainingFoods(in request: AssistantRequest) -> [RequestedFood] {
        request.foods.filter { food in
            if case .removed = food.state { return false }
            return true
        }
    }

    private func foodCountTitle(_ count: Int) -> String {
        count == 1 ? "1 alimento" : "\(count) alimenti"
    }

    private func registerButton(
        title: LocalizedStringKey,
        accessibilityTitle: LocalizedStringKey,
        accessibilityValue: String = "",
        identifier: String,
        isEnabled: Bool
    ) -> some View {
        Button {
            session.logAll()
        } label: {
            Label(title, systemImage: "checkmark.circle.fill")
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier(identifier)
    }
}
