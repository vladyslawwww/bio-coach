import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import SwiftUI

private struct WatchWorkoutSink: WatchSessionSinkProtocol {
    let repository: any WorkoutSessionRepositoryProtocol

    func containsSession(id: UUID) async throws -> Bool {
        try await repository.fetch(id: id) != nil
    }

    func saveSession(_ session: WorkoutSession) async throws {
        try await repository.upsert(session)
        NotificationCenter.default.post(name: .bioCoachWatchWorkoutSaved, object: nil)
    }
}

private func calendarSource(
    for scenario: AppLaunchScenario?
) -> (any CalendarDataSourceProtocol & CalendarEventWriterProtocol)? {
    switch scenario {
    case .calendarMovementBreaks:
        InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")]
        )
    case .calendarRoutinePause:
        InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "personal", title: "Personal")],
            busyWindows: [AppLaunchScenario.routinePauseCalendarWindow]
        )
    default:
        nil
    }
}

private enum AppLaunchRepositories {
    static let todayPlanRepository: ActivityPlanRepository = {
        let dayStart = AppLaunchScenario.fixtureDayStart
        let walkID: uuid_t = (54, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        let standingID: uuid_t = (55, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        return ActivityPlanRepository(file: nil, initialPlans: [
            PlannedActivityBlock(
                id: UUID(uuid: walkID),
                activityKind: .walk,
                startDate: dayStart.addingTimeInterval(10 * 3600),
                endDate: dayStart.addingTimeInterval(10 * 3600 + 900),
                createdAt: dayStart
            ),
            PlannedActivityBlock(
                id: UUID(uuid: standingID),
                activityKind: .standingBreak,
                startDate: dayStart.addingTimeInterval(14 * 3600),
                endDate: dayStart.addingTimeInterval(14 * 3600 + 300),
                createdAt: dayStart
            ),
        ])
    }()
}

@main
struct BioCoachIOSApp: App {
    private static let missedSessionRecoveryRepository = ActivityPlanRepository(file: nil)

    private static let planChangeSummaryRepository: ActivityPlanRepository = {
        let day = AppLaunchScenario.fixtureDayStart
        let idBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)
        let firstChangeBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3)
        let secondChangeBytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4)
        let id = UUID(uuid: idBytes)
        let before = PlannedActivityBlock(
            id: id,
            activityKind: .gym,
            startDate: day,
            endDate: day + 3600,
            createdAt: day
        )
        let firstAfter = before.rescheduled(by: 86400)
        let latest = before.rescheduled(by: 172_800)
        return ActivityPlanRepository(
            file: nil,
            initialPlans: [latest],
            initialChanges: [
                ActivityPlanChange(
                    id: UUID(uuid: firstChangeBytes),
                    planID: id,
                    before: before,
                    after: firstAfter,
                    reason: "The first time did not fit your selected availability.",
                    changedAt: day + 86400
                ),
                ActivityPlanChange(
                    id: UUID(uuid: secondChangeBytes),
                    planID: id,
                    before: firstAfter,
                    after: latest,
                    reason: "A later opening fit the saved session.",
                    changedAt: day + 172_800
                ),
            ]
        )
    }()

    private let launchScenario = AppLaunchScenario.current()
    private let watchReceiver = WatchConnectivityReceiver(
        receiver: WatchSessionIngestor(sink: WatchWorkoutSink(repository: TrainingSessionStore
                .localRepository))
    )

    init() {
        RecoveryReminderNotificationController.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            switch launchScenario {
            case .training, .trainingOffline, .trainingError:
                TrainingView()
            case .calendarPlan, .calendarActivityReview, .calendarOffline, .calendarMovementBreaks,
                 .calendarRoutinePause:
                NavigationStack {
                    CalendarPlanView(
                        persists: false,
                        startsOffline: launchScenario == .calendarOffline,
                        importedActivities: launchScenario == .calendarActivityReview
                            ? [AppLaunchScenario.activityReviewLifting]
                            : [],
                        initialPlans: launchScenario == .calendarActivityReview
                            ? [AppLaunchScenario.activityReviewPlan]
                            : [],
                        routineRepository: launchScenario == .calendarRoutinePause
                            ? WellnessRoutineRepository(file: nil)
                            : nil,
                        calendarSource: calendarSource(for: launchScenario),
                        selectedCalendarIds: launchScenario == .calendarMovementBreaks ? ["work"] :
                            launchScenario == .calendarRoutinePause ? ["personal"] : [],
                        initialTargetCalendarId: launchScenario == .calendarMovementBreaks ? "work" : nil,
                        initialAvailability: launchScenario == .calendarRoutinePause
                            ? DateInterval(
                                start: AppLaunchScenario.routinePauseStartDate,
                                end: AppLaunchScenario.routinePauseStartDate.addingTimeInterval(5 * 86400)
                            )
                            : nil
                    )
                    .environmentObject(CoachingTrialController())
                }
            case .intake, .intakePopulated, .intakeOffline, .intakeError, .intakeComplete,
                 .intakeSourcesMissing, .intakeSourcesDenied:
                intakeScenarioContent(launchScenario)
                    .environmentObject(CoachingTrialController())
            default:
                rootContent()
                    .environmentObject(CoachingTrialController())
            }
        }
    }

    @ViewBuilder
    private func intakeScenarioContent(_ scenario: AppLaunchScenario?) -> some View {
        let answers = intakeScenarioAnswers(scenario)
        IntakeGateView(
            profileID: "synthetic-intake-profile",
            store: IntakeDraftStore(file: nil),
            healthStore: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied
                ? HealthStore.makeForScenario(scenario ?? .intake)
                : nil,
            requiresSourceSetup: scenario == .intakeSourcesMissing || scenario == .intakeSourcesDenied,
            starterWeekRepository: InMemoryStarterWeekRepository(),
            initialAnswers: answers,
            isOffline: scenario == .intakeOffline,
            startsWithLoadError: scenario == .intakeError
        ) { starterWeek in
            ContentView(
                initialScenario: .empty,
                health: HealthStore.makeForScenario(.empty),
                loadsDeviceWorkouts: false,
                starterWeek: starterWeek
            )
        }
    }

    private func intakeScenarioAnswers(_ scenario: AppLaunchScenario?) -> [IntakeQuestion: String] {
        switch scenario {
        case .intakePopulated:
            [.goals: "Build strength"]
        case .intakeComplete:
            [
                .goals: "Improve strength",
                .schedule: "Two flexible days",
                .equipment: "Home equipment",
                .constraints: "Keep sessions brief",
                .currentTraining: "Restarting after a break",
                .eatingHabits: "Mostly home-cooked meals",
                .sleep: "Schedule varies",
                .supplements: "None currently",
                .recurringObstacles: "Getting started can be hard",
            ]
        case .empty, .intake, .intakeOffline, .intakeError, .populated, .midweekPattern,
             .lateBedtimeAlert,
             .shortNightWindDown,
             .adhdLowEnergy, .offline, .error, .training, .trainingOffline, .trainingError,
             .calendarPlan, .calendarActivityReview, .calendarOffline, .calendarMovementBreaks,
             .calendarRoutinePause, .healthEmpty,
             .healthPopulated,
             .healthPermissionNotDetermined, .healthPermissionDenied, .healthOffline, .healthError,
             .healthNutritionIncomplete,
             .intakeSourcesMissing, .intakeSourcesDenied, .starterWeek, .starterWeekPlan,
             .calendarStarterWeek, .todayPlannedActivity,
             .missedSessionRecovery, .planChanged, nil:
            [:]
        }
    }

    @ViewBuilder
    private func rootContent() -> some View {
        if launchScenario == nil {
            let healthStore = makeHealthStore()
            IntakeGateView(
                profileID: "primary",
                store: .local,
                healthStore: healthStore,
                requiresSourceSetup: true
            ) { starterWeek in
                ContentView(
                    initialScenario: .empty,
                    health: healthStore,
                    loadsDeviceWorkouts: true,
                    starterWeek: starterWeek
                )
            }
            .task { watchReceiver.activate() }
        } else {
            let planRepository: (any ActivityPlanStoring)? = switch launchScenario {
            case .some(.missedSessionRecovery): Self.missedSessionRecoveryRepository
            case .some(.todayPlannedActivity): AppLaunchRepositories.todayPlanRepository
            case .some(.planChanged): Self.planChangeSummaryRepository
            case .some(.calendarStarterWeek): ActivityPlanRepository(file: nil)
            default: nil
            }
            ContentView(
                initialScenario: launchScenario ?? .empty,
                health: makeHealthStore(),
                loadsDeviceWorkouts: false,
                starterWeek: syntheticStarterWeek,
                planRepository: planRepository,
                initialActivityPlans: syntheticRecoveryPlans
            )
        }
    }

    private var syntheticStarterWeek: StarterWeek? {
        guard
            launchScenario == .starterWeek || launchScenario == .starterWeekPlan ||
            launchScenario == .calendarStarterWeek else { return nil }
        return StarterWeek(sessions: [
            StarterWeekSession(
                id: 0,
                dayLabel: "Monday",
                focus: "Full body · strength",
                exerciseName: "Goblet Squat",
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            ),
            StarterWeekSession(
                id: 1,
                dayLabel: "Thursday",
                focus: "Full body · practice",
                exerciseName: "Dumbbell Row",
                target: TrainingSetTarget(loadKg: nil, reps: 8, sets: 2)
            ),
        ])
    }

    private var syntheticRecoveryPlans: [PlannedActivityBlock] {
        if launchScenario == .adhdLowEnergy {
            let start = AppLaunchScenario.fixtureDayStart.addingTimeInterval(20 * 3600)
            return [PlannedActivityBlock(
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600)
            )]
        }
        if launchScenario == .shortNightWindDown {
            let start = AppLaunchScenario.fixtureDayStart
            return [
                PlannedActivityBlock(
                    activityKind: .gym,
                    startDate: start.addingTimeInterval(20 * 3600),
                    endDate: start.addingTimeInterval(21 * 3600)
                ),
                PlannedActivityBlock(
                    activityKind: .walk,
                    startDate: start.addingTimeInterval(22.5 * 3600),
                    endDate: start.addingTimeInterval(22.75 * 3600)
                ),
            ]
        }
        guard launchScenario == .missedSessionRecovery else { return [] }
        let start = AppLaunchScenario.fixtureDayStart
        let bytes: uuid_t = (52, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
        return [PlannedActivityBlock(
            id: UUID(uuid: bytes),
            activityKind: .gym,
            startDate: start,
            endDate: start.addingTimeInterval(3600),
            createdAt: start
        )]
    }

    private func makeHealthStore() -> HealthStore {
        #if DEBUG
            if let launchScenario {
                return HealthStore.makeForScenario(launchScenario)
            }
        #endif
        return HealthStore.makeLive()
    }
}
