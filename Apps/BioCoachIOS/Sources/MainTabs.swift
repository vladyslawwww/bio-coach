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
    @State private var wellness: WellnessRoutineStore
    @State private var workouts: [WorkoutSession] = []
    @State private var planChanges: [ActivityPlanChange] = []
    @State private var savedPlans: [PlannedActivityBlock] = []
    private let starterWeek: StarterWeek?
    @State private var selectedTab: Int
    @State private var showsCheckIn = false
    @State private var hasLoadedWidgetInputs = false
    @State private var workoutRefreshGeneration = 0
    private let loadsDeviceWorkouts: Bool
    private let planRepository: any ActivityPlanStoring
    private let initialActivityPlans: [PlannedActivityBlock]
    private let calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)?
    init(
        initialScenario: AppLaunchScenario,
        health: HealthStore,
        loadsDeviceWorkouts: Bool,
        starterWeek: StarterWeek? = nil,
        planRepository: (any ActivityPlanStoring)? = nil,
        initialActivityPlans: [PlannedActivityBlock] = []
    ) {
        self.loadsDeviceWorkouts = loadsDeviceWorkouts
        self.starterWeek = starterWeek
        self.planRepository = planRepository ?? ActivityPlanRepository.local
        self.initialActivityPlans = initialActivityPlans
        calendarSource = initialScenario == .calendarStarterWeek
            ? InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "synthetic-training", title: "Training")]
            )
            : nil
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _wellness = State(initialValue: WellnessRoutineStore())
        _selectedTab = State(initialValue: initialScenario
            .isHealthTab ? 1 :
            ((initialScenario == .starterWeekPlan || initialScenario == .calendarStarterWeek ||
                    initialScenario == .shortNightWindDown ||
                    initialScenario == .missedSessionRecovery) ? 3 : 0))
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
                starterWeek: starterWeek,
                todayPlans: savedPlans
                    .filter { health.calendar.isDate($0.startDate, inSameDayAs: health.now()) },
                planChanges: planChanges,
                canUndoPlanChange: canUndoPlanChange,
                onUndoPlanChange: undoPlanChange,
                wellnessStore: wellness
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
                    persists: scenario != .missedSessionRecovery,
                    startsOffline: scenario == .missedSessionRecovery,
                    workouts: snapshots.flatMap(\.workouts),
                    starterWeek: starterWeek,
                    repository: planRepository,
                    initialPlans: initialActivityPlans,
                    calendarSource: calendarSource,
                    sleep: snapshots.compactMap(\.sleep).last,
                    sleepEvidenceDay: snapshots.last(where: { $0.sleep != nil })?.day,
                    onOpenTraining: { selectedTab = 2 }
                )
            }
            .tabItem { Label("Plan", systemImage: "calendar") }
            .tag(3)
        }
        .onOpenURL(perform: openTodayWidgetLink)
        .onReceive(NotificationCenter.default.publisher(for: .bioCoachRecoveryReminderOpened)) { _ in
            selectedTab = 0
        }
        .task {
            await health.loadOnAppear()
            await refreshWorkouts()
            await refreshPlanChanges()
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
                Task { await refreshPlanChanges() }
            }
        }
        .onChange(of: selectedTab) {
            if selectedTab == 0 || selectedTab == 3 {
                Task { await refreshWorkouts() }
                Task { await refreshPlanChanges() }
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

    private func refreshPlanChanges() async {
        do {
            planChanges = try await planRepository.fetchChanges()
            savedPlans = try await planRepository.fetchAll()
        } catch {
            health.bannerMessage = "Could not load saved plan changes."
        }
    }

    private var canUndoPlanChange: Bool {
        guard let change = planChanges.last, change.canUndo else { return false }
        return savedPlans.first(where: { $0.id == change.planID }) == change.after
    }

    private func undoPlanChange(_ change: ActivityPlanChange) {
        Task {
            do {
                _ = try await planRepository.undo(changeID: change.id, changedAt: Date(), undoID: UUID())
                await refreshPlanChanges()
            } catch {
                health.bannerMessage = "This plan changed again, so the undo is no longer current."
                await refreshPlanChanges()
            }
        }
    }
}
