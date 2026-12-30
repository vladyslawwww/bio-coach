import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func executeDailyRoutineWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "get_daily_routine": await readDailyRoutine(args: call.arguments)
        case "update_daily_routine": await toolUpdateDailyRoutine(call.arguments)
        case "set_routine_item_status": await toolSetRoutineItemStatus(call.arguments)
        default: nil
        }
    }

    private func toolUpdateDailyRoutine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        await dailyRoutine.refresh()
        let previous = dailyRoutine.archive
        let current = previous.config
        do {
            var nextConfig = try buildUpdatedRoutineConfig(current: current, args: args)
            if let itemID = args["item_id"]?.stringValue {
                guard current.items.contains(where: { $0.id == itemID }) else {
                    return errorOutcome(tool: "update_daily_routine", message: "Unknown routine item_id.")
                }
                let parsedSlot = args["slot"]?.stringValue.flatMap(RoutineSlot.init(rawValue:))
                nextConfig = try nextConfig.updatingItem(
                    id: itemID,
                    cadenceDays: args["cadence_days"]?.intValue,
                    isEnabled: args["enabled"]?.boolValue,
                    slot: parsedSlot
                )
            }
            guard await dailyRoutine.saveConfig(nextConfig) else {
                return errorOutcome(
                    tool: "update_daily_routine",
                    message: dailyRoutine.status ?? "Could not save routine config."
                )
            }
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object([
                    "ok": .bool(true),
                    "measurement_cadence_days": .number(Double(nextConfig.measurementCadenceDays)),
                ]),
                actionRecord: CoachToolActionRecord(
                    toolName: "update_daily_routine",
                    title: "Updated daily routine",
                    detail: "Routine schedule and thresholds saved",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_daily_routine", value: previous)
                )
            )
        } catch {
            return errorOutcome(
                tool: "update_daily_routine",
                message: "Invalid routine configuration values."
            )
        }
    }

    private func buildUpdatedRoutineConfig(
        current: DailyRoutineConfig,
        args: [String: BYOKJSONValue]
    ) throws -> DailyRoutineConfig {
        let oldThresholds = current.pillarThresholds
        let thresholds = try PillarGoalThresholds(
            dailyStepGoal: args["daily_step_goal"]?.intValue ?? oldThresholds.dailyStepGoal,
            sleepHoursGoal: args["sleep_hours_goal"]?.doubleValue ?? oldThresholds.sleepHoursGoal,
            proteinTargetRatio: oldThresholds.proteinTargetRatio,
            hydrationTargetRatio: oldThresholds.hydrationTargetRatio,
            weeklyWorkoutTarget: args["weekly_workout_target"]?.intValue
                ?? oldThresholds.weeklyWorkoutTarget,
            minimumStrengthWorkingSets: oldThresholds.minimumStrengthWorkingSets
        )
        return try DailyRoutineConfig(
            morningStartHour: args["morning_start_hour"]?.intValue ?? current.morningStartHour,
            daytimeStartHour: args["daytime_start_hour"]?.intValue ?? current.daytimeStartHour,
            eveningStartHour: args["evening_start_hour"]?.intValue ?? current.eveningStartHour,
            items: current.items,
            pillarThresholds: thresholds
        )
    }

    private func toolSetRoutineItemStatus(
        _ args: [String: BYOKJSONValue]
    ) async -> BYOKToolExecutionOutcome {
        guard
            let itemID = args["item_id"]?.stringValue,
            let statusText = args["status"]?.stringValue
        else {
            return errorOutcome(tool: "set_routine_item_status", message: "Missing item_id or status.")
        }
        await dailyRoutine.refresh()
        let previous = dailyRoutine.archive
        guard previous.config.items.contains(where: { $0.id == itemID }) else {
            return errorOutcome(tool: "set_routine_item_status", message: "Unknown routine item_id.")
        }
        let targetDate = parseDay(args["date"]?.stringValue) ?? health.now()
        let dayID = DailyHealthSnapshot.dayIdentifier(for: targetDate, calendar: health.calendar)
        let saved: Bool
        switch statusText {
        case "completed": saved = await dailyRoutine.markCompleted(itemID: itemID, dayID: dayID)
        case "skipped": saved = await dailyRoutine.markSkipped(itemID: itemID, dayID: dayID)
        case "open": saved = await dailyRoutine.clearOverride(itemID: itemID, dayID: dayID)
        default:
            return errorOutcome(
                tool: "set_routine_item_status",
                message: "status must be completed, skipped, or open."
            )
        }
        guard saved else {
            return errorOutcome(tool: "set_routine_item_status", message: "Could not save item status.")
        }
        onDataChanged()
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "day": .string(dayID), "status": .string(statusText)]),
            actionRecord: CoachToolActionRecord(
                toolName: "set_routine_item_status",
                title: "Updated routine item",
                detail: "\(itemID) marked \(statusText)",
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: "restore_daily_routine", value: previous)
            )
        )
    }

    func undoRestoreDailyRoutine(base64: String) async -> Bool {
        guard let previous: DailyRoutineArchive = decodeUndoPayload(base64: base64) else {
            return false
        }
        let ok = await dailyRoutine.restoreArchive(previous)
        if ok {
            onDataChanged()
        }
        return ok
    }
}
