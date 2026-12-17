import SwiftUI

/// An `info.circle` button that explains a field or a formula in `text` (FR-016).
/// On iPhone the text opens in a compact popover; at accessibility text sizes it opens in a sheet.
struct InfoButton: View {
    private let text: LocalizedStringKey
    @State private var isPresented = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        SvotaoButton(.info) {
            isPresented = true
        }
        .buttonStyle(.borderless)
        .popover(isPresented: popoverBinding) {
            Text(text)
                .font(.callout)
                .padding()
                .presentationCompactAdaptation(.popover)
        }
        .sheet(isPresented: sheetBinding) {
            NavigationStack {
                ScrollView {
                    Text(text)
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .navigationTitle(String(localized: SvotaoAction.info.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        SvotaoButton(.close) {
                            isPresented = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var isAccessibilitySize: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private var popoverBinding: Binding<Bool> {
        Binding(
            get: { isPresented && !isAccessibilitySize },
            set: { isPresented = $0 })
    }

    private var sheetBinding: Binding<Bool> {
        Binding(
            get: { isPresented && isAccessibilitySize },
            set: { isPresented = $0 })
    }
}

#Preview {
    Form {
        Section {
            LabeledContent("Calorie") {
                HStack {
                    Text("2.000")
                    InfoButton("Il target resta pari al fabbisogno.")
                }
            }
        }
    }
}
