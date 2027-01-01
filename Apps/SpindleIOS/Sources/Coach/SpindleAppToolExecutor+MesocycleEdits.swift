import Foundation
import SpindleCoach
import SpindleDomain

private enum MesocycleToolError: Error { case invalidAction }

/// What each `update_mesocycle` action does to the block.
extension SpindleAppToolExecutor {
    func changedMesocycle(_ plan: MesocyclePlan?, call: BYOKToolCall) throws -> MesocyclePlan? {
        switch call.arguments["action"]?.stringValue {
        case "start":
            guard
                let raw = call.arguments["template"]?.stringValue,
                let template = MesocycleSplitTemplate(rawValue: raw)
            else { throw MesocycleToolError.invalidAction }
            return MesocycleEngine.buildPlan(
                template: template,
                totalWeeks: call.arguments["weeks"]?.intValue ?? 5,
                name: call.arguments["name"]?.stringValue,
                createdAt: health.now()
            )
        case "clear":
            return nil
        case "swap_exercise":
            return try swappedMesocycle(plan, call: call)
        case "complete_day":
            guard let plan, !plan.isCompleted else { throw MesocycleToolError.invalidAction }
            return MesocycleEngine.advanceDay(in: plan)
        case "complete_week":
            guard let plan, !plan.isCompleted else { throw MesocycleToolError.invalidAction }
            return try completeMesocycleWeek(plan, feedback: call.arguments["feedback"])
        default:
            throw MesocycleToolError.invalidAction
        }
    }

    private func swappedMesocycle(_ plan: MesocyclePlan?, call: BYOKToolCall) throws -> MesocyclePlan {
        guard
            let plan, !plan.isCompleted,
            let day = call.arguments["day"]?.intValue,
            let exercise = ExerciseCatalog.match(name: call.arguments["exercise"]?.stringValue ?? ""),
            let replacement = ExerciseCatalog.match(name: call.arguments["replacement"]?.stringValue ?? "")
        else { throw MesocycleToolError.invalidAction }
        let swapped = MesocycleEngine.swapExercise(
            in: plan, dayIndex: day - 1, exerciseID: exercise.id, replacement: replacement
        )
        guard swapped != plan else { throw MesocycleToolError.invalidAction }
        return swapped
    }

    private func completeMesocycleWeek(
        _ plan: MesocyclePlan,
        feedback: BYOKJSONValue?
    ) throws -> MesocyclePlan {
        let ratings: [MuscleBiofeedback]
        if let feedback {
            let encoded = try JSONEncoder().encode(feedback)
            ratings = try JSONDecoder().decode([MuscleBiofeedback].self, from: encoded)
            guard
                Set(ratings.map(\.muscleGroup)).count == ratings.count,
                ratings.allSatisfy({ entry in
                    [entry.soreness, entry.pump, entry.jointPain, entry.workload]
                        .allSatisfy { (1 ... 4).contains($0) }
                })
            else { throw MesocycleToolError.invalidAction }
        } else {
            ratings = []
        }
        let sets = plan.days.flatMap(\.slots).reduce(into: [MuscleGroup: Double]()) { totals, slot in
            totals[slot.primaryMuscle, default: 0] += Double(slot.targetSets)
        }
        let adjustments = MesocycleAutoregulationEngine.evaluate(feedback: ratings, weeklySetsByMuscle: sets)
        return MesocycleEngine.advanceWeek(
            plan: plan,
            adjustments: adjustments,
            triggerEarlyDeload: MesocycleAutoregulationEngine
                .shouldTriggerEarlyDeload(adjustments: adjustments)
        )
    }
}
