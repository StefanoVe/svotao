import SwiftUI

/// A bottom banner offering to undo the last delete (R6). It stays for at least 5 seconds,
/// then hides itself. Tapping the title undoes and hides it.
struct UndoBanner: View {
    private let title: LocalizedStringKey
    @Binding private var isPresented: Bool
    private let onUndo: () -> Void

    init(
        title: LocalizedStringKey = "Annulla eliminazione",
        isPresented: Binding<Bool>,
        onUndo: @escaping () -> Void
    ) {
        self.title = title
        self._isPresented = isPresented
        self.onUndo = onUndo
    }

    var body: some View {
        Button {
            onUndo()
            isPresented = false
        } label: {
            Label(title, systemImage: SvotaoAction.undo.systemImage ?? "arrow.uturn.backward")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled {
                isPresented = false
            }
        }
    }
}

extension View {
    /// Shows an `UndoBanner` in the bottom safe area while `isPresented` is true.
    func undoBanner(isPresented: Binding<Bool>, onUndo: @escaping () -> Void) -> some View {
        modifier(UndoBannerModifier(isPresented: isPresented, onUndo: onUndo))
    }
}

private struct UndoBannerModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onUndo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if isPresented {
                    UndoBanner(isPresented: $isPresented, onUndo: onUndo)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: isPresented)
    }
}

#Preview {
    @Previewable @State var isPresented = true
    Text("Diario")
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .undoBanner(isPresented: $isPresented) {}
}
