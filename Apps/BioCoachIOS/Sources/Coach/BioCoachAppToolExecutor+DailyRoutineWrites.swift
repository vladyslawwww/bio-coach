import BioCoachCoach
import BioCoachDomain
import BioCoachPersistence
import Foundation

struct RoutineItemStatusUndo: Codable {
    let itemID: String
    let dayID: String
    let previous: RoutineOverrideState
    let applied: RoutineOverrideState
}

extension BioCoachAppToolExecutor {
    func executeDailyRoutineWriteTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "set_routine_reminders": await writeRoutineReminders(call)
        case "get_daily_routine": await readDailyRoutine(args: call.arguments)
        case "update_daily_routine": await toolUpdateDailyRoutine(call.arguments)
        case "set_routine_item_status": await toolSetRoutineItemStatus(call.arguments)
        default: nil
        }
    }

    private func toolUpdateDailyRoutine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        await dailyRoutine.refresh()
        let current = dailyRoutine.archive.config
        do {
            var nextConfig = try buildUpdatedRoutineConfig(current: current, args: args)
            if let itemID = args["item_id"]?.stringValue {
                guard current.items.contains(where: { $0.id == itemID }) else {
                    return errorOutcome(tool: "update_daily_routine", message: "Unknown routine item_id.")
                }
                let parsedSlot = try optionalSlot("slot", in: args)
                let parsedCadence = try optionalInt("cadence_days", in: args)
                let parsedEnabled = try optionalBool("enabled", in: args)
                nextConfig = try nextConfig.updatingItem(
                    id: itemID,
                    cadenceDays: parsedCadence,
                    isEnabled: parsedEnabled,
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
            let patch = DailyRoutineConfigPatch.diff(from: current, to: nextConfig)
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
                    undoPayload: encodeUndoPayload(prefix: "restore_daily_routine_config", value: patch)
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
            dailyStepGoal: optionalInt("daily_step_goal", in: args) ?? oldThresholds.dailyStepGoal,
            sleepHoursGoal: optionalDouble("sleep_hours_goal", in: args)
                ?? oldThresholds.sleepHoursGoal,
            proteinTargetRatio: oldThresholds.proteinTargetRatio,
            hydrationTargetRatio: oldThresholds.hydrationTargetRatio,
            weeklyWorkoutTarget: optionalInt("weekly_workout_target", in: args)
                ?? oldThresholds.weeklyWorkoutTarget,
            minimumStrengthWorkingSets: oldThresholds.minimumStrengthWorkingSets
        )
        return try DailyRoutineConfig(
            morningStartHour: optionalInt("morning_start_hour", in: args)
                ?? current.morningStartHour,
            daytimeStartHour: optionalInt("daytime_start_hour", in: args)
                ?? current.daytimeStartHour,
            eveningStartHour: optionalInt("evening_start_hour", in: args)
                ?? current.eveningStartHour,
            items: current.items,
            pillarThresholds: thresholds,
            preferredMVSMinutes: optionalInt("preferred_mvs_minutes", in: args)
                ?? current.preferredMVSMinutes
        )
    }

    private func toolSetRoutineItemStatus(
        _ args: [String: BYOKJSONValue]
    ) async -> BYOKToolExecutionOutcome {
        guard
            let itemID = args["item_id"]?.stringValue,
            let statusText = args["status"]?.stringValue,
            let nextState = RoutineOverrideState(rawValue: statusText)
        else {
            return errorOutcome(
                tool: "set_routine_item_status",
                message: "Provide item_id and status (completed, skipped, or open)."
            )
        }
        guard let targetDate = resolveRoutineDate(rawDate: args["date"]) else {
            return errorOutcome(
                tool: "set_routine_item_status",
                message: "date must be a valid YYYY-MM-DD calendar date."
            )
        }
        await dailyRoutine.refresh()
        guard dailyRoutine.archive.config.items.contains(where: { $0.id == itemID }) else {
            return errorOutcome(tool: "set_routine_item_status", message: "Unknown routine item_id.")
        }
        let dayID = DailyHealthSnapshot.dayIdentifier(for: targetDate, calendar: health.calendar)
        let previousState = dailyRoutine.overrideState(itemID: itemID, dayID: dayID)
        guard await applyRoutineItemState(nextState, itemID: itemID, dayID: dayID) else {
            return errorOutcome(tool: "set_routine_item_status", message: "Could not save item status.")
        }
        onDataChanged()
        let undo = RoutineItemStatusUndo(
            itemID: itemID,
            dayID: dayID,
            previous: previousState,
            applied: nextState
        )
        return BYOKToolExecutionOutcome(
            output: .object(["ok": .bool(true), "day": .string(dayID), "status": .string(statusText)]),
            actionRecord: CoachToolActionRecord(
                toolName: "set_routine_item_status",
                title: "Updated routine item",
                detail: "\(itemID) marked \(statusText)",
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: "restore_daily_routine_item", value: undo)
            )
        )
    }
}
