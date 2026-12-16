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
                Text("L'unica connessione è la ricerca di prodotti su Open Food Facts: l'app invia solo il codice a barre o il testo che cerchi, senza cookie né identificatori.")
            } header: {
                Text("Privacy")
            }
            Section {
                Text("I dati sui prodotti vengono da Open Food Facts, un database aperto e collaborativo.")
                Text("Dati prodotto: Open Food Facts, ODbL")
                    .foregroundStyle(.secondary)
                Link("openfoodfacts.org", destination: URL(string: "https://openfoodfacts.org")!)
                Link("Licenza Open Database License (ODbL)",
                     destination: URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!)
            } header: {
                Text("Dati di prodotto")
            } footer: {
                Text("I dati dei prodotti sono rilasciati con licenza ODbL: l'attribuzione resta visibile nei dettagli di ogni prodotto.")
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
