import NutritionCore
import SwiftData
import SwiftUI

/// The Diary's water card for one day (003 US5, T048, R10; FR-022, FR-031, FR-032).
///
/// It reads only the water logs of `day` through `DiaryFetch.water(on:)`, a bounded day-range query (R4).
/// The total is the same sum `DaySummary.waterMl` uses, so the card and the summary agree. `targetMl` is
/// `DaySummary.waterTargetMl`.
///
/// Logging is unchanged from `WaterCard` in `DiaryComponents.swift`: "+250 ml" calls
/// `DiaryRepository.logWater(ml:day:origin: .manual)` at once, and the custom button opens the alert
/// "Acqua (ml)", where a valid integer is logged with "Aggiungi" and "Annulla" closes it.
struct WaterCardView: View {
    let day: Date
    let targetMl: Int

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var logs: [WaterLog]
    @State private var customMl = ""
    @State private var showingCustom = false

    init(day: Date, targetMl: Int) {
        self.day = day
        self.targetMl = targetMl
        _logs = Query(DiaryFetch.water(on: day))
    }

    /// Millilitres logged on `day`, summed as in `DaySummary.make`.
    private var totalMl: Int {
        logs.reduce(0) { $0 + $1.ml }
    }

    /// Same rule as `DaySummary.waterFill`: `min(waterMl / max(target, 1), 1)`.
    private var fill: Double {
        min(Double(totalMl) / Double(max(targetMl, 1)), 1)
    }

    var body: some View {
        Group {
            if dynamicTypeSize >= .accessibility1 {
                VStack(alignment: .leading, spacing: 12) {
                    summary
                    controls
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    summary
                    Spacer(minLength: 8)
                    controls
                }
            }
        }
        .alert(String(localized: "diary.water.customTitle", defaultValue: "Acqua (ml)"), isPresented: $showingCustom) {
            TextField("ml", text: $customMl).keyboardType(.numberPad)
            Button(String(localized: "diary.water.customAdd", defaultValue: "Aggiungi")) {
                if let ml = Int(customMl) { add(ml) }
                customMl = ""
            }
            Button(String(localized: "diary.common.cancel", defaultValue: "Annulla"), role: .cancel) {}
        }
    }

    /// The quick-add and custom buttons, in a row (or a column at accessibility sizes, N1, so "Altro" gets the full width).
    @ViewBuilder
    private var controls: some View {
        if dynamicTypeSize >= .accessibility1 {
            VStack(alignment: .leading, spacing: 8) {
                quickAddButton
                customButton
            }
        } else {
            HStack(alignment: .center, spacing: 8) {
                quickAddButton
                customButton
            }
        }
    }

    /// The custom-amount button. Its title is the visible "Altro"; VoiceOver reads the custom label. Voice Control
    /// accepts either the visible title or the spoken label (N6).
    private var customButton: some View {
        SvotaoButton(.more) { showingCustom = true }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(String(localized: "diary.water.customLabel", defaultValue: "Quantità personalizzata"))
            .accessibilityInputLabels([
                String(localized: SvotaoAction.more.title),
                String(localized: "diary.water.customLabel", defaultValue: "Quantità personalizzata"),
            ])
            .accessibilityIdentifier("diary.water.custom")
    }

    /// Visible as "+" and a full glass icon (adds 250 ml); VoiceOver reads "Aggiungi 250 ml".
    private var quickAddButton: some View {
        Button { add(250) } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                Image("foodicon-glass-water")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 18)
            }
            .fixedSize()
            .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(String(localized: "Aggiungi 250 ml"))
        .accessibilityIdentifier("diary.water.add250")
    }

    /// The icon, the title, the amount and the bar. VoiceOver reads them as one element.
    private var summary: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.title3)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "diary.water.title", defaultValue: "Acqua"))
                    .font(.subheadline.weight(.semibold))
                Text("\(totalMl, format: .number) / \(targetMl, format: .number) ml")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                GlassProgressBar(value: fill)
                    .animation(reduceMotion ? nil : .smooth, value: fill)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Acqua, \(totalMl) su \(targetMl) millilitri"))
        .accessibilityIdentifier("diary.water")
    }

    private func add(_ ml: Int) {
        try? DiaryRepository(context: context).logWater(ml: ml, day: day, origin: .manual)
    }
}

#Preview {
    @Previewable @State var day = Day.start(of: .now)
    List {
        Section {
            WaterCardView(day: day, targetMl: 2000)
        }
    }
    .modelContainer(PersistenceController.makeInMemory())
}
