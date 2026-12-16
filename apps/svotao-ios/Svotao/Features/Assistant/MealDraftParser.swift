import FoundationModels

/// One food or drink named in a free-text meal. There are no nutrient fields on purpose:
/// the model only extracts names and quantities, and the app takes nutrition from the library.
@Generable(description: "Un alimento o una bevanda citati in un pasto, con la quantità detta dall'utente.")
struct MealDraftItem {
    @Guide(description: "Nome dell'alimento o della bevanda in italiano, senza quantità (es. 'pasta', 'latte', 'mela').")
    var name: String

    @Guide(description: "Quantità numerica detta dall'utente (es. 80 in '80 g di pasta', 2 in 'due uova'). Vuoto se non c'è un numero.")
    var quantity: Double?

    @Guide(description: "Unità: 'g' per grammi, 'ml' per millilitri, 'porzione' o 'pezzo' per porzioni e pezzi. Vuoto se non indicata.")
    var unit: String?

    @Guide(description: "Pasto a cui appartiene, se detto: colazione, pranzo, cena o spuntino. Vuoto se non detto.")
    var slot: String?
}

/// The structured result of parsing one meal description.
@Generable(description: "Gli alimenti di un pasto descritto in linguaggio naturale.")
struct MealDraft {
    @Guide(description: "Un elemento per ogni alimento o bevanda citato, nell'ordine in cui compare nel testo.")
    var items: [MealDraftItem]
}

/// Free-text meal parsing with guided generation (research R6, FR-020, FR-021).
@MainActor
struct MealDraftParser {
    static let instructions = """
        Estrai dal testo di un pasto l'elenco degli alimenti e delle bevande, con le quantità che \
        l'utente ha scritto. Riporta il nome come lo scrive l'utente, in italiano. \
        Non stimare mai calorie, proteine, carboidrati o grassi: non è il tuo compito e non devi \
        scriverli. Non aggiungere alimenti che non sono nel testo. Non convertire le unità: \
        riporta la quantità e l'unità come sono scritte. Se la quantità o l'unità non sono dette, \
        lasciale vuote.
        """

    /// Parses `text` in a fresh single-turn session, so one meal never influences another.
    func parse(_ text: String) async throws -> MealDraft {
        let session = LanguageModelSession(
            model: SystemLanguageModel.default,
            instructions: Instructions(Self.instructions))
        let response = try await session.respond(to: Prompt(text), generating: MealDraft.self)
        return response.content
    }
}
