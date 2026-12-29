import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

struct WaterRoutineUndoSnapshot: Codable, Sendable {
    let routine: WaterRoutine?
}

extension BioCoachAppToolExecutor {
    func executeExtendedWellnessTool(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome? {
        switch call.name {
        case "configure_water_goal": await toolConfigureWaterGoal(call.arguments)
        case "log_caffeine": await toolLogCaffeine(call.arguments)
        case "configure_caffeine_limits": await toolConfigureCaffeineLimits(call.arguments)
        case "manage_supplement_stack": await toolManageSupplementStack(call.arguments)
        case "log_nutrition": await toolLogNutrition(call.arguments)
        case "remove_exercise": await toolRemoveExercise(call.arguments)
        default: nil
        }
    }

    private func toolConfigureWaterGoal(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let bottleMl = max(100, min(args["bottle_ml"]?.intValue ?? wellness.todayBottleSizeMl, 4000))
        let bottles = max(1, min(args["daily_bottles"]?.intValue ?? wellness.todayBottleGoal, 15))
        let previous = WaterRoutineUndoSnapshot(routine: wellness.snapshot.waterRoutine)
        guard let updated = await wellness.configureWaterGoal(bottleMl: bottleMl, dailyBottles: bottles)
        else {
            return errorOutcome(tool: "configure_water_goal", message: "Invalid bottle goal")
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "bottle_ml": .number(Double(updated.bottleAmountMillilitres)),
                "daily_bottles": .number(Double(updated.dailyBottleGoal)),
                "daily_goal_ml": .number(Double(updated.dailyGoalMillilitres)),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "configure_water_goal",
                title: "Updated hydration goal",
                detail: "\(updated.dailyBottleGoal) × \(updated.bottleAmountMillilitres) mL",
                isMutation: true,
                undoPayload: encodeUndoPayload(prefix: "restore_water_routine", value: previous)
            )
        )
    }

    private func toolLogCaffeine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let source = args["source"]?.stringValue.flatMap(CaffeineSource.init(rawValue:)) ?? .dripCoffee
        let volume = args["serving_ml"]?.intValue
            ?? (source == .v60Filter ? V60Serving.defaultMillilitres : nil)
        let serving = volume.flatMap(V60Serving.init(millilitres:))
        if
            (volume != nil && serving == nil) ||
            (args["serving_ml"] != nil && args["serving_ml"]?.intValue == nil)
        {
            return errorOutcome(
                tool: "log_caffeine",
                message: "serving_ml must be a whole number from 1 to 2000"
            )
        }
        let estimate = source == .v60Filter ? serving?.estimatedCaffeineMilligrams : nil
        let mg = max(1, min(args["milligrams"]?.intValue ?? estimate ?? source.defaultMilligrams, 1200))
        let timestamp = parseCaffeineTimestamp(args["logged_at"]?.stringValue) ?? Date()
        guard let log = await wellness.logCaffeine(
            milligrams: mg,
            source: source,
            customSourceLabel: args["custom_source"]?.stringValue,
            loggedAt: timestamp,
            notes: args["notes"]?.stringValue,
            servingMillilitres: serving?.millilitres
        ) else {
            return errorOutcome(tool: "log_caffeine", message: "Could not log caffeine")
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "id": .string(log.id.uuidString),
                "mg": .number(Double(log.milligrams)),
                "serving_ml": log.servingMillilitres.map { .number(Double($0)) } ?? .null,
                "estimated_bedtime_mg": .number(Double(wellness.estimatedBedtimeCaffeineMg())),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "log_caffeine",
                title: "Logged caffeine",
                detail: "\(log.milligrams) mg \(log.displaySourceName)",
                isMutation: true,
                undoPayload: "delete_caffeine:\(log.id.uuidString)"
            )
        )
    }

    private func toolConfigureCaffeineLimits(_ args: [String: BYOKJSONValue]) async
        -> BYOKToolExecutionOutcome
    {
        let current = wellness.snapshot.effectiveCaffeinePolicy
        let limitMg = max(50, min(args["daily_limit_mg"]?.intValue ?? current.dailyLimitMg, 1200))
        let cutoffMinute: Int = if let hour = args["cutoff_hour"]?.intValue {
            max(6, min(hour, 23)) * 60
        } else {
            current.cutoffMinuteOfDay
        }
        do {
            let policy = try CaffeinePolicy(
                dailyLimitMg: limitMg,
                cutoffMinuteOfDay: cutoffMinute,
                halfLifeHours: current.halfLifeHours
            )
            guard await wellness.saveCaffeinePolicy(policy) else {
                return errorOutcome(tool: "configure_caffeine_limits", message: "Could not save limits")
            }
            let detail = String(
                format: "%d mg cap · cutoff %02d:%02d",
                limitMg,
                cutoffMinute / 60,
                cutoffMinute % 60
            )
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "daily_limit_mg": .number(Double(limitMg))]),
                actionRecord: CoachToolActionRecord(
                    toolName: "configure_caffeine_limits",
                    title: "Updated caffeine limits",
                    detail: detail,
                    isMutation: true,
                    undoPayload: encodeUndoPayload(prefix: "restore_caffeine_policy", value: current)
                )
            )
        } catch {
            return errorOutcome(tool: "configure_caffeine_limits", message: "Invalid caffeine limits")
        }
    }

    private func parseCaffeineTimestamp(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        if let iso = ISO8601DateFormatter().date(from: text) {
            return iso
        }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard
            parts.count == 2, (0 ..< 24).contains(parts[0]),
            (0 ..< 60).contains(parts[1]) else { return nil }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = parts[0]
        comps.minute = parts[1]
        return Calendar.current.date(from: comps)
    }
}
