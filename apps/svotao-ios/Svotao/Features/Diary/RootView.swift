import NutritionCore
import SwiftData
import SwiftUI
import UIKit

enum RootTab: Hashable {
    case diary, progress, settings, add
}

struct RootView: View {
    @Query private var profiles: [Profile]
    @State private var selection: RootTab = .diary
    @State private var selectedDay = Day.today()
    @State private var addFoodOpensCamera = false
    @State private var openedBackup: OpenedBackup?
    @State private var showingAddFood = false
    @State private var homeRevision = 0
    @State private var activation = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    private var energyRequest: EnergyRequest {
        EnergyRequest(
            day: Day.today(), activation: activation,
            isCounted: profiles.first?.countsActiveEnergy ?? false)
    }

    private var isPresentingModally: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }

    private func openToday() {
        guard !isPresentingModally else { return }
        selectedDay = Day.today()
        selection = .diary
        homeRevision += 1
    }

    private var tabSelection: Binding<RootTab> {
        Binding(
            get: { selection },
            set: { newValue in
                if newValue == .add {
                    addFoodOpensCamera = false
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
        .id(homeRevision)
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                WidgetRefresher.shared.sceneBecameActive()
                activation += 1
                if PendingScanStore.consume() != nil {
                    addFoodOpensCamera = true
                    showingAddFood = true
                }
            } else {
                WidgetRefresher.shared.sceneResignedActive()
            }
        }
        .task(id: energyRequest) {
            await ActiveEnergyProvider(context: context).refreshToday()
        }
        .sheet(isPresented: $showingAddFood) {
            AddFoodSheet(day: selectedDay, opensCameraOnAppear: addFoodOpensCamera)
                #if DEBUG
                .assistantCallCountOverlay()
                #endif
        }
        .onOpenURL { url in
            if url.isFileURL {
                openedBackup = OpenedBackup(url: url)
            } else if url == SvotaoLink.today {
                openToday()
            }
        }
        .sheet(item: $openedBackup) { backup in
            NavigationStack { DataPortabilityView(openedURL: backup.url) }
        }
        .fullScreenCover(isPresented: .constant(profiles.isEmpty)) {
            OnboardingFlow()
        }
        #if DEBUG
        .assistantCallCountOverlay()
        #endif
    }
}

struct OpenedBackup: Identifiable {
    let url: URL
    var id: URL { url }
}
