import SpindleAnalytics
import SpindleClew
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
    @State private var clewHealthRecords: ClewHealthRecordRepository
    @State var cardio: CardioStore
    @AppStorage(SensorySafePreference.storageKey) var sensorySafeMode = false
    @AppStorage(SkyLook.storageKey) var appearance = SkyLook.day
    @State var path: [SpindleRoute]
    @State var sheet: SpindleSheet?
    @State var showsList = false
    @State var notice: String?
    /// Where a widget or reminder asked to go while something was still being entered.
    @State var waitingLink: SpindleLink?
    @State var chatDrafts = ClewChatDrafts()
    @State var goals: GoalStore
    @State var suggestions: SuggestionStore
    @State var health: HealthStore
    @State var wellness: WellnessRoutineStore
    @State var dailyRoutine: DailyRoutineStore
    @Environment(\.scenePhase) var scenePhase
    @State var measurements: MeasurementCheckInStore
    @State private var planWriteQueue = PlanWriteQueue()
    @StateObject var trainingStore: TrainingSessionStore
    @StateObject var fitNotes: FitNotesWorkoutStore
    @StateObject var clewStore: ClewHarnessStore
    @State var voice = VoiceInputStore()
    private let planRepository: ActivityPlanRepository
    @State var showsClewSetup = false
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
        _clewHealthRecords =
            State(initialValue: scenario == nil ? .local : ClewHealthRecordRepository(file: nil))
        let cardioRepo = scenario.map { ConditioningSessionRepository(file: nil, initial: $0.initialCardio) }
            ?? .local
        _cardio = State(initialValue: CardioStore(repository: cardioRepo))
        _path = State(initialValue: scenario?.initialPath ?? [])
        _sheet = State(initialValue: scenario?.initialSheet)
        _health = State(initialValue: health)
        _measurements = State(initialValue: measurements)
        _wellness = State(initialValue: scenario == nil
            ? WellnessRoutineStore()
            : WellnessRoutineStore(repository: WellnessRoutineRepository(file: nil)))
        let routine = scenario == nil
            ? DailyRoutineStore()
            : DailyRoutineStore(repository: DailyRoutineRepository(file: nil))
        _dailyRoutine = State(initialValue: routine)
        let goalRepo = scenario.map { BodyGoalRepository(initial: $0.initialBodyGoal) } ?? .local
        let goals = GoalStore(repository: goalRepo, routine: routine, health: health)
        _goals = State(initialValue: goals)
        _suggestions = State(initialValue: SuggestionStore(
            repository: scenario == nil ? .local : SuggestionRepository(),
            routine: routine,
            goals: goals,
            health: health
        ))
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
        _clewStore = StateObject(wrappedValue: Self.makeClewStore(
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
            suggestions: suggestions,
            dailyRoutine: dailyRoutine,
            planRepository: planRepository,
            memoryRepository: scenario == nil
                ? FileClewMemoryRepository.local
                : InMemoryClewMemoryRepository(),
            clewHealthRecords: clewHealthRecords,
            cardio: cardio,
            styleRepository: styleRepository,
            calendarSource: calendarSource,
            planWriteQueue: planWriteQueue,
            clewStore: clewStore,
            voice: voice,
            onDataChanged: {
                publishGlance()
                conditioningRevision += 1
            }
        )

        withLifecycle(stack(executor: executor))
            .modifier(ClewOnboarding(
                store: .local,
                health: health,
                wellness: wellness,
                goals: goals,
                routine: dailyRoutine,
                input: { analyticsInput },
                clew: clewStore,
                voice: voice,
                shouldStartAutomatically: scenario == nil,
                onDeepDive: { askClew("Review my goals and routine after recent changes.") },
                showsSetup: $showsClewSetup
            ))
            .sheet(item: $sheet) { item in
                sheetContent(item, executor: executor)
                    .environment(\.spindleSensorySafe, sensorySafeMode)
                    .tint(SpindlePalette.ink)
            }
            .tint(SpindlePalette.ink)
            .environment(\.spindleSensorySafe, sensorySafeMode)
            .spindleSky(appearance, calendar: health.calendar, now: health.now)
    }
}
