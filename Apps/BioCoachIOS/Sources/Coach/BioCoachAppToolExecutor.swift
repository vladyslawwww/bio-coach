import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

/// Shared FIFO lock serializing calendar and plan mutations across SwiftUI view updates.
@MainActor
final class PlanWriteQueue {
    private var isActive = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func run<T>(_ operation: @MainActor () async throws -> T) async throws -> T {
        if isActive {
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }
        isActive = true
        defer {
            if waiters.isEmpty {
                isActive = false
            } else {
                waiters.removeFirst().resume()
            }
        }
        return try await operation()
    }
}

/// Live on-device tool executor connecting the BYOK AI harness to every Bio-Coach store and repository.
@MainActor
final class BioCoachAppToolExecutor: BYOKHarnessToolExecutorProtocol {
    var reviewOnly = false
    var readExternalContent = false
    let approve: @MainActor (String) async -> Bool
    var verifiedVideos: [String: String] = [:]
    var researchImages: [String: String] = [:]
    let trainingStore: TrainingSessionStore
    let fitNotes: FitNotesWorkoutStore
    let health: HealthStore
    let wellness: WellnessRoutineStore
    let measurements: MeasurementCheckInStore
    let goals: ProgressGoalStore
    let dailyRoutine: DailyRoutineStore
    let planRepository: any ActivityPlanStoring
    let memoryRepository: any CoachMemoryRepositoryProtocol
    let styleRepository: any TrainingStyleRepositoryProtocol
    let calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol
    let planWriteQueue: PlanWriteQueue
    weak var coachStore: CoachHarnessStore?
    let onDataChanged: @MainActor () -> Void

    nonisolated var toolDefinitions: [BYOKToolDefinition] {
        BioCoachToolCatalog.all
    }

    init(
        trainingStore: TrainingSessionStore,
        fitNotes: FitNotesWorkoutStore,
        health: HealthStore,
        wellness: WellnessRoutineStore,
        measurements: MeasurementCheckInStore,
        goals: ProgressGoalStore = ProgressGoalStore(),
        dailyRoutine: DailyRoutineStore = DailyRoutineStore(repository: DailyRoutineRepository()),
        planRepository: any ActivityPlanStoring,
        memoryRepository: any CoachMemoryRepositoryProtocol,
        styleRepository: any TrainingStyleRepositoryProtocol =
            FileTrainingStyleRepository.local,
        calendarSource: any CalendarDataSourceProtocol & CalendarEventWriterProtocol =
            EventKitCalendarDataSource(),
        planWriteQueue: PlanWriteQueue = PlanWriteQueue(),
        coachStore: CoachHarnessStore? = nil,
        approve: @escaping @MainActor (String) async -> Bool = { _ in false },
        onDataChanged: @escaping @MainActor () -> Void
    ) {
        self.approve = approve
        self.coachStore = coachStore
        self.trainingStore = trainingStore
        self.fitNotes = fitNotes
        self.health = health
        self.wellness = wellness
        self.measurements = measurements
        self.goals = goals
        self.dailyRoutine = dailyRoutine
        self.planRepository = planRepository
        self.memoryRepository = memoryRepository
        self.styleRepository = styleRepository
        self.calendarSource = calendarSource
        self.planWriteQueue = planWriteQueue
        self.onDataChanged = onDataChanged
    }

    func execute(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        let safe = call.name.hasPrefix("get_") || [
            "calculate",
            "analyze_training_progress",
            "read_progress_photos",
        ]
        .contains(call.name)
        if reviewOnly, !safe {
            return errorOutcome(tool: call.name, message: "Automatic reviews are read-only.")
        }
        if
            readExternalContent, !safe,
            !["research_topic", "schedule_check_in", "verify_demo"].contains(call.name)
        {
            guard await approve(
                "Apply this change after web research?\n\n\(call.name)\n" +
                    "\(BYOKJSONValue.object(call.arguments).jsonString())"
            )
            else {
                return errorOutcome(tool: call.name, message: "Change declined. Do not retry.")
            }
        }
        return switch call.name {
        case "calculate": calculate(call)
        case "verify_demo": await verifyDemo(call)
        case "research_topic": await research(call)
        case "schedule_check_in": await scheduleCheckIn(call)
        default: await executeAppTool(call)
        }
    }

    private func executeAppTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_overview": await readOverview()
        case "get_workouts": readWorkouts(args: call.arguments)
        case "get_exercise_progress": readExerciseProgress(args: call.arguments)
        case "analyze_training_progress": await readTrainingProgressAnalysis()
        case "get_routines": readRoutines(args: call.arguments)
        case "get_health": readHealth(args: call.arguments)
        case "get_deep_analytics": readDeepAnalytics(args: call.arguments)
        case "get_schedule": await readSchedule()
        case "get_calendar_conflicts": await readCalendarConflicts()
        default: await executeDataAndSettingsTool(call)
        }
    }

    private func executeDataAndSettingsTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_app_records": await readAppRecords(call)
        case "get_app_settings": readAppSettings(call)
        case "update_app_settings": await writeAppSettings(call)
        case "set_health_source": await writeHealthSource(call)
        case "set_nutrition_targets": await writeNutritionTargets(call)
        case "request_data_access": await requestAppDataAccess(call)
        case "set_measurement_schedule": await writeMeasurementSchedule(call)
        default: await executePrivateDataRead(call)
        }
    }

    private func executePrivateDataRead(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_progress_photos": await listProgressPhotos(call)
        case "read_progress_photos": await readProgressPhotos(call)
        case "get_apple_health_clinical_record": await readAppleHealthClinicalRecord(call)
        case "get_apple_health_series": await readAppleHealthSeries(call)
        case "get_apple_health_types": listAppleHealthTypes(call)
        case "get_apple_health_samples": await readAppleHealthSamples(call)
        default: await executeWriteTool(call)
        }
    }

    func computeProactiveSignals(now: Date = Date()) async -> [ProactiveCoachSignal] {
        let plans = await loadPlansSafe()
        let busy = await loadCalendarBusyWindowsSafe(from: now, days: 7)
        return ProactiveCoachEngine.signals(
            sessions: trainingStore.state.history,
            snapshots: health.snapshots,
            plans: plans,
            busyWindows: busy,
            now: now
        )
    }

    func loadPlansSafe() async -> [PlannedActivityBlock] {
        do { return try await planRepository.fetchAll() } catch { return [] }
    }

    func loadMemoriesSafe() async -> [CoachMemoryNote] {
        do { return try await memoryRepository.loadMemories() } catch { return [] }
    }

    func loadTrainingStyleSafe() async -> TrainingStylePreferences {
        do { return try await styleRepository.load() ?? .standard } catch { return .standard }
    }

    func loadCalendarBusyWindowsSafe(from start: Date, days: Int) async -> [CalendarBusyWindow] {
        guard await calendarSource.permissionStatus() == .authorized else { return [] }
        do {
            let calendars = try await calendarSource.fetchCalendars()
            let ids = Set(calendars.map(\.id))
            guard !ids.isEmpty else { return [] }
            let end = start.addingTimeInterval(Double(max(1, min(days, 14))) * 86400)
            return try await calendarSource.fetchBusyWindows(calendarIds: ids, startDate: start, endDate: end)
        } catch {
            return []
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
        return Calendar.current.date(from: comps)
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
