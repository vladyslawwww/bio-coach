import Foundation
import SpindleAnalytics
import SpindleClew
import SpindleDomain

/// Clew changes the same goals as the Goals screen, under the same limits.
extension SpindleAppToolExecutor {
    private struct GoalsUndo: Codable {
        let previous: GoalSettings
        let applied: GoalSettings
    }

    private struct GoalProblem: Error {
        let message: String
    }

    func writeGoals(_ call: BYOKToolCall) async -> BYOKToolExecutionOutcome {
        await goals.refresh()
        await dailyRoutine.refresh()
        let previous = goals.settings
        do {
            var next = previous
            next.pillars = try changedPillars(previous.pillars, call.arguments)
            if
                call.arguments["result_measure"] != nil || call.arguments["target"] != nil
                || call.arguments["pace_per_week"] != nil
            {
                try changeResult(&next, call.arguments)
            }
            guard next != previous else { throw GoalProblem(message: "Nothing would change.") }
            guard await goals.save(next, ifCurrent: previous) else {
                throw GoalProblem(message: goals.status ?? "Could not save the goals.")
            }
            onDataChanged()
            return BYOKToolExecutionOutcome(
                output: .object(goalsJSON()),
                actionRecord: ClewToolActionRecord(
                    toolName: call.name,
                    title: "Changed your goals",
                    detail: next.result == previous.result ? "" : next.result?.summary ?? "No result goal",
                    isMutation: true,
                    undoPayload: encodeUndoPayload(
                        prefix: "restore_goals", value: GoalsUndo(previous: previous, applied: next)
                    )
                )
            )
        } catch let problem as GoalProblem {
            return errorOutcome(tool: call.name, message: problem.message)
        } catch {
            return errorOutcome(tool: call.name, message: "One of the goals is outside its range.")
        }
    }

    func undoGoals(_ payload: String) async -> Bool {
        guard let undo: GoalsUndo = decodeUndoPayload(base64: payload) else { return false }
        return await goals.save(undo.previous, ifCurrent: undo.applied)
    }

    private func changedPillars(
        _ old: PillarGoalThresholds, _ args: [String: BYOKJSONValue]
    ) throws -> PillarGoalThresholds {
        try PillarGoalThresholds(
            dailyStepGoal: optionalInt("daily_steps", in: args) ?? old.dailyStepGoal,
            sleepHoursGoal: optionalDouble("sleep_hours", in: args) ?? old.sleepHoursGoal,
            proteinTargetRatio: old.proteinTargetRatio,
            hydrationTargetRatio: old.hydrationTargetRatio,
            weeklyWorkoutTarget: optionalInt("workouts_per_week", in: args) ?? old.weeklyWorkoutTarget,
            weeklyCheckInTarget: optionalInt("check_ins_per_week", in: args) ?? old.weeklyCheckInTarget
        )
    }

    private func changeResult(_ next: inout GoalSettings, _ args: [String: BYOKJSONValue]) throws {
        if args["result_measure"]?.stringValue == "none" {
            next.result = nil
            return
        }
        let measure = args["result_measure"]?.stringValue.flatMap(BodyGoal.Measure.init(rawValue:))
            ?? next.result?.measure
        guard let measure, let body = GoalPlan.Body(input: routineInput(at: health.now())) else {
            throw GoalProblem(message: "Needs result_measure and at least one weigh-in.")
        }
        guard let current = body.value(measure) else {
            throw GoalProblem(message: "There is no \(measure.rawValue) reading yet.")
        }
        guard let target = args["target"]?.doubleValue ?? next.result?.target else {
            throw GoalProblem(message: "Needs a target.")
        }
        let pace = args["pace_per_week"]?.doubleValue ?? next.result?.pacePerWeek ?? 0
        let goal = try BodyGoal(
            measure: measure,
            start: current,
            startedOn: health.now(),
            target: target,
            pacePerWeek: target == current ? 0 : pace
        )
        guard GoalPlan.allows(goal, body: body) else {
            throw GoalProblem(message: "Refused by the fixed limits: \(limitText(goal, body: body))")
        }
        let food = GoalPlan.food(for: goal, body: body)
        next.result = goal
        next.food = NutritionDailyTarget(
            caloriesKcal: food.caloriesKcal,
            proteinGrams: food.proteinGrams,
            carbsGrams: next.food?.carbsGrams,
            fatGrams: next.food?.fatGrams
        )
    }

    private func limitText(_ goal: BodyGoal, body: GoalPlan.Body) -> String {
        let losing = goal.changePerWeek < 0
        if losing, let lowest = GoalPlan.lowestTarget(goal.measure, body: body), goal.target < lowest {
            return "the target cannot go below \(goal.measure.text(lowest)), which is a BMI of 18.5."
        }
        let fastest = GoalPlan.fastestPace(losing: losing, body: body)
        return "the fastest pace is \(goal.measure.text(fastest.pace)) a week. \(fastest.limit.reason)"
    }

    func goalsJSON() -> [String: BYOKJSONValue] {
        let settings = goals.settings
        let input = routineInput(at: health.now())
        var report: [String: BYOKJSONValue] = [
            "daily_steps": .number(Double(settings.pillars.dailyStepGoal)),
            "workouts_per_week": .number(Double(settings.pillars.weeklyWorkoutTarget)),
            "check_ins_per_week": .number(Double(settings.pillars.weeklyCheckInTarget)),
            "sleep_hours": .number(settings.pillars.sleepHoursGoal),
            "food": .object(nutritionGoalJSON()),
            "last_four_weeks": .object(Dictionary(uniqueKeysWithValues: PillarKind.allCases.dropFirst().map {
                ($0.rawValue, .string(GoalBaseline(input: input).advice(for: $0, goal: settings.pillars)))
            })),
            "result": .null,
        ]
        guard let body = GoalPlan.Body(input: input) else { return report }
        report["current_weight_kg"] = .number(body.weightKg)
        report["current_waist_cm"] = body.waistCm.map(BYOKJSONValue.number) ?? .null
        report["fastest_loss_per_week"] = .number(GoalPlan.fastestPace(losing: true, body: body).pace)
        report["fastest_gain_per_week"] = .number(GoalPlan.fastestPace(losing: false, body: body).pace)
        report["lowest_target_weight_kg"] = GoalPlan.lowestTarget(.weight, body: body)
            .map(BYOKJSONValue.number) ?? .null
        report["daily_use_kcal_measured"] = body.measuredKcal.map { .number($0.rounded()) } ?? .null
        if let result = settings.result {
            report["result"] = .object(resultJSON(result, body: body, input: input))
        }
        return report
    }

    private func resultJSON(
        _ result: BodyGoal, body: GoalPlan.Body, input: HistoricalAnalytics3DEngine.Input
    ) -> [String: BYOKJSONValue] {
        let dates = body.value(result.measure).flatMap {
            GoalPlan.expectedDates(for: result, from: $0, now: input.referenceDate, calendar: input.calendar)
        }
        func day(_ date: Date?) -> BYOKJSONValue {
            date
                .map { .string(DailyHealthSnapshot.dayIdentifier(for: $0, calendar: input.calendar)) } ??
                .null
        }
        return [
            "measure": .string(result.measure.rawValue),
            "start": .number(result.start),
            "target": .number(result.target),
            "change_per_week": .number(result.changePerWeek),
            "likely_from": day(dates?.lowerBound),
            "likely_to": day(dates?.upperBound),
        ]
    }
}
