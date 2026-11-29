import Foundation

extension TrainingProgressionEngine {
    static func progressionRecommendation(context: Context) -> TrainingRecommendation {
        let rir = context.lastSet.rir
        if rir == 0 {
            let explanation = "\(context.summary) The set reached failure (0 RIR). Hold steady and "
                + "leave 1 to 2 reps in reserve before progressing."
            return holdRecommendation(context: context, explanation: explanation)
        }
        if rir >= 5 {
            let explanation = "\(context.summary) The set stayed far from failure. Keep the load and "
                + "aim for 2 to 3 RIR before adding weight."
            return holdRecommendation(context: context, explanation: explanation)
        }
        guard rir <= 2 else {
            let explanation = "\(context.summary) Repeat the same load and keep building control "
                + "before the next increase."
            return holdRecommendation(context: context, explanation: explanation)
        }
        if context.lastSet.loadKg == 0 {
            return bodyweightProgression(context: context)
        }
        return loadProgression(context: context)
    }

    private static func bodyweightProgression(context: Context) -> TrainingRecommendation {
        if context.lastSet.reps >= maxTargetReps {
            let explanation = "\(context.summary) Bodyweight reps reached the \(maxTargetReps)-rep "
                + "cap. Hold steady or add external load."
            return holdRecommendation(context: context, explanation: explanation)
        }
        let nextReps = min(context.lastSet.reps + repStep, maxTargetReps)
        let explanation = "\(context.summary) Bodyweight sets progress by reps. Add 1 to 2 reps "
            + "before adding external load."
        return make(
            context: context,
            action: .addReps,
            target: TrainingSetTarget(loadKg: 0, reps: nextReps, sets: context.sets),
            explanation: explanation
        )
    }

    private static func loadProgression(context: Context) -> TrainingRecommendation {
        let reps = context.lastSet.reps
        if reps >= topOfRepRange {
            return topOfRangeProgression(context: context)
        }
        if reps >= bottomOfRepRange {
            let nextReps = min(reps + repStep, topOfRepRange)
            let explanation = "\(context.summary) Keep the load and add 1 to 2 reps before increasing weight."
            return make(
                context: context,
                action: .addReps,
                target: TrainingSetTarget(loadKg: context.lastSet.loadKg, reps: nextReps, sets: context.sets),
                explanation: explanation
            )
        }
        let explanation = "\(context.summary) The load is already heavy for this rep range. "
            + "Repeat it and aim for one more rep."
        return holdRecommendation(context: context, explanation: explanation)
    }

    private static func topOfRangeProgression(context: Context) -> TrainingRecommendation {
        let loadKg = context.lastSet.loadKg
        if loadKg >= minimumLoadForIncrementKg {
            let explanation = "\(context.summary) You reached the top of the rep range near failure. "
                + "Add \(loadText(loadIncrementKg)) kg and rebuild reps."
            return make(
                context: context,
                action: .progressLoad,
                target: TrainingSetTarget(
                    loadKg: loadKg + loadIncrementKg,
                    reps: bottomOfRepRange,
                    sets: context.sets
                ),
                explanation: explanation
            )
        }
        if context.lastSet.reps >= maxTargetReps {
            let explanation = "\(context.summary) A \(loadText(loadIncrementKg)) kg jump exceeds "
                + "10 percent and reps reached the \(maxTargetReps)-rep cap. Hold steady or move "
                + "to a heavier variation."
            return holdRecommendation(context: context, explanation: explanation)
        }
        let nextReps = min(context.lastSet.reps + repStep, maxTargetReps)
        let explanation = "\(context.summary) Adding \(loadText(loadIncrementKg)) kg would jump "
            + "load by more than 10 percent. Keep the load and add reps instead."
        return make(
            context: context,
            action: .addReps,
            target: TrainingSetTarget(loadKg: loadKg, reps: nextReps, sets: context.sets),
            explanation: explanation
        )
    }

    static func deloadedLoad(_ loadKg: Double) -> Double {
        guard loadKg > 0 else {
            return 0
        }
        let scaled = loadKg * severeDeloadFactor
        guard scaled < 1e15 else {
            return min(loadKg, scaled.rounded(.down))
        }
        return min(loadKg, (scaled * 2).rounded(.down) / 2)
    }

    static func loadText(_ loadKg: Double) -> String {
        if loadKg.isFinite, loadKg.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", loadKg)
        }
        return String(format: "%.1f", loadKg)
    }
}
