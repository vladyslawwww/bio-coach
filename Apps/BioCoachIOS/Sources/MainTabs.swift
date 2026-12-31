import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

/// 4-tab ADR-0012 root: Today (routines + pillar calendar), Train (FitNotes), Coach (BYOK AI), Health.
struct MainTabsView: View {
    @AppStorage(SensorySafePreference.storageKey) private var sensorySafeMode = false
    @State private var selectedTab: Int
    @State private var analyticsSheetLens: AnalyticsLens?
    @State private var showMilestones = false
    @State var goals: ProgressGoalStore
    @State var health: HealthStore
    @State var wellness: WellnessRoutineStore
    @State var dailyRoutine: DailyRoutineStore
    @Environment(\.scenePhase) private var scenePhase
    @State var measurements: MeasurementCheckInStore
    @State private var planWriteQueue = PlanWriteQueue()
    @StateObject var trainingStore: TrainingSessionStore
    @StateObject var fitNotes: FitNotesWorkoutStore
    @StateObject var coachStore: CoachHarnessStore
    @State private var voice = VoiceInputStore()
    private let planRepository: any ActivityPlanStoring
    let styleRepository: any TrainingStyleRepositoryProtocol
    private let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    private let scenario: AppLaunchScenario?
    private let refreshAppleHealth: @MainActor () async -> Void
    private let updateHealthObservation: @MainActor (Bool) async -> Void

    init(
        scenario: AppLaunchScenario?,
        health: HealthStore,
        measurements: MeasurementCheckInStore,
        refreshAppleHealth: @escaping @MainActor () async -> Void,
        updateHealthObservation: @escaping @MainActor (Bool) async -> Void
    ) {
        self.refreshAppleHealth = refreshAppleHealth
        self.updateHealthObservation = updateHealthObservation
        self.scenario = scenario
        _selectedTab = State(initialValue: scenario?.defaultTab ?? 0)
        _health = State(initialValue: health)
        _goals =
            State(initialValue: ProgressGoalStore(repository: scenario == nil ? .local :
                    ProgressGoalRepository()))
        _measurements = State(initialValue: measurements)
        _wellness = State(initialValue: scenario == nil
            ? WellnessRoutineStore()
            : WellnessRoutineStore(repository: WellnessRoutineRepository(file: nil)))
        _dailyRoutine = State(initialValue: scenario == nil
            ? DailyRoutineStore()
            : DailyRoutineStore(repository: DailyRoutineRepository(file: nil)))
        let resolvedTraining = TrainingSessionStore(scenario: scenario ?? .empty)
        _trainingStore = StateObject(wrappedValue: resolvedTraining)
        _fitNotes = StateObject(wrappedValue: FitNotesWorkoutStore())
        let resolvedStyleRepo: any TrainingStyleRepositoryProtocol = scenario == nil
            ? FileTrainingStyleRepository.local
            : InMemoryTrainingStyleRepository()
        styleRepository = resolvedStyleRepo
        calendarSource = scenario == nil
            ? EventKitCalendarDataSource()
            : InMemoryCalendarDataSource(status: .denied)
        _coachStore = StateObject(wrappedValue: Self.makeCoachStore(
            for: scenario,
            styleRepo: resolvedStyleRepo
        ))
        planRepository = scenario == nil ? ActivityPlanRepository.local : ActivityPlanRepository(file: nil)
    }

    var body: some View {
        let executor = BioCoachAppToolExecutor(
            trainingStore: trainingStore,
            fitNotes: fitNotes,
            health: health,
            wellness: wellness,
            measurements: measurements,
            goals: goals,
            dailyRoutine: dailyRoutine,
            planRepository: planRepository,
            memoryRepository: scenario == nil
                ? FileCoachMemoryRepository.local
                : InMemoryCoachMemoryRepository(),
            styleRepository: styleRepository,
            calendarSource: calendarSource,
            planWriteQueue: planWriteQueue,
            coachStore: coachStore,
            voice: voice,
            approve: { await coachStore.approveTool($0) },
            onDataChanged: { publishWidgetSnapshot() }
        )

        let shouldSync = scenePhase == .active && health.canRefreshAppleHealth
        let motivation = dailyMotivation
        let milestones = executor.progressMilestones()
        let analyticsInput = HistoricalAnalytics3DEngine.Input(
            workouts: trainingStore.state.history,
            healthSnapshots: health.snapshots,
            wellnessSnapshot: wellness.snapshot,
            measurements: measurements.snapshot,
            referenceDate: health.now(),
            calendar: health.calendar
        )
        TabView(selection: $selectedTab) {
            TodayView(
                health: health,
                wellness: wellness,
                measurements: measurements,
                dailyRoutine: dailyRoutine,
                trainingStore: trainingStore,
                goals: goals,
                milestones: milestones,
                onOpenTrain: {
                    fitNotes.jumpToToday()
                    selectedTab = 1
                },
                onOpenAnalytics: { lens in analyticsSheetLens = lens },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Today", systemImage: "sun.horizon.fill") }
            .tag(0)

            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                motivation: motivation,
                preferredMVSMinutes: dailyRoutine.archive.config.preferredMVSMinutes,
                onWorkoutSaved: { publishWidgetSnapshot() },
                onOpenAnalytics: { analyticsSheetLens = .training },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Train", systemImage: "dumbbell.fill") }
            .tag(1)

            CoachChatView(store: coachStore, voice: voice, executor: executor)
                .tabItem { Label("Coach", systemImage: "sparkles") }
                .tag(2)

            MinimalHealthView(
                health: health,
                wellness: wellness,
                measurements: measurements,
                goals: goals,
                motivation: motivation,
                sensorySafeMode: $sensorySafeMode,
                onOpenAnalytics: { lens in analyticsSheetLens = lens },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Health", systemImage: "heart.fill") }
            .tag(3)
        }
        .tint(BioColor.strength)
        .sheet(isPresented: $showMilestones) {
            ProgressMilestonesSheet(
                milestones: milestones,
                goals: goals,
                calendarInput: analyticsInput,
                pillarThresholds: dailyRoutine.archive.config.pillarThresholds
            )
            .environment(\.bioSensorySafe, sensorySafeMode)
        }
        .sheet(item: $analyticsSheetLens) { lens in
            AnalyticsExplorerView(
                initialLens: lens,
                trainingStore: trainingStore,
                health: health,
                wellness: wellness,
                measurements: measurements,
                goals: goals,
                onAskCoach: { prompt in
                    coachStore.pendingPromptDraft = prompt
                    selectedTab = 2
                }
            )
            .environment(\.bioSensorySafe, sensorySafeMode)
        }
        .environment(\.bioSensorySafe, sensorySafeMode)
        .task { await loadTrainingAndHealth() }
        .task(id: shouldSync) {
            if shouldSync {
                await refreshAppleHealth()
            }
        }
        .task(id: health.appleHealthBackgroundDelivery) {
            guard let enabled = health.appleHealthBackgroundDelivery else { return }
            await updateHealthObservation(enabled)
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .bioCoachWatchWorkoutSaved)
                .receive(on: DispatchQueue.main)
        ) { _ in
            Task {
                await trainingStore.loadHistory()
                publishWidgetSnapshot()
            }
        }
    }
}
