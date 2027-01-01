import Foundation
import SpindleAnalytics
import SpindleCoach
import SpindleDomain
import SpindlePersistence
import SpindleSync

/// Live on-device tool executor connecting the BYOK AI harness to every Spindle store and repository.
@MainActor
final class SpindleAppToolExecutor: BYOKHarnessToolExecutorProtocol {
    var reviewOnly = false
    var verifiedVideos: [String: String] = [:]
    var researchImages: [String: String] = [:]
    let trainingStore: TrainingSessionStore
    let fitNotes: FitNotesWorkoutStore
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let measurements: MeasurementCheckInStore
    let goals: ProgressGoalStore
    let dailyRoutine: DailyRoutineStore
    let planRepository: ActivityPlanRepository
    let mesocycleRepository: any MesocycleRepositoryProtocol
    let coachHealthRecords: CoachHealthRecordRepository
    let conditioningRepository: ConditioningSessionRepository
    let memoryRepository: any CoachMemoryRepositoryProtocol
    let styleRepository: any TrainingStyleRepositoryProtocol
    let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    let planWriteQueue: PlanWriteQueue
    weak var coachStore: CoachHarnessStore?
    let voice: VoiceInputStore
    let onDataChanged: @MainActor () -> Void

    nonisolated var toolDefinitions: [BYOKToolDefinition] {
        SpindleToolCatalog.all
    }

    nonisolated func allowsParallelRead(_ call: BYOKToolCall) -> Bool {
        switch call.name {
        case "get_cardio", "get_coach_profile", "get_overview", "get_workouts", "get_exercise_progress",
             "analyze_training_progress",
             "get_routines", "get_health", "get_deep_analytics", "get_schedule", "get_calendar_conflicts",
             "get_app_records", "get_app_settings", "get_nutrition_targets", "get_progress_photos",
             "get_apple_health_samples", "get_apple_health_types", "get_apple_health_series",
             "get_apple_health_clinical_record", "calculate", "summarize_numbers":
            true
        default:
            false
        }
    }

    init(
        trainingStore: TrainingSessionStore,
        fitNotes: FitNotesWorkoutStore,
        health: HealthStore,
        wellness: WellnessRoutineStore,
        measurements: MeasurementCheckInStore,
        goals: ProgressGoalStore = ProgressGoalStore(),
        dailyRoutine: DailyRoutineStore = DailyRoutineStore(repository: DailyRoutineRepository()),
        planRepository: ActivityPlanRepository,
        memoryRepository: any CoachMemoryRepositoryProtocol,
        coachHealthRecords: CoachHealthRecordRepository = .local,
        conditioningRepository: ConditioningSessionRepository = .local,
        mesocycleRepository: any MesocycleRepositoryProtocol = FileMesocycleRepository(
            file: URL.applicationSupportDirectory.appending(path: "Spindle/active-mesocycle.json")
        ),
        styleRepository: any TrainingStyleRepositoryProtocol =
            FileTrainingStyleRepository.local,
        calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol =
            EventKitCalendarDataSource(),
        planWriteQueue: PlanWriteQueue = PlanWriteQueue(),
        coachStore: CoachHarnessStore? = nil,
        voice: VoiceInputStore = VoiceInputStore(),
        onDataChanged: @escaping @MainActor () -> Void
    ) {
        self.coachStore = coachStore
        self.voice = voice
        self.trainingStore = trainingStore
        self.fitNotes = fitNotes
        self.health = health
        self.wellness = wellness
        self.measurements = measurements
        self.goals = goals
        self.dailyRoutine = dailyRoutine
        self.planRepository = planRepository
        self.memoryRepository = memoryRepository
        self.coachHealthRecords = coachHealthRecords
        self.conditioningRepository = conditioningRepository
        self.mesocycleRepository = mesocycleRepository
        self.styleRepository = styleRepository
        self.calendarSource = calendarSource
        self.planWriteQueue = planWriteQueue
        self.onDataChanged = onDataChanged
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let safe = call.name.hasPrefix("get_") || [
            "calculate", "summarize_numbers",
            "list_check_ins",
            "analyze_training_progress",
            "read_progress_photos",
        ]
        .contains(call.name)
        if reviewOnly, !safe {
            return errorOutcome(tool: call.name, message: "Automatic reviews are read-only.")
        }
        return await executeCoachFeature(call)
    }

    private func executeCoachFeature(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        if let outcome = await executeHealthRecordTool(call) {
            return outcome
        }
        if let outcome = await executeGymTool(call) {
            return outcome
        }
        if let outcome = await executeMesocycle(call) {
            return outcome
        }
        if let outcome = await executeConditioningTool(call) {
            return outcome
        }
        if let correction = await executeRecordCorrection(call) {
            return correction
        }
        return await executeInteractiveTool(call)
    }

    private func executeInteractiveTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "calculate": calculate(call)
        case "summarize_numbers": summarizeNumbers(call)
        case "verify_demo": await verifyDemo(call)
        case "research_topic", "web_search": await research(call)
        case "schedule_check_in": await scheduleCheckIn(call)
        case "set_preferred_training_window": setPreferredTrainingWindow(call)
        case "update_workout_session": await writeWorkoutMetadata(call)
        case "save_habit_reminder": await saveCoachHabitReminder(call)
        default: await executeAppTool(call)
        }
    }

    func parseDay(_ text: String?) -> Date? {
        guard let text else { return nil }
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        comps.hour = 12
        return health.calendar.date(from: comps)
    }

    var linkedPlans: LinkedPlans {
        LinkedPlans(plans: planRepository, calendar: calendarSource)
    }

    func serializedPlanWrite<T>(
        _ operation: @MainActor () async throws -> T
    ) async throws -> T {
        try await planWriteQueue.run(operation)
    }

    func errorOutcome(tool: String, message: String) -> BYOKToolExecutionOutcome {
        BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(false), "error": .string(message)]),
            actionRecord: CoachToolActionRecord(toolName: tool, title: "Tool failed", detail: message)
        )
    }
}
