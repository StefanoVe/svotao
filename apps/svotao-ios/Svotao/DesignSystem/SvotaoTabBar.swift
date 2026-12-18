import SwiftUI

/// Root destinations shown in `SvotaoTabBar`.
enum RootTab: Hashable, CaseIterable {
    case diary, progress, settings

    var title: LocalizedStringResource {
        switch self {
        case .diary: "Diario"
        case .progress: "Progressi"
        case .settings: "Impostazioni"
        }
    }

    var systemImage: String {
        switch self {
        case .diary: "book.fill"
        case .progress: "chart.xyaxis.line"
        case .settings: "gearshape.fill"
        }
    }

    var identifier: String {
        switch self {
        case .diary: "tab.diary"
        case .progress: "tab.progress"
        case .settings: "tab.settings"
        }
    }
}

/// Bottom bar: a Liquid Glass tab pill on the left and a separate round "add" bubble on the right.
///
/// Why it exists: the system `Tab(role: .search)` does not render as its own bubble on iOS 27. It sits
/// inside the tab bar pill, so the add action is drawn by hand here. The system tab bar is hidden on the
/// tab content (`.toolbarVisibility(.hidden, for: .tabBar)`) and this view is attached with `safeAreaInset`.
struct SvotaoTabBar: View {
    @Binding var selection: RootTab
    var onAdd: () -> Void

    private let bubbleSize: CGFloat = 60
    private let pillHeight: CGFloat = 60

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 0) {
                tabPill
                Spacer(minLength: 12)
                addBubble
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var tabPill: some View {
        HStack(spacing: 4) {
            ForEach(RootTab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(6)
        .frame(minHeight: pillHeight)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func tabButton(_ tab: RootTab) -> some View {
        let isSelected = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.systemImage)
                    .font(.title3)
                Text(tab.title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(.secondary.opacity(isSelected ? 0.15 : 0))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tab.title))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(tab.identifier)
    }

    private var addBubble: some View {
        Button(action: onAdd) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: bubbleSize, height: bubbleSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("Aggiungi alimento"))
        .accessibilityIdentifier("diary.addFood")
    }
}
