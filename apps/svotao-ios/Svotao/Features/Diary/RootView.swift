import NutritionCore
import SwiftData
import SwiftUI
import UIKit

/// Root navigation: Diario, Progressi, Impostazioni. The system tab bar is hidden and replaced by
/// `SvotaoTabBar`, which also carries the separate "Aggiungi" bubble that opens `AddFoodSheet`.
struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: RootTab = .diary
    @State private var selectedDay = Day.today()
    @State private var pendingScan: ScanMode?
    @State private var openedBackup: OpenedBackup?
    @State private var showingAddFood = false
    @Environment(\.scenePhase) private var scenePhase
    /// The bar is hidden while a keyboard is up, so it does not ride above the keyboard.
    @State private var keyboardVisible = false

    /// The bar is attached to each tab's stack, not to the TabView: a TabView inset does not reach the
    /// scroll views inside the tabs, so the last content ended up under the bar.
    @ViewBuilder
    private var bottomBar: some View {
        if !keyboardVisible {
            SvotaoTabBar(selection: $selection, onAdd: { showingAddFood = true })
        }
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Diario", systemImage: "book.fill", value: RootTab.diary) {
                NavigationStack { DiaryDayView(day: $selectedDay) }
                    .bottomTabBar(bottomBar)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab("Progressi", systemImage: "chart.xyaxis.line", value: RootTab.progress) {
                NavigationStack { ProgressScreen() }
                    .bottomTabBar(bottomBar)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
            Tab("Impostazioni", systemImage: "gearshape.fill", value: RootTab.settings) {
                NavigationStack { SettingsView() }
                    .bottomTabBar(bottomBar)
                    .toolbarVisibility(.hidden, for: .tabBar)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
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

private extension View {
    func bottomTabBar<Bar: View>(_ bar: Bar) -> some View {
        // Scroll content stops above the bar: the safe-area inset alone did not reach the tab's scroll views.
        safeAreaInset(edge: .bottom) { bar }
            .contentMargins(.bottom, 84, for: .scrollContent)
    }
}
