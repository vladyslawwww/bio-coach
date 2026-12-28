import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func readDeepAnalytics(args: [String: BYOKJSONValue]) -> BYOKToolExecutionOutcome {
        let lens = args["lens"]?.stringValue.flatMap(AnalyticsLens.init(rawValue:)) ?? .training
        let range = args["range"]?.stringValue.flatMap(AnalyticsTimeRange.init(rawValue:)) ?? .month
        let report = HistoricalAnalytics3DEngine.buildReport(
            lens: lens,
            range: range,
            input: HistoricalAnalytics3DEngine.Input(
                workouts: trainingStore.state.history,
                healthSnapshots: health.snapshots,
                wellnessSnapshot: wellness.snapshot,
                measurements: measurements.snapshot,
                referenceDate: Date()
            )
        )
        let kpis: [BYOKJSONValue] = report.kpis.map {
            .object(["title": .string($0.title), "value": .string($0.value)])
        }
        let peaks: [BYOKJSONValue] = report.bars
            .sorted { $0.normalizedHeight > $1.normalizedHeight }
            .prefix(8)
            .map { .object(["label": .string($0.headline), "detail": .string($0.detail)]) }
        return BYOKToolExecutionOutcome(
            output: .object([
                "lens": .string(lens.rawValue),
                "range": .string(range.shortLabel),
                "insight": .string(report.summaryInsight),
                "kpis": .array(kpis),
                "top_data_points": .array(peaks),
            ]),
            actionRecord: CoachToolActionRecord(
                toolName: "get_deep_analytics",
                title: "Analyzed \(lens.title) (\(range.shortLabel))",
                detail: report.summaryInsight
            )
        )
    }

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
                isMutation: true
            )
        )
    }

    private func toolLogCaffeine(_ args: [String: BYOKJSONValue]) async -> BYOKToolExecutionOutcome {
        let source = args["source"]?.stringValue.flatMap(CaffeineSource.init(rawValue:)) ?? .dripCoffee
        let mg = max(1, min(args["milligrams"]?.intValue ?? source.defaultMilligrams, 1200))
        let timestamp = parseCaffeineTimestamp(args["logged_at"]?.stringValue) ?? Date()
        guard let log = await wellness.logCaffeine(
            milligrams: mg,
            source: source,
            customSourceLabel: args["custom_source"]?.stringValue,
            loggedAt: timestamp,
            notes: args["notes"]?.stringValue
        ) else {
            return errorOutcome(tool: "log_caffeine", message: "Could not log caffeine")
        }
        return BYOKToolExecutionOutcome(
            output: .object([
                "ok": .bool(true),
                "id": .string(log.id.uuidString),
                "mg": .number(Double(log.milligrams)),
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
        let cutoffHour = max(6, min(args["cutoff_hour"]?.intValue ?? (current.cutoffMinuteOfDay / 60), 23))
        do {
            let policy = try CaffeinePolicy(dailyLimitMg: limitMg, cutoffMinuteOfDay: cutoffHour * 60)
            guard await wellness.saveCaffeinePolicy(policy) else {
                return errorOutcome(tool: "configure_caffeine_limits", message: "Could not save limits")
            }
            return BYOKToolExecutionOutcome(
                output: .object(["ok": .bool(true), "daily_limit_mg": .number(Double(limitMg))]),
                actionRecord: CoachToolActionRecord(
                    toolName: "configure_caffeine_limits",
                    title: "Updated caffeine limits",
                    detail: "\(limitMg) mg cap · cutoff \(String(format: "%02d:00", cutoffHour))",
                    isMutation: true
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
