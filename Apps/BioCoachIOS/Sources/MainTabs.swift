import BioCoachDomain
import BioCoachSync
import OSLog
import SwiftUI
import WidgetKit

extension Notification.Name {
    static let bioCoachWatchWorkoutSaved = Self("bioCoachWatchWorkoutSaved")
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var scenario: AppLaunchScenario
    @State private var health: HealthStore
    @State private var workouts: [WorkoutSession] = []
    @State private var selectedTab: Int
    @State private var showsCheckIn = false
    @State private var hasLoadedWidgetInputs = false
    @State private var workoutRefreshGeneration = 0
    private let loadsDeviceWorkouts: Bool
    init(initialScenario: AppLaunchScenario, health: HealthStore, loadsDeviceWorkouts: Bool) {
        self.loadsDeviceWorkouts = loadsDeviceWorkouts
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _selectedTab = State(initialValue: initialScenario.isHealthTab ? 1 : 0)
    }

    private var snapshots: [DailyHealthSnapshot] {
        guard scenario == .empty else { return scenario.initialSnapshots }
        let trainingDays = workouts.map { session in
            let day = Calendar.current.startOfDay(for: session.startedAt)
            return DailyHealthSnapshot(
                id: DailyHealthSnapshot.dayIdentifier(for: day, calendar: .current),
                day: day,
                steps: 0,
                activeEnergyKcal: 0,
                workouts: [session]
            )
        }
        return HealthSnapshotMerger().merge(health.snapshots + trainingDays)
    }

    private var widgetSnapshot: TodayWidgetSnapshot? {
        guard loadsDeviceWorkouts, hasLoadedWidgetInputs else { return nil }
        let date = health.now()
        let calendar = health.calendar
        let dayID = DailyHealthSnapshot.dayIdentifier(for: date, calendar: calendar)
        let hasLocalWorkout = workouts.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
        let hasImportedWorkout = health.snapshots.contains { snapshot in
            snapshot.workouts.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
        }
        return TodayWidgetSnapshot(
            date: date,
            calendar: calendar,
            hasCheckIn: health.manualByDayId[dayID] != nil,
            hasWorkout: hasLocalWorkout || hasImportedWorkout
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(scenario: $scenario, selectedTab: $selectedTab, snapshots: snapshots)
                .tabItem { Label("Today", systemImage: "gauge") }
                .tag(0)
            HealthView(store: health, showsCheckIn: $showsCheckIn)
                .tabItem { Label("Health", systemImage: "heart") }
                .tag(1)
            TrainingView(onWorkoutSaved: {
                Task { await refreshWorkouts() }
            })
            .tabItem { Label("Training", systemImage: "dumbbell") }
            .tag(2)
            NavigationStack { CalendarPlanView(workouts: snapshots.flatMap(\.workouts)) }
                .tabItem { Label("Plan", systemImage: "calendar") }
                .tag(3)
        }
        .onOpenURL(perform: openTodayWidgetLink)
        .task {
            await health.loadOnAppear()
            await refreshWorkouts()
            hasLoadedWidgetInputs = true
        }
        .onChange(of: widgetSnapshot) { _, snapshot in
            publishWidgetSnapshot(snapshot)
        }
        .onReceive(NotificationCenter.default
            .publisher(for: UIApplication.significantTimeChangeNotification))
        { _ in
            publishWidgetSnapshot(widgetSnapshot, refreshTimeline: true)
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                .receive(on: DispatchQueue.main)
        ) { _ in
            Task { await refreshWorkouts() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await refreshWorkouts() }
            }
        }
        .onChange(of: selectedTab) {
            if selectedTab == 0 || selectedTab == 3 {
                Task { await refreshWorkouts() }
            }
        }
    }

    private func openTodayWidgetLink(_ url: URL) {
        switch TodayWidgetLink(url: url) {
        case .today:
            selectedTab = 0
        case .checkIn:
            selectedTab = 1
            showsCheckIn = true
        case .training:
            selectedTab = 2
        case nil:
            break
        }
    }

    private func refreshWorkouts() async {
        guard loadsDeviceWorkouts else { return }
        workoutRefreshGeneration += 1
        let generation = workoutRefreshGeneration
        do {
            let savedWorkouts = try await TrainingSessionStore.localRepository.fetchAll()
            guard generation == workoutRefreshGeneration else { return }
            workouts = savedWorkouts
        } catch {
            guard generation == workoutRefreshGeneration else { return }
            health.bannerMessage = "Could not load saved workouts."
        }
    }

    private func publishWidgetSnapshot(_ snapshot: TodayWidgetSnapshot?, refreshTimeline: Bool = false) {
        guard let snapshot, let file = TodayWidgetSnapshot.sharedFile else { return }
        do {
            let changed = try snapshot.writeIfChanged(to: file)
            if changed || refreshTimeline {
                WidgetCenter.shared.reloadTimelines(ofKind: TodayWidgetSnapshot.widgetKind)
            }
        } catch {
            Logger(subsystem: "dev.biocoach.ios", category: "widget")
                .error("Could not save Today widget snapshot.")
        }
    }
}
