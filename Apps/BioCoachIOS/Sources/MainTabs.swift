import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

extension Notification.Name {
    static let bioCoachWatchWorkoutSaved = Self("bioCoachWatchWorkoutSaved")
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var scenario: AppLaunchScenario
    @State private var health: HealthStore
    @State private var workouts: [WorkoutSession] = []
    private let starterWeek: StarterWeek?
    @State private var selectedTab: Int
    @State private var showsCheckIn = false
    @State private var hasLoadedWidgetInputs = false
    @State private var workoutRefreshGeneration = 0
    private let loadsDeviceWorkouts: Bool
    init(
        initialScenario: AppLaunchScenario,
        health: HealthStore,
        loadsDeviceWorkouts: Bool,
        starterWeek: StarterWeek? = nil
    ) {
        self.loadsDeviceWorkouts = loadsDeviceWorkouts
        self.starterWeek = starterWeek
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _selectedTab = State(initialValue: initialScenario
            .isHealthTab ? 1 : (initialScenario == .starterWeekPlan ? 3 : 0))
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
        let recordedWorkouts = workouts + health.snapshots.flatMap(\.workouts)
        return TodayWidgetSnapshot(
            date: date,
            calendar: calendar,
            hasCheckIn: health.manualByDayId[dayID] != nil,
            hasWorkout: recordedWorkouts.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                scenario: $scenario,
                selectedTab: $selectedTab,
                snapshots: snapshots,
                starterWeek: starterWeek
            )
            .tabItem { Label("Today", systemImage: "gauge") }
            .tag(0)
            HealthView(store: health, workouts: workouts, showsCheckIn: $showsCheckIn)
                .tabItem { Label("Health", systemImage: "heart") }
                .tag(1)
            TrainingView(
                starterRecommendation: starterWeek?.nextSession?.recommendation,
                onWorkoutSaved: { Task { await refreshWorkouts() } }
            )
            .tabItem { Label("Training", systemImage: "dumbbell") }
            .tag(2)
            NavigationStack {
                CalendarPlanView(
                    workouts: snapshots.flatMap(\.workouts),
                    starterWeek: starterWeek,
                    onOpenTraining: { selectedTab = 2 }
                )
            }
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
            TodayWidgetSync.publish(snapshot)
        }
        .onReceive(NotificationCenter.default
            .publisher(for: UIApplication.significantTimeChangeNotification))
        { _ in
            TodayWidgetSync.publish(widgetSnapshot, refreshTimeline: true)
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
}
