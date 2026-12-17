import FoundationModels
import NutritionCore
import SwiftData
import SwiftUI

private extension String {
    var trimmedText: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The assistant: "Registra" turns a free-text meal into editable proposals, and "Chiedi" answers
/// questions about the diary from local tools (research R6, FR-020, FR-021, FR-022).
struct AssistantView: View {
    let day: Date
    var onDone: () -> Void

    enum Mode: Hashable { case register, ask }

    /// A food search or creation started from an unmatched proposal.
    private struct SubFlow: Identifiable {
        enum Kind { case search, create }
        let id = UUID()
        let proposalId: UUID
        let kind: Kind
        let slot: MealSlot
    }

    @Environment(\.modelContext) private var context
    @Query private var assistantSettings: [AssistantSettings]

    @State private var mode: Mode = .register
    @State private var availability = AssistantAvailability.current()
    @State private var inputText = ""
    @State private var proposals: [MealProposal] = []
    @State private var question = ""
    @State private var answer: String?
    @State private var busy = false
    @State private var feedback: InlineFeedback?
    @State private var subFlow: SubFlow?

    private static let qaInstructions = """
        Rispondi in italiano, in modo breve. Per ogni numero usa gli strumenti disponibili \
        (diaryTotals, weightTrend, topFoods): non calcolare, non stimare e non ricordare valori \
        nutrizionali o pesi. Se gli strumenti non danno il dato, dillo chiaramente. \
        Non dare consigli medici.
        """

    private var isAvailable: Bool { availability == .available }
    private var freeTextOn: Bool { assistantSettings.first?.freeTextEnabled ?? true }
    private var diaryQuestionsOn: Bool { assistantSettings.first?.diaryQuestionsEnabled ?? true }
    private var matchedCount: Int { proposals.filter { $0.food != nil }.count }

    private var defaultSlot: MealSlot {
        MealSlot.defaultSlot(
            minuteOfDay: Calendar.current.component(.hour, from: .now) * 60
                + Calendar.current.component(.minute, from: .now))
    }

    var body: some View {
        Form {
            Section {
                Picker("Modalità", selection: $mode) {
                    Text("Registra").tag(Mode.register)
                    Text("Chiedi").tag(Mode.ask)
                }
                .pickerStyle(.segmented)
            }

            if let explanation = availability.explanation {
                Section {
                    Text(explanation)
                    Text(AssistantAvailability.alternatives).foregroundStyle(.secondary)
                }
            }

            switch mode {
            case .register:
                registerSections
                    .disabled(!isAvailable || !freeTextOn)
            case .ask:
                askSections
                    .disabled(!isAvailable || !diaryQuestionsOn)
            }

        }
        .navigationTitle("Descrivi il pasto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SvotaoButton(.close, role: .close) { onDone() }
            }
        }
        .inlineFeedback($feedback)
        .onAppear { availability = .current() }
        .sheet(item: $subFlow) { flow in
            switch flow.kind {
            case .search:
                // AddFoodSheet brings its own navigation stack.
                AddFoodSheet(day: day, slot: flow.slot, onLogged: { finish(flow) })
            case .create:
                NavigationStack {
                    FoodFormView(mode: .createAndLog(day: day, slot: flow.slot), onDone: { finish(flow) })
                }
            }
        }
    }

    // MARK: - Register

    @ViewBuilder private var registerSections: some View {
        Section("Descrivi il pasto") {
            TextField("Es. 80 g di pasta, un caffè e due uova", text: $inputText, axis: .vertical)
                .lineLimit(2...5)
            Button {
                analyze()
            } label: {
                if busy { ProgressView() } else { Text("Analizza") }
            }
            .disabled(inputText.trimmedText.isEmpty || busy)
        }

        if !proposals.isEmpty {
            Section {
                ForEach($proposals) { $proposal in
                    ProposalRow(
                        proposal: $proposal,
                        onSearch: { request(.search, for: proposal) },
                        onCreate: { request(.create, for: proposal) },
                        onRemove: { remove(proposal.id) })
                }
            } header: {
                Text("Da registrare")
            } footer: {
                Text("Nulla viene salvato finché non tocchi «Registra tutto».")
            }

            Section {
                Button("Registra tutto") { logAll() }
                    .disabled(matchedCount == 0)
            } footer: {
                let unmatched = proposals.count - matchedCount
                if unmatched > 0 {
                    Label {
                        Text(unmatched == 1
                            ? "1 alimento non trovato non verrà registrato."
                            : "\(unmatched) alimenti non trovati non verranno registrati.")
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Color("Warning"))
                    }
                }
            }
        }
    }

    // MARK: - Ask

    @ViewBuilder private var askSections: some View {
        Section("Domanda sul diario") {
            TextField("Es. quanto ho mangiato questa settimana?", text: $question, axis: .vertical)
                .lineLimit(1...4)
            Button {
                ask()
            } label: {
                if busy { ProgressView() } else { Text("Chiedi") }
            }
            .disabled(question.trimmedText.isEmpty || busy)
        }
        if let answer {
            Section("Risposta") {
                Text(answer).textSelection(.enabled)
            }
        }
    }

    // MARK: - Actions

    private func analyze() {
        let text = inputText.trimmedText
        guard !text.isEmpty else { return }
        busy = true
        feedback = nil
        Task {
            defer { busy = false }
            do {
                let draft = try await MealDraftParser().parse(text)
                proposals = try MealDraftResolver(context: context).resolve(draft, defaultSlot: defaultSlot)
                if proposals.isEmpty {
                    feedback = InlineFeedback(message: "Non ho trovato alimenti nel testo.", kind: .info)
                }
            } catch {
                feedback = InlineFeedback(message: "Analisi non riuscita: \(error.localizedDescription)")
            }
        }
    }

    /// Logs every matched proposal, only after this explicit tap (FR-021).
    private func logAll() {
        do {
            try MealDraftResolver(context: context).logAll(proposals, day: day)
            onDone()
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }

    private func ask() {
        let q = question.trimmedText
        guard !q.isEmpty else { return }
        busy = true
        feedback = nil
        Task {
            defer { busy = false }
            do {
                let session = try makeQASession()
                let response = try await session.respond(to: Prompt(q))
                answer = response.content
            } catch {
                feedback = InlineFeedback(message: "Domanda non riuscita: \(error.localizedDescription)")
            }
        }
    }

    /// A new session per question: questions are independent, and a reused session would grow its
    /// transcript with every tool output until it overflows the context window.
    private func makeQASession() throws -> LanguageModelSession {
        let container = try PersistenceController.makeShared()
        return LanguageModelSession(
            model: SystemLanguageModel.default,
            tools: DiaryTools.all(container: container),
            instructions: Instructions(Self.qaInstructions))
    }

    private func request(_ kind: SubFlow.Kind, for proposal: MealProposal) {
        subFlow = SubFlow(proposalId: proposal.id, kind: kind, slot: proposal.slot)
    }

    /// A search or creation finished: its screen already logged the food, so its row leaves the
    /// list (otherwise it would be logged twice). Other unmatched rows are matched again.
    private func finish(_ flow: SubFlow) {
        subFlow = nil
        proposals.removeAll { $0.id == flow.proposalId }
        rematchUnmatched()
    }

    private func remove(_ id: UUID) {
        proposals.removeAll { $0.id == id }
    }

    private func rematchUnmatched() {
        let resolver = MealDraftResolver(context: context)
        do {
            proposals = try proposals.map { try resolver.rematch($0, defaultSlot: $0.slot) }
        } catch {
            feedback = InlineFeedback(message: error.localizedDescription)
        }
    }
}

/// One editable proposal. Matched rows show quantity, unit and slot; unmatched rows offer search or creation.
private struct ProposalRow: View {
    @Binding var proposal: MealProposal
    let onSearch: () -> Void
    let onCreate: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(proposal.food?.name ?? proposal.name)
                    .font(.headline)
                Spacer()
                if proposal.isEstimate {
                    Label("stima", systemImage: "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let food = proposal.food {
                if let brand = food.brand { Text(brand).font(.footnote).foregroundStyle(.secondary) }
                QuantityField(
                    quantity: $proposal.quantity, unit: $proposal.unit,
                    servingLabel: $proposal.servingLabel, servings: food.servings, basis: food.basis)
                Picker("Pasto", selection: $proposal.slot) {
                    ForEach(MealSlot.allCases) { Text($0.localizedName).tag($0) }
                }
            } else {
                Text("Non è nel tuo elenco alimenti.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Cerca", action: onSearch)
                    Button("Crea", action: onCreate)
                }
                .buttonStyle(.bordered)
            }

            Button("Rimuovi", role: .destructive, action: onRemove)
                .font(.footnote)
        }
    }
}
