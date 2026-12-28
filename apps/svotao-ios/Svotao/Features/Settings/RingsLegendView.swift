import SwiftUI

struct RingsLegendView: View {
    var body: some View {
        List {
            Section("Dall'esterno all'interno") {
                Label("Calorie", systemImage: "1.circle")
                Label("Proteine", systemImage: "2.circle")
                Label("Carboidrati", systemImage: "3.circle")
                Label("Grassi", systemImage: "4.circle")
            }
            Section("Come leggerli") {
                Text("Il numero in basso indica le calorie rimaste. Con il + indica quelle oltre l'obiettivo.")
                Text("Un anello pieno indica che hai raggiunto l'obiettivo.")
                Text("Una riga dentro l'anello indica quanto lo hai superato.")
                Text("Un anello vuoto indica che non hai registrato nulla o che manca l'obiettivo.")
            }
        }
        .navigationTitle("Anelli del widget")
    }
}
