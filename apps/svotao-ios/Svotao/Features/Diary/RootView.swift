import NutritionCore
import SwiftData
import SwiftUI

/// Root navigation: Diario, Progressi, Aggiungi, Impostazioni (T017).
struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: Tab = .diary
    @State private var showingAdd = false
    @State private var selectedDay = Day.today()
    @State private var pendingScan: ScanMode?
    @State private var openedBackup: OpenedBackup?
    @Environment(\.scenePhase) private var scenePhase

    enum Tab: Hashable { case diary, progress, add, settings }

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { DiaryDayView(day: $selectedDay) }
                .tabItem { Label("Diario", systemImage: "book") }
                .tag(Tab.diary)
            NavigationStack { ProgressScreen() }
                .tabItem { Label("Progressi", systemImage: "chart.xyaxis.line") }
                .tag(Tab.progress)
            Color.clear
                .tabItem { Label("Aggiungi", systemImage: "plus.circle.fill") }
                .tag(Tab.add)
            NavigationStack { SettingsView() }
                .tabItem { Label("Impostazioni", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .onChange(of: selection) { old, new in
            if new == .add {
                selection = old
                showingAdd = true
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddEntrySheet(day: selectedDay)
        }
        // OpenScannerIntent stores the requested scanner; open it when the app becomes active.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active, let mode = PendingScanStore.consume() { pendingScan = mode }
        }
        .sheet(item: $pendingScan) { mode in
            NavigationStack {
                let slot = MealSlot.defaultSlot(
                    minuteOfDay: Calendar.current.component(.hour, from: .now) * 60
                        + Calendar.current.component(.minute, from: .now))
                switch mode {
                case .label: LabelScanFlow(day: Day.today(), slot: slot, onDone: { pendingScan = nil })
                case .barcode: BarcodeScanView(day: Day.today(), slot: slot, onDone: { pendingScan = nil })
                }
            }
        }
        // A .svotao file opened from Files or AirDrop goes to the import preview (export-format.md).
        .onOpenURL { url in
            if url.isFileURL { openedBackup = OpenedBackup(url: url) }
        }
        .sheet(item: $openedBackup) { backup in
            NavigationStack { DataPortabilityView(openedURL: backup.url) }
        }
        .fullScreenCover(isPresented: .constant(profiles.isEmpty)) {
            OnboardingFlow()
        }
    }
}

extension ScanMode: Identifiable {
    var id: String { rawValue }
}

struct OpenedBackup: Identifiable {
    let url: URL
    var id: URL { url }
}
