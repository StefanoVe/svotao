import SwiftUI

struct SettingsTargetsCard: View {
    let target: TargetSet?

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 88
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    textBlock
                    ring
                }
            } else {
                HStack(alignment: .center, spacing: 16) {
                    textBlock
                    Spacer(minLength: 0)
                    ring
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var segments: [GaugeSegment] {
        guard let target else { return [] }
        return MacroSplit(kcalTarget: target.kcal, proteinG: target.proteinG, carbsG: target.carbsG, fatG: target.fatG).segments
    }

    private var ring: some View {
        let size = min(ringSize, 120)
        return SegmentedGaugeRing(segments: segments, lineWidth: 12) {
            GaugeIcon(systemName: "target", foreground: Color(.systemBackground), background: .primary, size: size * 0.4)
        }
        .frame(width: size, height: size)
    }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Obiettivi giornalieri")
                .font(.headline)
            amountView
            if let target {
                Text(sourceName(for: target))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var amountView: some View {
        if let target {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(target.kcal, format: .number)
                    .font(.largeTitle.bold())
                Text(" kcal")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
        } else {
            Text("Completa il profilo per vedere gli obiettivi.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var accessibilityText: String {
        guard let target else {
            return String(localized: "Obiettivi, completa il profilo per vedere gli obiettivi.")
        }
        return String(localized: "Obiettivi, \(target.kcal.formatted()) kcal, \(sourceName(for: target))")
    }

    private func sourceName(for target: TargetSet) -> String {
        switch target.source {
        case .computed: String(localized: "Calcolo automatico")
        case .manual: String(localized: "Manuale")
        case .adaptiveProposal: String(localized: "Proposta adattiva")
        }
    }
}
