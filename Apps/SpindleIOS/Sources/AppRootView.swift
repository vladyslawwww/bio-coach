import SpindleAnalytics
import SpindleCoach
import SpindleDomain
import SpindlePersistence
import SpindleSync
import SwiftUI

/// The app is one stack: the day on top, and each push goes one level deeper (ADR-0017). Quick logs are
/// sheets.
struct AppRootView: View {
    @AppStorage(AppleHealthWriteback.enabledKey) var writesLocalRecords = false
    @State var writeback = AppleHealthWriteback()
    @State var conditioningRevision = 0
    @State private var coachHealthRecords: CoachHealthRecordRepository
    @State private var conditioningRepository: ConditioningSessionRepository
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
    @AppStorage(SpindleAppearance.storageKey) var appearance = SpindleAppearance.indigo
    @State var path: [SpindleRoute]
    @State var sheet: SpindleSheet?
    @State var showsList = false
    @State var notice: String?
    /// Where a widget or reminder asked to go while something was still being entered.
    @State var waitingLink: SpindleLink?
    @State var chatDrafts = CoachChatDrafts()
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
    @State var voice = VoiceInputStore()
    private let planRepository: ActivityPlanRepository
    @State var showsCoachSetup = false
    /// False until routine data matches the disk, which widgets and Live Activities also write to.
    @State var routineIsCurrent = false
    @State var hasLoadedRoutine = false
    /// The Watch taps the loaded records count.
    @State var savedWatchTaps: [UUID]?
    @AppStorage(RoutineReminderScheduler.enabledKey) var routineReminders = false
    @AppStorage(SpindleAppDelegate.linkKey) var notificationLink = ""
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
        _path = State(initialValue: scenario?.initialPath ?? [])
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
        let resolvedTraining = TrainingSessionStore(scenario: scenario)
        _trainingStore = StateObject(wrappedValue: resolvedTraining)
        _fitNotes = StateObject(wrappedValue: FitNotesWorkoutStore(now: health.now))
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
        let executor = SpindleAppToolExecutor(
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
            voice: voice,
            onDataChanged: {
                publishGlance()
                conditioningRevision += 1
            }
        )

        withLifecycle(stack(executor: executor))
            .modifier(CoachOnboarding(
                store: .local,
                health: health,
                wellness: wellness,
                goals: goals,
                routine: dailyRoutine,
                coach: coachStore,
                voice: voice,
                shouldStartAutomatically: scenario == nil,
                onDeepDive: { askCoach("Review my goals and routine after recent changes.") },
                showsSetup: $showsCoachSetup
            ))
            .sheet(item: $sheet) { item in
                sheetContent(item, executor: executor)
                    .environment(\.spindleSensorySafe, sensorySafeMode)
                    .tint(SpindlePalette.ink)
            }
            .tint(SpindlePalette.ink)
            .environment(\.spindleSensorySafe, sensorySafeMode)
            .preferredColorScheme(appearance.colorScheme)
    }
}
