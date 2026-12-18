import NutritionCore
import SwiftData
import SwiftUI

enum RootTab: Hashable {
    case diary, progress, settings, add
}

struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: RootTab = .diary
    @State private var selectedDay = Day.today()
    @State private var pendingScan: ScanMode?
    @State private var openedBackup: OpenedBackup?
    @State private var showingAddFood = false
    @Environment(\.scenePhase) private var scenePhase

    private var tabSelection: Binding<RootTab> {
        Binding(
            get: { selection },
            set: { newValue in
                if newValue == .add {
                    showingAddFood = true
                } else {
                    selection = newValue
                }
            }
        )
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
            Tab("Aggiungi", systemImage: "plus", value: RootTab.add, role: .prominent) {
                Color.clear
            }
            .accessibilityIdentifier("diary.addFood")
        }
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
