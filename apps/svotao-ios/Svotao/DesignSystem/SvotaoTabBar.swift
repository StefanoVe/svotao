import SwiftUI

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

struct SvotaoTabBar: View {
    @Binding var selection: RootTab
    var onAdd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragLeft: CGFloat?

    private let bubbleSize: CGFloat = 60
    private let pillHeight: CGFloat = 60
    private let inset: CGFloat = 6
    private let cellWidth: CGFloat = 80
    private let cellHeight: CGFloat = 48

    private var pillWidth: CGFloat { cellWidth * CGFloat(RootTab.allCases.count) + inset * 2 }
    private var isDragging: Bool { dragLeft != nil }
    private var selectedIndex: Int { RootTab.allCases.firstIndex(of: selection) ?? 0 }
    private var restingLeft: CGFloat { inset + CGFloat(selectedIndex) * cellWidth }
    private var lensLeft: CGFloat { dragLeft ?? restingLeft }
    private var motion: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.8)
    }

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
        ZStack(alignment: .topLeading) {
            restingIndicator

            HStack(spacing: 0) {
                ForEach(RootTab.allCases, id: \.self) { tab in
                    tabButton(tab)
                }
            }
            .padding(inset)
        }
        .frame(width: pillWidth, height: pillHeight)
        .glassEffect(.regular, in: .capsule)
        .overlay(alignment: .topLeading) {
            if isDragging {
                dragLens
            }
        }
        .contentShape(Capsule())
        .simultaneousGesture(dragGesture)
    }

    private var restingIndicator: some View {
        Capsule()
            .fill(Color.primary.opacity(0.12))
            .frame(width: cellWidth, height: cellHeight)
            .offset(x: restingLeft, y: inset)
            .opacity(isDragging ? 0 : 1)
            .animation(motion, value: selectedIndex)
            .allowsHitTesting(false)
    }

    private var dragLens: some View {
        Capsule()
            .fill(Color.clear)
            .glassEffect(.clear.interactive(), in: .capsule)
            .frame(width: cellWidth, height: cellHeight)
            .scaleEffect(isDragging && !reduceMotion ? 1.15 : 1)
            .offset(x: lensLeft, y: inset)
            .animation(nil, value: lensLeft)
            .allowsHitTesting(false)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .local)
            .onChanged { value in
                let proposed = value.location.x - cellWidth / 2
                let maxLeft = inset + cellWidth * CGFloat(RootTab.allCases.count - 1)
                dragLeft = min(max(proposed, inset), maxLeft)
            }
            .onEnded { _ in
                guard let left = dragLeft else { return }
                let index = Int(((left - inset) / cellWidth).rounded())
                let clamped = min(max(index, 0), RootTab.allCases.count - 1)
                withAnimation(motion) {
                    selection = RootTab.allCases[clamped]
                    dragLeft = nil
                }
            }
    }

    private func tabButton(_ tab: RootTab) -> some View {
        let isSelected = selection == tab
        return Button {
            withAnimation(motion) {
                selection = tab
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: tab.systemImage)
                    .font(.title3)
                Text(tab.title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .frame(width: cellWidth, height: cellHeight)
            .contentShape(Rectangle())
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
                .foregroundStyle(.primary)
                .frame(width: bubbleSize, height: bubbleSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("Aggiungi alimento"))
        .accessibilityIdentifier("diary.addFood")
    }
}
