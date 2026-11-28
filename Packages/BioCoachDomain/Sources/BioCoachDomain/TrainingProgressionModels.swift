public import Foundation

/// Subjective recovery feedback captured before a strength session.
public struct TrainingRecoveryFeedback: Codable, Equatable, Sendable {
    /// Soreness rating from 1 (fresh) to 5 (very sore).
    public let soreness: Int
    /// Energy rating from 1 (drained) to 5 (charged).
    public let energy: Int

    public init(soreness: Int, energy: Int) {
        self.soreness = min(max(soreness, 1), 5)
        self.energy = min(max(energy, 1), 5)
    }

    /// Balanced default used when the user skips the feedback step.
    public static let neutral = Self(soreness: 2, energy: 4)

    /// True when soreness or energy signals that volume should come down.
    public var isLowRecovery: Bool {
        soreness >= 4 || energy <= 2
    }

    /// True when soreness or energy signals a deliberate deload.
    public var isSevereRecoveryDeficit: Bool {
        soreness >= 5 || energy <= 1
    }
}

/// Transparent reason behind a next-session suggestion.
public enum TrainingProgressionAction: String, Codable, Equatable, Sendable, CaseIterable {
    case calibrate
    case progressLoad
    case addReps
    case holdLoad
    case reduceVolume
    case deload
}

/// Concrete load, rep, and set target for the next session.
public struct TrainingSetTarget: Codable, Equatable, Sendable {
    /// Suggested load in kilograms. Nil means the user has no baseline yet.
    public let loadKg: Double?
    public let reps: Int
    public let sets: Int

    public init(loadKg: Double?, reps: Int, sets: Int) {
        self.loadKg = loadKg.map { max(0, $0) }
        self.reps = max(1, reps)
        self.sets = max(1, sets)
    }
}

/// Explainable next-session suggestion that the user may keep or override.
public struct TrainingRecommendation: Codable, Equatable, Sendable {
    public let exerciseName: String
    public let action: TrainingProgressionAction
    public let target: TrainingSetTarget
    public let explanation: String
    public let basedOnSessionCount: Int
    public let isOverridden: Bool

    public init(
        exerciseName: String,
        action: TrainingProgressionAction,
        target: TrainingSetTarget,
        explanation: String,
        basedOnSessionCount: Int,
        isOverridden: Bool = false
    ) {
        self.exerciseName = exerciseName
        self.action = action
        self.target = target
        self.explanation = explanation
        self.basedOnSessionCount = basedOnSessionCount
        self.isOverridden = isOverridden
    }

    /// Applies the user's own target while keeping the original deterministic reasoning visible.
    public func overridden(loadKg: Double?, reps: Int, sets: Int) -> Self {
        let note = "You set your own target for this session, so this override is kept as chosen."
        return Self(
            exerciseName: exerciseName,
            action: action,
            target: TrainingSetTarget(loadKg: loadKg, reps: reps, sets: sets),
            explanation: "\(explanation) \(note)",
            basedOnSessionCount: basedOnSessionCount,
            isOverridden: true
        )
    }
}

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
        return make(
            exerciseName: exerciseName,
            action: .calibrate,
            target: TrainingSetTarget(loadKg: nil, reps: 10, sets: sets),
            explanation: explanation,
            sessionCount: 0
        )
    }

    private static func recoveryRecommendation(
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

    private static func progressionRecommendation(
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

    private static func loadProgression(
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

    private static func holdRecommendation(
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

    private static func make(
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

    private static func deloadedLoad(_ loadKg: Double) -> Double {
        guard loadKg > 0 else {
            return 0
        }
        return (loadKg * severeDeloadFactor * 2).rounded() / 2
    }

    private static func loadText(_ loadKg: Double) -> String {
        if loadKg == loadKg.rounded() {
            return String(Int(loadKg))
        }
        return String(format: "%.1f", loadKg)
    }
}

public extension GymMembershipROI {
    /// Counts completed sessions inside a period and derives cost per visit.
    static func from(
        sessions: [WorkoutSession],
        monthlyFee: Double,
        currencyCode: String,
        period: DateInterval
    ) -> GymMembershipROI {
        let visits = sessions.count(where: { period.contains($0.startedAt) })
        return GymMembershipROI(
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            visitsInPeriod: visits
        )
    }
}
