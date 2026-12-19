import FoodLookup
import LabelParser
import MealAssistant
import NutritionCore
import SwiftData
import SwiftUI

struct AddFoodSheet: View {
    let day: Date
    var onLogged: (() -> Void)? = nil
    let opensCameraOnAppear: Bool
    let replacing: DiaryEntry?
    @State private var slot: MealSlot
    @State private var text = ""
    @State private var search: MergedSearch?
    @State private var route: Route?
    @State private var assistant: AssistantSession?
    @State private var isClaudeMode = false
    @State private var isDraftingForClaude = false
    @State private var isCameraPresented = false
    @State private var cameraOutcome: CameraOutcome?
    @State private var feedback: InlineFeedback?
    @FocusState private var isComposerFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.appDependencies) private var deps

    private struct ScannedTable: Identifiable, Hashable {
        let id = UUID()
        let parsed: ParsedLabel
        let lines: [OCRLine]

        static func == (lhs: ScannedTable, rhs: ScannedTable) -> Bool {
            lhs.id == rhs.id
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(id)
        }
    }

    private enum Route: Identifiable, Hashable {
        case barcode(String), label, labelTable(ScannedTable), manual, recipes

        var id: Self { self }
    }

    private enum CameraOutcome {
        case barcode(String)
        case labelTable(ParsedLabel, [OCRLine])
        case photo(EncodedPhoto, String?)
    }

    init(
        day: Date,
        slot: MealSlot? = nil,
        onLogged: (() -> Void)? = nil,
        opensCameraOnAppear: Bool = false,
        replacing: DiaryEntry? = nil
    ) {
        self.day = day
        self.onLogged = onLogged
        self.opensCameraOnAppear = opensCameraOnAppear
        self.replacing = replacing
        _slot = State(initialValue: slot ?? Self.mealForNow())
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(isReplacing ? String(localized: "Sostituisci alimento") : slot.localizedName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !isReplacing {
                        ToolbarItem(placement: .principal) {
                            mealMenu
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        SvotaoButton(.close, role: .close) { dismiss() }
                    }
                    if isClaudeMode {
                        ToolbarItem(placement: .topBarLeading) {
                            backToSearchButton
                        }
                    }
                    if !isReplacing {
                        ToolbarItem(placement: .topBarTrailing) {
                            moreMenu
                        }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        if !isReplacing {
                            if isAssistantAvailable {
                                messageButton
                            }
                            cameraButton
                        }
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                }
                .toolbar(isClaudeMode ? .hidden : .automatic, for: .bottomBar)
                .navigationDestination(item: $route) { route in
                    switch route {
                    case .barcode(let code):
                        BarcodeResultView(
                            code: code,
                            day: day,
                            slot: slot,
                            assistantAvailable: isAssistantAvailable,
                            onPhoto: { photo, note in
                                self.route = nil
                                sendPhoto(photo, note: note)
                            },
                            onDone: { dismiss() })
                    case .label:
                        LabelScanFlow(day: day, slot: slot, onDone: { dismiss() })
                    case .labelTable(let table):
                        LabelScanFlow(
                            day: day, slot: slot, onDone: { dismiss() },
                            scannedTable: (table.parsed, table.lines)
                        )
                        .id(table.id)
                    case .manual:
                        FoodFormView(mode: .createAndLog(day: day, slot: slot), onDone: { dismiss() })
                    case .recipes:
                        RecipeListView(day: day, slot: slot, onDone: { dismiss() })
                    }
                }
                .fullScreenCover(isPresented: $isCameraPresented, onDismiss: handleCameraOutcome) {
                    cameraCover
                }
                .task {
                    let merged = deps.makeMergedSearch(context: modelContext)
                    merged.update(query: text)
                    search = merged
                    assistant = AssistantSession(dependencies: deps, context: modelContext)
                    if opensCameraOnAppear {
                        isCameraPresented = true
                    }
                }
                .onChange(of: text, initial: true) { _, newValue in
                    guard !isClaudeMode else { return }
                    search?.update(query: newValue)
                }
                .onChange(of: isAssistantAvailable) { _, available in
                    guard !available else { return }
                    assistant?.cancel()
                    isClaudeMode = false
                    isDraftingForClaude = false
                }
                .onChange(of: assistant?.pendingRoute) { _, _ in
                    guard let photoRoute = assistant?.takePendingRoute() else { return }
                    openPhotoRoute(photoRoute)
                }
                .onDisappear {
                    assistant?.cancel()
                }
                .inlineFeedback($feedback)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isClaudeMode, let assistant, isDraftingForClaude {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                AssistantMessageField(
                    text: $text,
                    isFocused: $isComposerFocused,
                    isBusy: assistant.isBusy,
                    onSend: sendToClaude
                )
            }
            .background { DiaryHeaderBackground() }
        } else if isClaudeMode, let assistant {
            VStack(spacing: 0) {
                ScrollView {
                    AssistantContentView(
                        session: assistant,
                        onSearchManually: exitClaudeMode,
                        onSearchManuallyWithText: searchManually,
                        onAddMore: addMoreFromClaude,
                        onDone: finishLogging
                    )
                    .padding(.top, 12)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    AssistantLogBar(session: assistant)
                }
                AssistantMessageField(
                    text: $text,
                    isFocused: $isComposerFocused,
                    isBusy: assistant.isBusy,
                    onSend: sendToClaude
                )
            }
            .background { DiaryHeaderBackground() }
        } else {
            SearchResultsList(
                state: search?.state ?? MergedSearchState(),
                search: search,
                day: day,
                slot: slot,
                onManual: manualAction,
                onRecipes: recipesAction,
                onCamera: cameraAction,
                onLogged: finishLogging,
                replacing: replacing
            )
            .searchable(text: $text, prompt: "Cerca alimenti")
            .searchToolbarBehavior(.minimize)
        }
    }

    private var cameraCover: some View {
        UnifiedCameraView(
            assistantAvailable: isAssistantAvailable,
            onBarcode: { code in
                cameraOutcome = .barcode(code)
                isCameraPresented = false
            },
            onLabelTable: { parsed, lines in
                cameraOutcome = .labelTable(parsed, lines)
                isCameraPresented = false
            },
            onPhoto: { photo, note in
                cameraOutcome = .photo(photo, note)
                isCameraPresented = false
            },
            onNotRecognised: { isCameraPresented = false },
            onCancel: { isCameraPresented = false })
    }

    private var mealMenu: some View {
        Menu {
            ForEach(MealSlot.allCases) { meal in
                Button(meal.localizedName) { slot = meal }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: slot.iconName)
                    .foregroundStyle(slot.tint)
                Text(slot.localizedName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("Pasto: \(slot.localizedName)")
        .accessibilityIdentifier("addFood.meal")
    }

    private var moreMenu: some View {
        Menu {
            Button { route = .manual } label: { Label(SvotaoAction.manualEntry) }
            Button { route = .recipes } label: { Label(SvotaoAction.recipes) }
        } label: {
            Label(SvotaoAction.more)
        }
    }

    private var cameraButton: some View {
        Button(action: presentCamera) {
            Label(SvotaoAction.camera)
        }
        .labelStyle(.iconOnly)
        .disabled(assistant?.isBusy ?? false)
        .accessibilityIdentifier("addFood.camera")
    }

    private var messageButton: some View {
        Button(action: enterClaudeMode) {
            Label(SvotaoAction.message)
        }
        .disabled(assistant?.isBusy ?? false)
        .accessibilityIdentifier("addFood.message")
    }

    private var backToSearchButton: some View {
        Button(action: exitClaudeMode) {
            Label("Torna alla ricerca", systemImage: "chevron.backward")
        }
        .labelStyle(.iconOnly)
        .accessibilityIdentifier("addFood.backToSearch")
    }

    private var isReplacing: Bool {
        replacing != nil
    }

    private var manualAction: (() -> Void)? {
        if isReplacing { return nil }
        return { route = .manual }
    }

    private var recipesAction: (() -> Void)? {
        if isReplacing { return nil }
        return { route = .recipes }
    }

    private var cameraAction: (() -> Void)? {
        if isReplacing { return nil }
        return presentCamera
    }

    private var isAssistantAvailable: Bool {
        deps.assistantAvailability == .available
    }

    private func searchManually(for query: String) {
        exitClaudeMode()
        text = query
    }

    private func enterClaudeMode() {
        isClaudeMode = true
        isDraftingForClaude = true
        Task { isComposerFocused = true }
    }

    private func exitClaudeMode() {
        assistant?.cancel()
        isClaudeMode = false
        isDraftingForClaude = false
        search?.update(query: text)
    }

    private func addMoreFromClaude() {
        text = ""
        enterClaudeMode()
    }

    private func sendToClaude() {
        isDraftingForClaude = false
        isComposerFocused = false
        assistant?.send(text: text, diaryDay: day, screenMeal: slot)
    }

    private func sendPhoto(_ photo: EncodedPhoto, note: String?) {
        isClaudeMode = true
        isDraftingForClaude = false
        assistant?.send(photo: photo, note: note, diaryDay: day, screenMeal: slot)
    }

    private func openPhotoRoute(_ photoRoute: PhotoRoute) {
        isClaudeMode = false
        isDraftingForClaude = false
        search?.update(query: text)
        switch photoRoute {
        case .barcode(let digits?):
            route = .barcode(digits)
        case .barcode(nil):
            feedback = InlineFeedback(message: String(localized: "Inquadra il codice a barre"))
        case .nutritionTable:
            route = .label
        }
    }

    private func presentCamera() {
        isCameraPresented = true
    }

    private func handleCameraOutcome() {
        guard let outcome = cameraOutcome else { return }
        cameraOutcome = nil
        switch outcome {
        case .barcode(let code):
            route = .barcode(code)
        case .labelTable(let parsed, let lines):
            route = .labelTable(ScannedTable(parsed: parsed, lines: lines))
        case .photo(let photo, let note):
            sendPhoto(photo, note: note)
        }
    }

    private func finishLogging() {
        onLogged?()
        dismiss()
    }

    static func mealForNow(_ now: Date = .now) -> MealSlot {
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        switch minute {
        case ..<630: return .breakfast
        case ..<900: return .lunch
        case ..<1110: return .snack
        default: return .dinner
        }
    }
}
