import Foundation

extension TrainingProgressionEngine {
    static func progressionRecommendation(
        lastSet: ExerciseSetLog,
        exerciseName: String,
        sets: Int,
        sessionCount: Int
    ) -> TrainingRecommendation {
        let summary = "Last session: \(loadText(lastSet.loadKg)) kg x \(lastSet.reps) reps "
            + "at \(lastSet.rir) RIR."
        if lastSet.loadKg == 0 {
            let explanation = "\(summary) Bodyweight sets progress by reps. Add 1 to 2 reps "
                + "before adding external load."
            return make(
                exerciseName: exerciseName,
                action: .addReps,
                target: TrainingSetTarget(loadKg: 0, reps: lastSet.reps + 2, sets: sets),
                explanation: explanation,
                sessionCount: sessionCount
            )
        }
        if lastSet.rir >= 5 {
            let explanation = "\(summary) The set stayed far from failure. Keep the load and "
                + "aim for 2 to 3 RIR before adding weight."
            return holdRecommendation(
                lastSet: lastSet,
                exerciseName: exerciseName,
                sets: sets,
                sessionCount: sessionCount,
                explanation: explanation
            )
        }
        guard lastSet.rir <= 2 else {
            let explanation = "\(summary) Repeat the same load and keep building control "
                + "before the next increase."
            return holdRecommendation(
                lastSet: lastSet,
                exerciseName: exerciseName,
                sets: sets,
                sessionCount: sessionCount,
                explanation: explanation
            )
        }
        return loadProgression(
            lastSet: lastSet,
            summary: summary,
            exerciseName: exerciseName,
            sets: sets,
            sessionCount: sessionCount
        )
    }

    static func loadProgression(
        lastSet: ExerciseSetLog,
        summary: String,
        exerciseName: String,
        sets: Int,
        sessionCount: Int
    ) -> TrainingRecommendation {
        if lastSet.reps >= topOfRepRange {
            let explanation = "\(summary) You reached the top of the rep range near failure. "
                + "Add \(loadText(Self.loadIncrementKg)) kg and rebuild reps."
            return make(
                exerciseName: exerciseName,
                action: .progressLoad,
                target: TrainingSetTarget(
                    loadKg: lastSet.loadKg + Self.loadIncrementKg,
                    reps: Self.bottomOfRepRange,
                    sets: sets
                ),
                explanation: explanation,
                sessionCount: sessionCount
            )
        }
        if lastSet.reps >= bottomOfRepRange {
            let explanation = "\(summary) Keep the load and add 1 to 2 reps before increasing weight."
            return make(
                exerciseName: exerciseName,
                action: .addReps,
                target: TrainingSetTarget(
                    loadKg: lastSet.loadKg,
                    reps: min(lastSet.reps + 2, Self.topOfRepRange),
                    sets: sets
                ),
                explanation: explanation,
                sessionCount: sessionCount
            )
        }
        let explanation = "\(summary) The load is already heavy for this rep range. "
            + "Repeat it and aim for one more rep."
        return holdRecommendation(
            lastSet: lastSet,
            exerciseName: exerciseName,
            sets: sets,
            sessionCount: sessionCount,
            explanation: explanation
        )
    }

    static func holdRecommendation(
        lastSet: ExerciseSetLog,
        exerciseName: String,
        sets: Int,
        sessionCount: Int,
        explanation: String
    ) -> TrainingRecommendation {
        make(
            exerciseName: exerciseName,
            action: .holdLoad,
            target: TrainingSetTarget(loadKg: lastSet.loadKg, reps: lastSet.reps, sets: sets),
            explanation: explanation,
            sessionCount: sessionCount
        )
    }

    static func make(
        exerciseName: String,
        action: TrainingProgressionAction,
        target: TrainingSetTarget,
        explanation: String,
        sessionCount: Int
    ) -> TrainingRecommendation {
        TrainingRecommendation(
            exerciseName: exerciseName,
            action: action,
            target: target,
            explanation: explanation,
            basedOnSessionCount: sessionCount
        )
    }

    static func deloadedLoad(_ loadKg: Double) -> Double {
        guard loadKg > 0 else {
            return 0
        }
        return (loadKg * severeDeloadFactor * 2).rounded() / 2
    }

    static func loadText(_ loadKg: Double) -> String {
        if loadKg == loadKg.rounded() {
            return String(Int(loadKg))
        }
        return String(format: "%.1f", loadKg)
    }
}
