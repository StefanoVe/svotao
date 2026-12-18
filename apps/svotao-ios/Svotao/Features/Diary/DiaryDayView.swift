import NutritionCore
import SwiftData
import SwiftUI

/// One diary day (T021, R4 view ownership; T033, R5). This view keeps what must survive a day change: the toolbar
/// (the "Oggi" button and the calendar; the 002 "+" entry point is now the add tab in RootView's tab bar), the active energy of the day, and the week strip's
/// state (`today`, `anchorWeekStart`, `visibleWeekOffset`), which is passed down as bindings. The list is
/// `DiaryDayContent`, rebuilt for each day with `.id(day)`, so its queries, expanded cards and sheets reset on a day change.
struct DiaryDayView: View {
    @Binding var day: Date
    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeEnergyKcal: Double = 0
    /// Start of today. Refreshed on appear, on scene activation and on `.NSCalendarDayChanged`. A midnight rollover
    /// changes only this value, never `day` (R5).
    @State private var today = Day.today()
    /// The week that strip offset 0 shows. Set on a calendar pick and on "Oggi" (R5).
    @State private var anchorWeekStart = WeekStrip.weekStart(containing: Day.today(), calendar: .current)
    /// Whole weeks from `anchorWeekStart` for the visible page. Dragging the strip writes it, and it never changes `day` (FR-011).
    @State private var visibleWeekOffset = 0

    var body: some View {
        DiaryDayContent(
            day: $day,
            activeEnergyKcal: activeEnergyKcal,
            today: today,
            anchorWeekStart: anchorWeekStart,
            visibleWeekOffset: $visibleWeekOffset
        )
        .id(day)
        .task(id: day) {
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
            if phase == .active { refreshToday() }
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

    /// The compact calendar's binding. A pick selects the date and pages the strip to its week (no range limit, FR-013).
    private var pickedDay: Binding<Date> {
        Binding(
            get: { day },
            set: { picked in
                day = picked
                anchorWeekStart = WeekStrip.weekStart(containing: picked, calendar: calendar)
                visibleWeekOffset = 0
            })
    }

    /// "Oggi": selects today and pages the strip back to the current week (FR-012, US2-5).
    private func selectToday() {
        day = today
        anchorWeekStart = WeekStrip.weekStart(containing: today, calendar: calendar)
        visibleWeekOffset = 0
    }

    private func refreshToday() {
        today = Day.today(calendar: calendar)
    }

    #if DEBUG
    /// DEBUG-only in-app timing for quickstart Q6 (SC-006). It runs only with the launch argument `-diaryPerf`;
    /// without it nothing here has an effect. Output (stdout, flushed): `DIARYPERF open_ms=`, `DIARYPERF view_ms=`
    /// (once per launch) and `DIARYPERF switch_ms=` (once per day switch). Every mark is taken one main-queue hop after
    /// the goal card's `onAppear` (in `DiaryDayContent`), so the frame is committed. Wall-clock `CFAbsoluteTime` throughout.
    @MainActor
    enum Perf {
        static let enabled = ProcessInfo.processInfo.arguments.contains("-diaryPerf")
        /// Process start from the kernel (`kinfo_proc.kp_proc.p_starttime`), as `CFAbsoluteTime`.
        static let processStart: CFAbsoluteTime = {
            var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.stride
            guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { return CFAbsoluteTimeGetCurrent() }
            let started = info.kp_proc.p_starttime
            let unix = Double(started.tv_sec) + Double(started.tv_usec) / 1_000_000
            return Date(timeIntervalSince1970: unix).timeIntervalSinceReferenceDate
        }()
        /// First `DiaryDayView.onAppear` of this launch.
        static var viewAppearedAt: CFAbsoluteTime?
        static var openReported = false
        /// Set just before a switch writes `day`, read by the next goal card appearance.
        static var switchStartedAt: CFAbsoluteTime?
        static var switchRunStarted = false

        /// Records the first `DiaryDayView.onAppear`, the start of the `view_ms` mark.
        static func viewAppeared() {
            guard enabled, viewAppearedAt == nil else { return }
            viewAppearedAt = CFAbsoluteTimeGetCurrent()
        }

        /// Called by the goal card's `onAppear`. The first call ends `open_ms` and `view_ms`; later calls end a pending switch.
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

    /// `-diaryPerf` only: after 1.5 s, switches the day yesterday, today, yesterday… 20 times, 1 s apart. Each switch
    /// writes `day`, the same state a chip tap writes, and the next goal card appearance ends its measurement.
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
    /// Plain values copied from the entry when the parent builds the row. The body never touches the
    /// SwiftData model, so a row SwiftUI re-renders after the entry was deleted and saved cannot crash.
    private let categoryKey: String
    private let name: String
    private let quantityText: String
    private let isEstimate: Bool
    private let kcal: Int

    init(entry: DiaryEntry) {
        categoryKey = entry.food?.categoryKey ?? FoodCategoryIcon.fallback
        name = entry.displayName
        quantityText = entry.quantityDescription
        isEstimate = entry.isEstimate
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
            if isEstimate {
                Image(systemName: "questionmark.circle")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Stima")
            }
            Text("\(kcal) kcal").monospacedDigit()
        }
        .contentShape(Rectangle())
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
