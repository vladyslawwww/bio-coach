import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

/// Minimal 3-tab ADR-0012 root: Train (FitNotes), Coach (BYOK AI harness), Health (1-tap glance).
struct MainTabsView: View {
    @AppStorage(SensorySafePreference.storageKey) private var sensorySafeMode = false
    @State private var selectedTab: Int
    @State private var analyticsSheetLens: AnalyticsLens?
    @State private var showMilestones = false
    @State var goals: ProgressGoalStore
    @State var health: HealthStore
    @State var wellness: WellnessRoutineStore
    @Environment(\.scenePhase) private var scenePhase
    @State var measurements: MeasurementCheckInStore
    @State private var planWriteQueue = PlanWriteQueue()
    @StateObject var trainingStore: TrainingSessionStore
    @StateObject var fitNotes: FitNotesWorkoutStore
    @StateObject var coachStore: CoachHarnessStore
    private let planRepository: any ActivityPlanStoring
    let styleRepository: any TrainingStyleRepositoryProtocol
    private let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    private let scenario: AppLaunchScenario?

    init(scenario: AppLaunchScenario?, health: HealthStore) {
        self.scenario = scenario
        _selectedTab = State(initialValue: scenario?.defaultTab ?? 0)
        _health = State(initialValue: health)
        _goals =
            State(initialValue: ProgressGoalStore(repository: scenario == nil ? .local :
                    ProgressGoalRepository()))
        _measurements = State(initialValue: MeasurementCheckInStore(
            repository: scenario == nil ? MeasurementCheckInRepository
                .local : MeasurementCheckInRepository(file: nil),
            healthSource: health.dataSource
        ))
        _wellness = State(initialValue: scenario == nil
            ? WellnessRoutineStore()
            : WellnessRoutineStore(repository: WellnessRoutineRepository(file: nil)))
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
            planRepository: planRepository,
            memoryRepository: scenario == nil
                ? FileCoachMemoryRepository.local
                : InMemoryCoachMemoryRepository(),
            styleRepository: styleRepository,
            calendarSource: calendarSource,
            planWriteQueue: planWriteQueue,
            approve: { await coachStore.approveTool($0) },
            onDataChanged: { publishWidgetSnapshot() }
        )

        let shouldSync = scenePhase == .active && health.authStatus.canQueryHealthData
            && health.sourceConnections.shouldFetchAppleHealth
        let motivation = dailyMotivation
        TabView(selection: $selectedTab) {
            FitNotesTrainView(
                trainingStore: trainingStore,
                fitNotes: fitNotes,
                motivation: motivation,
                onWorkoutSaved: { publishWidgetSnapshot() },
                onOpenAnalytics: { analyticsSheetLens = .training },
                onOpenMilestones: { showMilestones = true }
            )
            .tabItem { Label("Train", systemImage: "dumbbell.fill") }
            .tag(0)

            CoachChatView(store: coachStore, executor: executor)
                .tabItem { Label("Coach", systemImage: "sparkles") }
                .tag(1)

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
            .tag(2)
        }
        .tint(BioColor.strength)
        .sheet(isPresented: $showMilestones) {
            ProgressMilestonesSheet(milestones: executor.progressMilestones(), goals: goals)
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
                    selectedTab = 1
                }
            )
            .environment(\.bioSensorySafe, sensorySafeMode)
        }
        .environment(\.bioSensorySafe, sensorySafeMode)
        .task { await loadTrainingAndHealth() }
        .task(id: shouldSync) { await syncWeighInsIfNeeded(active: shouldSync) }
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
