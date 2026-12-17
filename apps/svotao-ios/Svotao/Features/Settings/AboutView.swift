import SwiftUI

/// About, privacy statement and Open Food Facts attribution (T049, research R5).
struct AboutView: View {
    var body: some View {
        Form {
            Section("Svotao") {
                LabeledContent("Versione", value: versionText)
            }
            Section {
                Text("Il diario, il profilo e le foto delle etichette restano sul tuo iPhone. Svotao non ha un account e non invia i tuoi dati a nessuno.")
                Text("Per cercare un prodotto, Svotao si collega solo alle due fonti elencate sotto. Invia il testo cercato o il codice a barre, senza cookie né identificatori.")
            } header: {
                Text("Privacy")
            }
            Section {
                Text("Open Food Facts: database aperto e collaborativo. Riceve il testo cercato o il codice a barre.")
                Text("Dati prodotto: Open Food Facts, ODbL")
                    .foregroundStyle(.secondary)
                Link("openfoodfacts.org", destination: URL(string: "https://openfoodfacts.org")!)
                Link("Licenza Open Database License (ODbL)",
                     destination: URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!)
            } header: {
                Text("Fonti di dati di prodotto")
            } footer: {
                Text("I dati dei prodotti sono rilasciati con licenza ODbL: l'attribuzione resta visibile nei dettagli di ogni prodotto.")
            }
            Section {
                Text("YAZIO: fonte non ufficiale. Il suo catalogo viene usato senza account. Riceve il testo cercato o il codice a barre, il Paese e la lingua del dispositivo e un valore fisso.")
                Text("Puoi disattivarla in Impostazioni, alla voce «Cerca anche su YAZIO».")
                    .foregroundStyle(.secondary)
            } header: {
                Text("YAZIO")
            }
        }
        .navigationTitle("Informazioni")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}
