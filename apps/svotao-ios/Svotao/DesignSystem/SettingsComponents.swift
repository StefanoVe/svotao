import SwiftUI

extension View {
    func diaryScreenStyle() -> some View {
        listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            .background { DiaryHeaderBackground() }
    }
}

struct SettingsIcon: View {
    let systemImage: String
    var tint: Color = .accentColor

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 36

    var body: some View {
        GaugeIcon(
            systemName: systemImage,
            foreground: tint,
            background: Color(.tertiarySystemFill),
            size: min(size, 56))
            .accessibilityHidden(true)
    }
}

struct SettingsRow: View {
    private let title: LocalizedStringKey
    private let detail: String?
    private let systemImage: String
    private let tint: Color

    init(_ title: LocalizedStringKey, detail: String? = nil, systemImage: String, tint: Color = .accentColor) {
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(systemImage: systemImage, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsActionLabel: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let isDestructive: Bool
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: LocalizedStringKey, systemImage: String, isDestructive: Bool = false) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
    }

    private var titleColor: Color {
        guard isEnabled else { return .secondary }
        return isDestructive ? .red : .primary
    }

    private var iconColor: Color {
        guard isEnabled else { return .secondary }
        return isDestructive ? .red : .accentColor
    }

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(systemImage: systemImage, tint: iconColor)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(titleColor)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct SettingsNotice: View {
    private let message: String
    private let systemImage: String
    private let tint: Color

    init(_ message: String, systemImage: String = "exclamationmark.triangle", tint: Color = Color("Warning")) {
        self.message = message
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(message)
                .foregroundStyle(Color.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsPrimaryButton: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let isDestructive: Bool
    private let action: () -> Void

    init(
        _ title: LocalizedStringKey, systemImage: String, isDestructive: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.action = action
    }

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(isDestructive ? .red : .accentColor)
        .background(Color(.systemGroupedBackground), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

struct WholeNumberField: View {
    private let title: LocalizedStringKey
    @Binding private var value: Int
    @State private var text: String

    private static let maximumDigits = 5

    init(_ title: LocalizedStringKey, value: Binding<Int>) {
        self.title = title
        _value = value
        _text = State(initialValue: String(value.wrappedValue))
    }

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.numberPad)
            .monospacedDigit()
            .onChange(of: text) { _, newText in
                let digits = String(newText.filter(\.isWholeNumber).prefix(Self.maximumDigits))
                if digits != newText { text = digits }
                value = Int(digits) ?? 0
            }
            .onChange(of: value) { _, newValue in
                if (Int(text) ?? 0) != newValue { text = String(newValue) }
            }
    }
}

enum MacroTarget: CaseIterable {
    case protein, carbs, fat

    var color: Color {
        switch self {
        case .protein: Color("RingProtein")
        case .carbs: Color("RingCarbs")
        case .fat: Color("RingFat")
        }
    }

    var symbol: String {
        switch self {
        case .protein: "dumbbell.fill"
        case .carbs: "bolt.fill"
        case .fat: "oval.fill"
        }
    }

    var localizedName: String {
        switch self {
        case .protein: String(localized: "Proteine")
        case .carbs: String(localized: "Carboidrati")
        case .fat: String(localized: "Grassi")
        }
    }

    var kcalPerGram: Int {
        self == .fat ? 9 : 4
    }
}

struct MacroSplit: Equatable {
    let kcalTarget: Int
    let proteinG: Int
    let carbsG: Int
    let fatG: Int

    func grams(of macro: MacroTarget) -> Int {
        switch macro {
        case .protein: proteinG
        case .carbs: carbsG
        case .fat: fatG
        }
    }

    var totalKcal: Int {
        MacroTarget.allCases.reduce(0) { $0 + kcal(of: $1) }
    }

    private func kcal(of macro: MacroTarget) -> Int {
        max(grams(of: macro), 0) * macro.kcalPerGram
    }

    func fraction(of macro: MacroTarget) -> Double {
        guard kcalTarget > 0 else { return 0 }
        return Double(kcal(of: macro)) / Double(kcalTarget)
    }

    func share(of macro: MacroTarget) -> Int {
        Int((fraction(of: macro) * 100).rounded())
    }

    var segments: [GaugeSegment] {
        var cursor = 0.0
        return MacroTarget.allCases.compactMap { macro in
            let size = fraction(of: macro)
            guard size > 0, cursor < 1 else { return nil }
            let start = cursor
            cursor = min(cursor + size, 1)
            return GaugeSegment(id: String(describing: macro), color: macro.color, from: start, to: cursor)
        }
    }
}

struct TargetAmountTilesView: View {
    private let split: MacroSplit

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(kcalTarget: Int, proteinG: Int, carbsG: Int, fatG: Int) {
        split = MacroSplit(kcalTarget: kcalTarget, proteinG: proteinG, carbsG: carbsG, fatG: fatG)
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout {
            ForEach(MacroTarget.allCases, id: \.self) { macro in
                TargetAmountTile(macro: macro, split: split)
            }
        }
    }
}

private struct TargetAmountTile: View {
    let macro: MacroTarget
    let split: MacroSplit

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 60

    var body: some View {
        VStack(spacing: 6) {
            Text("\(split.grams(of: macro), format: .number) g")
                .font(.title3.bold())
                .monospacedDigit()
            Text(macro.localizedName)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            GaugeRing(progress: split.fraction(of: macro), color: macro.color, lineWidth: 8) {
                GaugeIcon(
                    systemName: macro.symbol, foreground: macro.color,
                    background: Color(.tertiarySystemFill), size: ringSize * 0.38)
            }
            .frame(width: ringSize, height: ringSize)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(
            Color(.tertiarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text("\(macro.localizedName), \(split.grams(of: macro)) grammi, \(split.share(of: macro))% dell'obiettivo"))
    }
}
