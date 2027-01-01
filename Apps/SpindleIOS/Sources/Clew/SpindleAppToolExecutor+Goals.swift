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
            let wanted = call.arguments.filter {
                ["result_measure", "target", "pace_per_week"].contains($0.key) && $0.value != .null
            }
            if !wanted.isEmpty {
                try changeResult(&next, wanted)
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
        let name = args["result_measure"]?.stringValue
        guard let body = GoalPlan.Body(input: routineInput(at: health.now())) else {
            throw GoalProblem(message: "Needs at least one weigh-in first.")
        }
        if name == "none" {
            guard next.result != nil else { return }
            next.result = nil
            next.food = planned(nil, body: body, keeping: next.food)
            return
        }
        let named = name.flatMap(BodyGoal.Measure.init(rawValue:))
        guard let measure = args["result_measure"] == nil ? next.result?.measure : named else {
            throw GoalProblem(message: "result_measure must be weight, waist or none.")
        }
        guard let current = body.value(measure) else {
            throw GoalProblem(message: "There is no \(measure.rawValue) reading yet.")
        }
        // A target in kilograms means nothing in centimetres, so a new measure needs its own.
        let old = next.result?.measure == measure ? next.result : nil
        guard
            let target = args["target"]?.doubleValue ?? old?.target,
            let pace = target == current ? 0 : args["pace_per_week"]?.doubleValue ?? old?.pacePerWeek
        else {
            throw GoalProblem(message: "Needs a target and a pace_per_week.")
        }
        let goal = try BodyGoal(
            measure: measure,
            start: current,
            startedOn: health.now(),
            target: target,
            pacePerWeek: pace
        )
        guard GoalPlan.allows(goal, body: body) else {
            throw GoalProblem(message: "Refused by the fixed limits: \(limitText(goal, body: body))")
        }
        next.result = goal
        next.food = planned(goal, body: body, keeping: next.food)
    }

    private func planned(
        _ goal: BodyGoal?, body: GoalPlan.Body, keeping old: NutritionDailyTarget?
    ) -> NutritionDailyTarget {
        let food = GoalPlan.food(for: goal, body: body)
        return NutritionDailyTarget(
            caloriesKcal: food.caloriesKcal,
            proteinGrams: food.proteinGrams,
            carbsGrams: old?.carbsGrams,
            fatGrams: old?.fatGrams
        )
    }

    private func limitText(_ goal: BodyGoal, body: GoalPlan.Body) -> String {
        let losing = goal.changePerWeek < 0
        if losing, let lowest = GoalPlan.lowestTarget(goal.measure, body: body), goal.target < lowest {
            return "the target cannot go below \(goal.measure.text(lowest)), which is a BMI of 18.5."
        }
        let range = GoalPlan.targetRange(goal.measure, body: body)
        guard range.contains(goal.target) else {
            return "the target must be between \(goal.measure.text(range.lowerBound)) and "
                + "\(goal.measure.text(range.upperBound))."
        }
        let fastest = GoalPlan.fastestPace(losing: losing, body: body)
        return "the fastest pace is \(goal.measure.text(fastest.pace)) a week. \(fastest.limit.reason)"
    }
}
