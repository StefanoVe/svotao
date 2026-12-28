import SwiftUI

struct AboutView: View {
    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    GaugeIcon(
                        systemName: "flame.fill",
                        foreground: Color(.systemBackground),
                        background: .primary,
                        size: 44)
                        .accessibilityHidden(true)
                    Text("Svotao")
                        .font(.title2.bold())
                    Text("Versione \(versionText)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
            Section {
                Text("Il diario, il profilo e le foto delle etichette restano sul tuo iPhone. Svotao non ha un account e non invia i tuoi dati a nessuno.")
                    .font(.subheadline)
                Text("Per cercare un prodotto, Svotao si collega solo alle due fonti elencate sotto. Invia il testo cercato o il codice a barre, senza cookie né identificatori.")
                    .font(.subheadline)
            } header: {
                Text("Privacy")
            }
            Section {
                SettingsRow(
                    "Open Food Facts",
                    detail: String(localized: "Database aperto e collaborativo. Riceve il testo cercato o il codice a barre."),
                    systemImage: "barcode")
                Text("Dati prodotto: Open Food Facts, ODbL")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Link("openfoodfacts.org", destination: URL(string: "https://openfoodfacts.org")!)
                Link("Licenza Open Database License (ODbL)",
                     destination: URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!)
            } header: {
                Text("Open Food Facts")
            } footer: {
                Text("I dati dei prodotti sono rilasciati con licenza ODbL: l'attribuzione resta visibile nei dettagli di ogni prodotto.")
            }
            Section {
                Text("YAZIO: fonte non ufficiale. Il suo catalogo viene usato senza account. Riceve il testo cercato o il codice a barre, il Paese e la lingua del dispositivo e un valore fisso.")
                    .font(.subheadline)
                Text("Puoi disattivarla in Impostazioni, alla voce «Cerca anche su YAZIO».")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } header: {
                Text("YAZIO")
            }
        }
        .diaryScreenStyle()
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
