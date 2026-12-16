import SwiftData
import SwiftUI

/// Root navigation: Diario, Progressi, Aggiungi, Impostazioni (T017).
struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: Tab = .diary
    @State private var showingAdd = false
    @State private var selectedDay = Day.today()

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
        .fullScreenCover(isPresented: .constant(profiles.isEmpty)) {
            OnboardingFlow()
        }
    }
}
