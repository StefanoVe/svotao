import NutritionCore
import SwiftData
import SwiftUI

struct DiaryDayView: View {
    @Binding var day: Date
    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [Profile]
    @State private var activeEnergyKcal: Double = 0
    @State private var activation = 0
    @State private var today = Day.today()
    @State private var anchorWeekStart = WeekStrip.weekStart(containing: Day.today(), calendar: .current)
    @State private var visibleWeekOffset = 0

    private var energyRequest: EnergyRequest {
        EnergyRequest(
            day: day, activation: activation,
            isCounted: profiles.first?.countsActiveEnergy ?? false)
    }

    var body: some View {
        DiaryDayContent(
            day: $day,
            activeEnergyKcal: activeEnergyKcal,
            today: today,
            anchorWeekStart: anchorWeekStart,
            visibleWeekOffset: $visibleWeekOffset
        )
        .id(day)
        .task(id: energyRequest) {
            activeEnergyKcal = await ActiveEnergyProvider(context: context).activeKcal(on: day)
        }
        .onAppear { refreshToday() }
        #if DEBUG
        .onAppear {
            Perf.viewAppeared()
            runPerfSwitches()
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                activation += 1
                refreshToday()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshToday()
        }
        .toolbar {
            if !calendar.isDate(day, inSameDayAs: today) {
                ToolbarItem(placement: .topBarLeading) {
                    Button { selectToday() } label: {
                        Text(String(localized: "diary.today", defaultValue: "Oggi"))
                    }
                    .accessibilityShowsLargeContentViewer()
                    .accessibilityIdentifier("diary.today")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                DatePicker(
                    String(localized: "diary.calendar", defaultValue: "Scegli il giorno"),
                    selection: pickedDay,
                    displayedComponents: .date
                )
                .labelsHidden()
                .accessibilityIdentifier("diary.calendar")
            }
        }
        .onChange(of: day) { _, new in
            let start = Day.start(of: new)
            if start != new { day = start }
        }
    }

    private var pickedDay: Binding<Date> {
        Binding(
            get: { day },
            set: { picked in
                day = picked
                anchorWeekStart = WeekStrip.weekStart(containing: picked, calendar: calendar)
                visibleWeekOffset = 0
            })
    }

    private func selectToday() {
        day = today
        anchorWeekStart = WeekStrip.weekStart(containing: today, calendar: calendar)
        visibleWeekOffset = 0
    }

    private func refreshToday() {
        today = Day.today(calendar: calendar)
    }

    #if DEBUG
    @MainActor
    enum Perf {
        static let enabled = ProcessInfo.processInfo.arguments.contains("-diaryPerf")
        static let processStart: CFAbsoluteTime = {
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { return CFAbsoluteTimeGetCurrent() }
            let started = info.kp_proc.p_starttime
            let unix = Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000
            return Date(timeIntervalSince1970: unix).timeIntervalSinceReferenceDate
        }()
        static var viewAppearedAt: CFAbsoluteTime?
        static var openReported = false
        static var switchStartedAt: CFAbsoluteTime?
        static var switchRunStarted = false

        static func viewAppeared() {
            guard enabled, viewAppearedAt == nil else { return }
            viewAppearedAt = CFAbsoluteTimeGetCurrent()
        }

        static func contentAppeared() {
            guard enabled else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let now = CFAbsoluteTimeGetCurrent()
                    if !openReported, let viewAt = viewAppearedAt {
                        openReported = true
                        emit("open_ms", now - processStart)
                        emit("view_ms", now - viewAt)
                    } else if let started = switchStartedAt {
                        switchStartedAt = nil
                        emit("switch_ms", now - started)
                    }
                }
            }
        }

        static func emit(_ name: String, _ seconds: Double) {
            print("DIARYPERF \(name)=\(Int((seconds * 1000).rounded()))")
            fflush(nil)
        }
    }

    private func runPerfSwitches() {
        guard Perf.enabled, !Perf.switchRunStarted else { return }
        Perf.switchRunStarted = true
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            let yesterday = Day.adding(-1, to: today, calendar: calendar)
            for i in 0..<20 {
                Perf.switchStartedAt = CFAbsoluteTimeGetCurrent()
                day = i % 2 == 0 ? yesterday : today
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
    #endif
}

struct EntryRow: View {
    private let categoryKey: String
    private let name: String
    private let quantityText: String
    private let nutritionEstimated: Bool
    private let kcal: Int

    init(entry: DiaryEntry) {
        categoryKey = entry.food?.categoryKey ?? FoodCategoryIcon.fallback
        name = entry.displayName
        quantityText = entry.quantityDescription
        nutritionEstimated = entry.nutritionEstimated
        kcal = Int(entry.nutrientsSnapshot.kcal.rounded())
    }

    var body: some View {
        HStack(spacing: 12) {
            FoodCategoryIconView(name: categoryKey)
            VStack(alignment: .leading) {
                Text(name)
                Text(quantityText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if nutritionEstimated {
                EstimateBadge()
            }
            Text("\(kcal) kcal").monospacedDigit()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }

    var accessibilityText: String {
        var parts = [name, quantityText, "\(kcal) kcal"]
        if nutritionEstimated {
            parts.append(String(localized: "Stima"))
        }
        return parts.joined(separator: ", ")
    }
}

extension DiaryEntry {
    var quantityDescription: String {
        let q = quantity.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .g: return "\(q) g"
        case .ml: return "\(q) ml"
        case .serving: return "\(q) × \(servingLabel ?? String(localized: "porzione"))"
        }
    }
}

extension MealSlot: @retroactive Identifiable {
    public var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .breakfast: String(localized: "Colazione")
        case .lunch: String(localized: "Pranzo")
        case .dinner: String(localized: "Cena")
        case .snack: String(localized: "Spuntino")
        }
    }
}
