import Foundation
import SpindleClew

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

extension SpindleAppToolExecutor {
    func executeAppTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_overview": await readOverview()
        case "get_workouts": readWorkouts(args: call.arguments)
        case "get_exercise_progress": readExerciseProgress(args: call.arguments)
        case "analyze_training_progress": await readTrainingProgressAnalysis()
        case "get_routines": readRoutines(args: call.arguments)
        case "get_health": readHealth(args: call.arguments)
        case "get_deep_analytics": await readDeepAnalytics(args: call.arguments)
        case "get_schedule": await readSchedule()
        case "get_calendar_conflicts": await readCalendarConflicts(call)
        default: await executeDataAndSettingsTool(call)
        }
    }

    private func executeDataAndSettingsTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_clew_profile": await readClewProfile(call)
        case "get_nutrition_targets": readNutritionGoals(call)
        case "set_daily_nutrition_goals": await writeDailyNutritionGoals(call)
        case "get_app_records": await readAppRecords(call)
        case "get_app_settings": readAppSettings(call)
        case "update_app_settings": await writeAppSettings(call)
        case "set_health_source": await writeHealthSource(call)
        case "set_nutrition_targets": await writeNutritionTargets(call)
        case "set_measurement_schedule": await writeMeasurementSchedule(call)
        default: await executePrivateDataRead(call)
        }
    }

    private func executePrivateDataRead(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        switch call.name {
        case "get_progress_photos": await listProgressPhotos(call)
        case "read_progress_photos": await readProgressPhotos(call)
        case "get_apple_health_clinical_record": await readAppleHealthClinicalRecord(call)
        case "get_apple_health_recovery_metrics": await readRecoveryMetrics(call)
        case "get_apple_health_series": await readAppleHealthSeries(call)
        case "get_apple_health_types": listAppleHealthTypes(call)
        case "get_apple_health_samples": await readAppleHealthSampleBatch(call)
        case "set_gym_fee": await setGymFee(call)
        case "set_voice_pack": await writeVoicePack(call)
        default: await executeWriteTool(call)
        }
    }
}
