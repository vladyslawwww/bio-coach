import Foundation

/// Deterministic progression rules based on past performance and recovery feedback.
public enum TrainingProgressionEngine {
    public static let loadIncrementKg: Double = 2.5
    public static let minimumLoadForIncrementKg: Double = 25.0
    public static let topOfRepRange = 12
    public static let bottomOfRepRange = 8
    public static let maxTargetReps = 50
    public static let repStep = 2
    public static let workingSetCount = 3
    public static let minimumViableSetCount = 2
    public static let severeDeloadFactor = 0.9

    /// Suggests the next session target for one exercise.
    public static func recommend(
        history: [WorkoutSession],
        exerciseName: String? = nil,
        exerciseID: String? = nil,
        venueID: String? = nil,
        machineID: String? = nil,
        feedback: TrainingRecoveryFeedback = .neutral,
        isMinimumViableSession: Bool = false
    ) -> TrainingRecommendation {
        let sessions = history.sorted(by: WorkoutSession.chronologicalOrder)
        let name = resolvedExerciseName(sessions: sessions, preferred: exerciseName)
        let resolvedExerciseID = exerciseID ?? TrainingExerciseIdentity.id(for: name)
        let matches: (ExerciseSetLog, String?) -> Bool = { set, sessionVenueID in
            let matchesExercise = set.exerciseID.map { $0 == resolvedExerciseID }
                ??
                (TrainingExerciseIdentity.id(for: set.exerciseName) == TrainingExerciseIdentity
                    .id(for: name))
            return matchesExercise
                && (venueID == nil || (set.venueID ?? sessionVenueID) == venueID)
                && (machineID == nil || set.machineID == machineID)
        }
        let matching = sessions.filter { session in
            session.sets.contains { matches($0, session.venueID) }
        }
        let baseSets = isMinimumViableSession ? minimumViableSetCount : workingSetCount
        guard let latestSession = matching.last else {
            return calibrationRecommendation(exerciseName: name, sets: baseSets)
        }
        let matchingSets = latestSession.sets.filter { matches($0, latestSession.venueID) }
        guard let lastSet = matchingSets.last else {
            return calibrationRecommendation(exerciseName: name, sets: baseSets)
        }
        let context = Context(
            lastSet: lastSet,
            exerciseName: name,
            sets: baseSets,
            loggedSetCount: matchingSets.count,
            sessionCount: matching.count
        )
        return recoveryRecommendation(context: context, feedback: feedback)
            ?? progressionRecommendation(context: context)
    }

    struct Context {
        let lastSet: ExerciseSetLog
        let exerciseName: String
        let sets: Int
        let loggedSetCount: Int
        let sessionCount: Int

        var summary: String {
            "Last session: \(TrainingProgressionEngine.loadText(lastSet.loadKg)) kg x "
                + "\(lastSet.reps) reps at \(lastSet.rir) RIR."
        }

        var safeReps: Int {
            min(lastSet.reps, TrainingProgressionEngine.maxTargetReps)
        }
    }

    private static func resolvedExerciseName(sessions: [WorkoutSession], preferred: String?) -> String {
        if let preferred, !preferred.isEmpty {
            return preferred
        }
        return sessions.last?.sets.last?.exerciseName ?? "First exercise"
    }

    private static func calibrationRecommendation(
        exerciseName: String,
        sets: Int
    ) -> TrainingRecommendation {
        let explanation = "No logged sets for this exercise yet. Pick a load that allows 8 to 12 reps "
            + "with 2 to 3 reps in reserve."
        return TrainingRecommendation(
            exerciseName: exerciseName,
            action: .calibrate,
            target: TrainingSetTarget(loadKg: nil, reps: 10, sets: sets),
            explanation: explanation,
            basedOnSessionCount: 0
        )
    }

    private static func recoveryRecommendation(
        context: Context,
        feedback: TrainingRecoveryFeedback
    ) -> TrainingRecommendation? {
        guard feedback.isLowRecovery else {
            return nil
        }
        let reducedSets = max(1, min(context.sets, context.loggedSetCount) - 1)
        if feedback.isSevereRecoveryDeficit {
            let explanation = "Recovery is clearly low. Use about 90 percent of the last load for "
                + "\(reducedSets) set(s), then rebuild from there."
            return make(
                context: context,
                action: .deload,
                target: TrainingSetTarget(
                    loadKg: deloadedLoad(context.lastSet.loadKg),
                    reps: context.safeReps,
                    sets: reducedSets
                ),
                explanation: explanation
            )
        }
        let volumeGuidance = reducedSets < context.loggedSetCount
            ? "drop to \(reducedSets) set(s)"
            : "hold at \(reducedSets) set"
        let explanation = "Soreness or low energy is elevated. Keep the load and \(volumeGuidance) "
            + "to protect recovery."
        return make(
            context: context,
            action: .reduceVolume,
            target: TrainingSetTarget(
                loadKg: context.lastSet.loadKg,
                reps: context.safeReps,
                sets: reducedSets
            ),
            explanation: explanation
        )
    }

    static func holdRecommendation(
        context: Context,
        explanation: String
    ) -> TrainingRecommendation {
        make(
            context: context,
            action: .holdLoad,
            target: TrainingSetTarget(
                loadKg: context.lastSet.loadKg,
                reps: context.safeReps,
                sets: context.sets
            ),
            explanation: explanation
        )
    }

    static func make(
        context: Context,
        action: TrainingProgressionAction,
        target: TrainingSetTarget,
        explanation: String
    ) -> TrainingRecommendation {
        TrainingRecommendation(
            exerciseName: context.exerciseName,
            action: action,
            target: target,
            explanation: explanation,
            basedOnSessionCount: context.sessionCount
        )
    }
}
