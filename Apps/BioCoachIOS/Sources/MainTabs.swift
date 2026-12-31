import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

/// 4-tab ADR-0012 root: Today (routines + pillar calendar), Train (FitNotes), Coach (BYOK AI), Health.
struct MainTabsView: View {
    @AppStorage(AppleHealthWriteback.enabledKey) var writesLocalRecords = false
    @State var writeback = AppleHealthWriteback()
    @State var conditioningRevision = 0
    @State private var coachHealthRecords: CoachHealthRecordRepository
    @State private var conditioningRepository: ConditioningSessionRepository
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
    @State var selectedTab: Int
    @State var analyticsSheetLens: AnalyticsLens?
    @State var showMilestones = false
    @State var goals: ProgressGoalStore
    @State var health: HealthStore
    @State var wellness: WellnessRoutineStore
    @State var dailyRoutine: DailyRoutineStore
    @Environment(\.scenePhase) var scenePhase
    @State var measurements: MeasurementCheckInStore
    @State private var planWriteQueue = PlanWriteQueue()
    @StateObject var trainingStore: TrainingSessionStore
    @StateObject var fitNotes: FitNotesWorkoutStore
    @StateObject var coachStore: CoachHarnessStore
    private let planRepository: any ActivityPlanStoring
    @State var showsCoachSetup = false
    @AppStorage(RoutineNotificationScheduler.enabledKey) var routineReminders = false
    @AppStorage(RoutineNotificationScheduler.routeKey) var reminderRoute = ""
    let styleRepository: any TrainingStyleRepositoryProtocol
    private let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    let scenario: AppLaunchScenario?
    let refreshAppleHealth: @MainActor () async -> Void
    let updateHealthObservation: @MainActor (Bool) async -> Void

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
        _coachHealthRecords =
            State(initialValue: scenario == nil ? .local : CoachHealthRecordRepository(file: nil))
        _conditioningRepository =
            State(initialValue: scenario == nil ? .local : ConditioningSessionRepository(file: nil))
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
            coachHealthRecords: coachHealthRecords,
            conditioningRepository: conditioningRepository,
            styleRepository: styleRepository,
            calendarSource: calendarSource,
            planWriteQueue: planWriteQueue,
            coachStore: coachStore,
            onDataChanged: {
                publishWidgetSnapshot()
                conditioningRevision += 1
            }
        )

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
        withTabLifecycle(
            tabBarContent(executor: executor, motivation: motivation, milestones: milestones)
        )
        .modifier(CoachOnboarding(
            store: .local,
            health: health,
            wellness: wellness,
            goals: goals,
            routine: dailyRoutine,
            shouldStartAutomatically: scenario == nil,
            onDeepDive: {
                coachStore.pendingPromptDraft = "Review my goals and routine after recent changes."
                selectedTab = 2
            },
            showsSetup: $showsCoachSetup
        ))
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
    }
}
