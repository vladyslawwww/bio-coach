import Foundation

/// Deterministic progression rules based on past performance and recovery feedback.
public enum TrainingProgressionEngine {
    public static let loadIncrementKg: Double = 2.5
    public static let topOfRepRange = 12
    public static let bottomOfRepRange = 8
    public static let workingSetCount = 3
    public static let minimumViableSetCount = 2
    public static let severeDeloadFactor = 0.9

    /// Suggests the next session target for one exercise.
    public static func recommend(
        history: [WorkoutSession],
        exerciseName: String? = nil,
        feedback: TrainingRecoveryFeedback = .neutral,
        isMinimumViableSession: Bool = false
    ) -> TrainingRecommendation {
        let sessions = history.sorted { $0.startedAt < $1.startedAt }
        let name = resolvedExerciseName(sessions: sessions, preferred: exerciseName)
        let matching = sessions.filter { session in
            session.sets.contains { $0.exerciseName == name }
        }
        let baseSets = isMinimumViableSession ? Self.minimumViableSetCount : Self.workingSetCount
        guard let lastSet = matching.last?.sets.last(where: { $0.exerciseName == name }) else {
            return calibrationRecommendation(exerciseName: name, sets: baseSets)
        }
        if let recovery = recoveryRecommendation(
            lastSet: lastSet,
            exerciseName: name,
            feedback: feedback,
            baseSets: baseSets,
            sessionCount: matching.count
        ) {
            return recovery
        }
        return progressionRecommendation(
            lastSet: lastSet,
            exerciseName: name,
            sets: baseSets,
            sessionCount: matching.count
        )
    }

    static func resolvedExerciseName(sessions: [WorkoutSession], preferred: String?) -> String {
        if let preferred, !preferred.isEmpty {
            return preferred
        }
        return sessions.last?.sets.last?.exerciseName ?? "First exercise"
    }

    static func calibrationRecommendation(
        exerciseName: String,
        sets: Int
    ) -> TrainingRecommendation {
        let explanation = "No logged sets for this exercise yet. Pick a load that allows 8 to 12 reps "
            + "with 2 to 3 reps in reserve."
        return make(
            exerciseName: exerciseName,
            action: .calibrate,
            target: TrainingSetTarget(loadKg: nil, reps: 10, sets: sets),
            explanation: explanation,
            sessionCount: 0
        )
    }

    static func recoveryRecommendation(
        lastSet: ExerciseSetLog,
        exerciseName: String,
        feedback: TrainingRecoveryFeedback,
        baseSets: Int,
        sessionCount: Int
    ) -> TrainingRecommendation? {
        guard feedback.isLowRecovery else {
            return nil
        }
        let sets = max(1, baseSets - 1)
        if feedback.isSevereRecoveryDeficit {
            let explanation = "Recovery is clearly low. Use about 90 percent of the last load for "
                + "\(sets) set(s), then rebuild from there."
            return make(
                exerciseName: exerciseName,
                action: .deload,
                target: TrainingSetTarget(
                    loadKg: deloadedLoad(lastSet.loadKg),
                    reps: lastSet.reps,
                    sets: sets
                ),
                explanation: explanation,
                sessionCount: sessionCount
            )
        }
        let explanation = "Soreness or low energy is elevated. Keep the load and drop to "
            + "\(sets) set(s) to protect recovery."
        return make(
            exerciseName: exerciseName,
            action: .reduceVolume,
            target: TrainingSetTarget(loadKg: lastSet.loadKg, reps: lastSet.reps, sets: sets),
            explanation: explanation,
            sessionCount: sessionCount
        )
    }
}
