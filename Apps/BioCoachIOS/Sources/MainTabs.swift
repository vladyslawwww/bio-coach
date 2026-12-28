import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) var scenePhase
    @AppStorage(RecoveryReminderNotificationController.enabledPreferenceKey)
    var recoveryRemindersEnabled = false
    @AppStorage(RecoveryReminderNotificationController.quietStartPreferenceKey)
    var quietStartHour = 22
    @AppStorage(RecoveryReminderNotificationController.quietEndPreferenceKey)
    var quietEndHour = 7
    @AppStorage(RecoveryReminderNotificationController.discreetPreviewPreferenceKey)
    var discreetRecoveryPreviews = false
    @AppStorage(SensorySafePreference.storageKey)
    var sensorySafeMode = false
    @State var scenario: AppLaunchScenario
    @State var health: HealthStore
    @State var wellness: WellnessRoutineStore
    @StateObject var trainingStore: TrainingSessionStore
    @State var workouts: [WorkoutSession] = []
    @State var planChanges: [ActivityPlanChange] = []
    @State var savedPlans: [PlannedActivityBlock] = []
    @State var activityMatches: [ActivityMatch] = []
    @State var reminderModel = RecoveryReminderViewModel()
    let starterWeek: StarterWeek?
    @State var selectedTab: Int
    @State var showsCheckIn = false
    @State var hasLoadedWidgetInputs = false
    @State var workoutRefreshGeneration = 0
    let loadsDeviceWorkouts: Bool
    let planRepository: any ActivityPlanStoring
    let initialActivityPlans: [PlannedActivityBlock]
    let calendarSource: (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)?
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
        #if DEBUG
            calendarSource = initialScenario.isReleaseProof
                ? AppLaunchScenario.releaseProofCalendarSource
                : Self.defaultCalendarSource(for: initialScenario)
        #else
            calendarSource = Self.defaultCalendarSource(for: initialScenario)
        #endif
        _scenario = State(initialValue: initialScenario)
        _health = State(initialValue: health)
        _wellness = State(initialValue: initialScenario.isReleaseProof
            ? WellnessRoutineStore(repository: WellnessRoutineRepository(file: nil))
            : WellnessRoutineStore())
        _trainingStore = StateObject(wrappedValue: TrainingSessionStore(
            scenario: initialScenario,
            demoVerifier: TrainingSessionStore.defaultDemoVerifier(for: initialScenario)
        ))
        _selectedTab = State(initialValue: initialScenario
            .isHealthTab ? 1 :
            ((initialScenario == .starterWeekPlan || initialScenario == .calendarStarterWeek ||
                    initialScenario == .shortNightWindDown ||
                    initialScenario == .missedSessionRecovery) ? 3 : 0))
    }

    private static func defaultCalendarSource(
        for initialScenario: AppLaunchScenario
    ) -> (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? {
        initialScenario == .calendarStarterWeek
            ? InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "synthetic-training", title: "Training")]
            )
            : nil
    }

    var snapshots: [DailyHealthSnapshot] {
        let currentWorkouts = scenario.isReleaseProof ? trainingStore.state.history : workouts
        guard scenario == .empty || scenario.isReleaseProof else { return scenario.initialSnapshots }
        let trainingDays = currentWorkouts.map { session in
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

    var body: some View {
        lifecycleContent
    }
}
