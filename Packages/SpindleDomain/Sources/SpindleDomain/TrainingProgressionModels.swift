import Foundation

/// Subjective recovery feedback captured before a strength session.
public struct TrainingRecoveryFeedback: Equatable, Sendable {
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
public enum TrainingProgressionAction: String, Equatable, Sendable, CaseIterable {
    case calibrate
    case progressLoad
    case addReps
    case holdLoad
    case reduceVolume
    case deload
}

/// Concrete load, rep, and set target for the next session.
public struct TrainingSetTarget: Equatable, Sendable {
    /// Suggested load in kilograms. Nil means the user has no baseline yet.
    public let loadKg: Double?
    public let reps: Int
    public let sets: Int

    public init(loadKg: Double?, reps: Int, sets: Int) {
        self.loadKg = loadKg.map { $0.isFinite ? max(0, $0) : 0 }
        self.reps = max(1, reps)
        self.sets = max(1, sets)
    }
}

/// Explainable next-session suggestion.
public struct TrainingRecommendation: Equatable, Sendable {
    public let exerciseName: String
    public let action: TrainingProgressionAction
    public let target: TrainingSetTarget
    public let explanation: String
    public let basedOnSessionCount: Int

    public init(
        exerciseName: String,
        action: TrainingProgressionAction,
        target: TrainingSetTarget,
        explanation: String,
        basedOnSessionCount: Int
    ) {
        self.exerciseName = exerciseName
        self.action = action
        self.target = target
        self.explanation = explanation
        self.basedOnSessionCount = basedOnSessionCount
    }
}
