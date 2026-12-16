import Habits
import NutritionCore
import SwiftData
import SwiftUI

/// Shows an adaptive kcal proposal when the 3-week weight trend departs from the goal rate (FR-018).
/// Nothing changes unless the user taps "Applica". "Ignora" hides the card for 7 days.
struct TargetProposalCard: View {
    @Environment(\.modelContext) private var context
    @State private var proposal: TargetProposal?
    @State private var currentTargets: TargetSet?
    @State private var error: String?
    @State private var hidden = false

    static let ignoreKey = "svotao.targetProposal.ignoredUntil"
    static let ignoreDays = 7

    var body: some View {
        Group {
            if let proposal, let currentTargets, !hidden {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Obiettivo calorie suggerito")
                        .font(.headline)
                    Text(message(for: proposal))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Da \(currentTargets.kcal) a \(proposal.proposedKcal) kcal al giorno.")
                        .font(.subheadline.weight(.medium))
                    if let error {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                    HStack {
                        Button("Ignora", role: .cancel) { ignore() }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button("Applica") { apply(proposal, from: currentTargets) }
                            .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
            }
        }
        .onAppear(perform: reload)
    }

    private var isIgnored: Bool {
        guard let until = UserDefaults.standard.object(forKey: Self.ignoreKey) as? Date else { return false }
        return Date.now < until
    }

    private func message(for proposal: TargetProposal) -> String {
        let observed = String(format: "%+.2f", proposal.observedRateKgPerWeek)
        let goal = String(format: "%+.2f", proposal.goalRateKgPerWeek)
        return String(localized: "Negli ultimi 21 giorni il peso cambia di \(observed) kg a settimana, l'obiettivo è \(goal) kg a settimana.")
    }

    /// Recomputes the proposal from the last 21 days of weights and the current TargetSet.
    private func reload() {
        let now = Date.now
        let calendar = Calendar.current
        let cutoff = calendar.date(byAdding: .day, value: -AdaptiveTargetAdvisor.windowDays, to: now) ?? now
        let weights = (try? context.fetch(FetchDescriptor<WeightLog>(
            predicate: #Predicate { $0.measuredAt >= cutoff }))) ?? []
        let repo = TargetRepository(context: context)
        guard let profile = try? repo.profile(),
            let targets = try? repo.current(on: now)
        else {
            proposal = nil
            currentTargets = nil
            return
        }
        currentTargets = targets
        hidden = isIgnored
        proposal = AdaptiveTargetAdvisor.proposal(
            points: weights.map { WeightPoint(date: $0.measuredAt, kg: $0.kg) },
            currentKcal: targets.kcal,
            goalRateKgPerWeek: Self.goalRate(for: profile),
            now: now, calendar: calendar)
    }

    /// Goal rate in kg/week: negative to lose, positive to gain, zero to maintain.
    static func goalRate(for profile: Profile) -> Double {
        switch Goal(rawValue: profile.goalRaw) ?? .maintain {
        case .lose: -profile.weeklyRateKg
        case .gain: profile.weeklyRateKg
        case .maintain: 0
        }
    }

    /// Saves a new TargetSet from the proposal. Macros keep their proportion to the kcal change.
    private func apply(_ proposal: TargetProposal, from current: TargetSet) {
        let ratio = Double(proposal.proposedKcal) / Double(max(current.kcal, 1))
        func scaled(_ grams: Int) -> Int { Int((Double(grams) * ratio).rounded()) }
        let targets = ComputedTargets(
            kcal: proposal.proposedKcal,
            proteinG: scaled(current.proteinG),
            carbsG: scaled(current.carbsG),
            fatG: scaled(current.fatG),
            bmr: 0, tdee: 0, flooredAt1200: proposal.proposedKcal == AdaptiveTargetAdvisor.kcalFloor)
        do {
            try TargetRepository(context: context).save(
                targets, source: .adaptiveProposal, from: .now,
                belowFloorConfirmed: false, waterMl: current.waterMl)
            error = nil
            reload()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func ignore() {
        let until = Calendar.current.date(byAdding: .day, value: Self.ignoreDays, to: .now) ?? .now
        UserDefaults.standard.set(until, forKey: Self.ignoreKey)
        hidden = true
    }
}
