import SwiftData
import SwiftUI

@main
struct SvotaoApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try PersistenceController.makeShared()
        } catch {
            // The store could not be opened: fail loudly rather than lose data silently.
            fatalError("Svotao store could not be opened: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
