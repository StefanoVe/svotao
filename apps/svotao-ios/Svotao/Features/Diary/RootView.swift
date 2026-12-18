import NutritionCore
import SwiftData
import SwiftUI

/// Root navigation: Diario, Progressi, Impostazioni and, as a separate search-role item on the right, Aggiungi (T017, spec 002 T027).
/// The Aggiungi tab opens `AddFoodSheet` instead of changing the selected tab.
struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: RootTab = .diary
    @State private var selectedDay = Day.today()
    @State private var pendingScan: ScanMode?
    @State private var openedBackup: OpenedBackup?
    @State private var showingAddFood = false
    @Environment(\.scenePhase) private var scenePhase

    enum RootTab: Hashable { case diary, progress, settings, add }

    /// Selecting the add tab opens the sheet and keeps the previous tab selected.
    private var tabSelection: Binding<RootTab> {
        Binding(
            get: { selection },
            set: { newValue in
                if newValue == .add {
                    showingAddFood = true
                } else {
                    selection = newValue
                }
            })
    }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab("Diario", systemImage: "book.fill", value: RootTab.diary) {
                NavigationStack { DiaryDayView(day: $selectedDay) }
            }
            Tab("Progressi", systemImage: "chart.xyaxis.line", value: RootTab.progress) {
                NavigationStack { ProgressScreen() }
            }
            Tab("Impostazioni", systemImage: "gearshape.fill", value: RootTab.settings) {
                NavigationStack { SettingsView() }
            }
            Tab("Aggiungi", systemImage: "plus", value: RootTab.add, role: .search) {
                Color.clear
            }
            .accessibilityIdentifier("diary.addFood")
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
        .sheet(isPresented: $showingAddFood) { AddFoodSheet(day: selectedDay) }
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
