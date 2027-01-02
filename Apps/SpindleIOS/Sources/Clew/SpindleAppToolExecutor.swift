import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain
import SpindlePersistence
import SpindleSync

/// Live on-device tool executor connecting the BYOK AI harness to every Spindle store and repository.
@MainActor
final class SpindleAppToolExecutor: BYOKHarnessToolExecutorProtocol {
    var reviewOnly = false
    var verifiedVideos: [String: String] = [:]
    var researchImages: [String: String] = [:]
    /// Foods from the table and Open Food Facts that Clew may log by ID. They are saved once logged.
    var foundFoods: [UUID: Food] = [:]
    /// Deleted in this turn. Their IDs mean nothing until Clew looks the food up again.
    var deletedFoods: Set<UUID> = []
    private(set) lazy var foodFinder = FoodFinder(client: health.productLookup)
    let trainingStore: TrainingSessionStore
    let fitNotes: FitNotesWorkoutStore
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let measurements: MeasurementCheckInStore
    let goals: GoalStore
    let suggestions: SuggestionStore
    let dailyRoutine: DailyRoutineStore
    let planRepository: ActivityPlanRepository
    let mesocycleRepository: any MesocycleRepositoryProtocol
    let clewHealthRecords: ClewHealthRecordRepository
    let cardio: CardioStore
    let memoryRepository: any ClewMemoryRepositoryProtocol
    let styleRepository: any TrainingStyleRepositoryProtocol
    let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    let planWriteQueue: PlanWriteQueue
    weak var clewStore: ClewHarnessStore?
    let voice: VoiceInputStore
    let onDataChanged: @MainActor () -> Void

    nonisolated var toolDefinitions: [BYOKToolDefinition] {
        SpindleToolCatalog.all
    }

    nonisolated func allowsParallelRead(_ call: BYOKToolCall) -> Bool {
        switch call.name {
        case "get_cardio", "get_clew_profile", "get_overview", "get_workouts", "get_exercise_progress",
             "analyze_training_progress",
             "get_routines", "get_health", "get_deep_analytics", "get_schedule", "get_calendar_conflicts",
             "get_app_records", "get_app_settings", "get_nutrition_targets", "get_food_log",
             "get_progress_photos",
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
        goals: GoalStore,
        suggestions: SuggestionStore,
        dailyRoutine: DailyRoutineStore,
        planRepository: ActivityPlanRepository,
        memoryRepository: any ClewMemoryRepositoryProtocol,
        clewHealthRecords: ClewHealthRecordRepository = .local,
        cardio: CardioStore,
        mesocycleRepository: any MesocycleRepositoryProtocol = FileMesocycleRepository(
            file: URL.applicationSupportDirectory.appending(path: "Spindle/active-mesocycle.json")
        ),
        styleRepository: any TrainingStyleRepositoryProtocol =
            FileTrainingStyleRepository.local,
        calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol =
            EventKitCalendarDataSource(),
        planWriteQueue: PlanWriteQueue = PlanWriteQueue(),
        clewStore: ClewHarnessStore? = nil,
        voice: VoiceInputStore = VoiceInputStore(),
        onDataChanged: @escaping @MainActor () -> Void
    ) {
        self.clewStore = clewStore
        self.voice = voice
        self.trainingStore = trainingStore
        self.fitNotes = fitNotes
        self.health = health
        self.wellness = wellness
        self.measurements = measurements
        self.goals = goals
        self.suggestions = suggestions
        self.dailyRoutine = dailyRoutine
        self.planRepository = planRepository
        self.memoryRepository = memoryRepository
        self.clewHealthRecords = clewHealthRecords
        self.cardio = cardio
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
        return await executeClewFeature(call)
    }

    private func executeClewFeature(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        if let outcome = await executeHealthRecordTool(call) {
            return outcome
        }
        if let outcome = await executeFoodTool(call) {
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
        case "save_habit_reminder": await saveClewHabitReminder(call)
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
            actionRecord: ClewToolActionRecord(toolName: tool, title: "Tool failed", detail: message)
        )
    }
}
