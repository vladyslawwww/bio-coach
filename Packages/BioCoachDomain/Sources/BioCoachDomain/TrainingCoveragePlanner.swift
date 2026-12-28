import Foundation

/// Major movement groups used to keep a short session balanced.
public enum TrainingCoverageGroup: String, Codable, Equatable, Sendable, CaseIterable {
    case lowerBody
    case hipHinge
    case push
    case pull
    case trunk
}

/// Equipment options the user can select for today's session.
public enum TrainingEquipment: String, Codable, Equatable, Sendable, CaseIterable, Identifiable {
    case gym
    case dumbbells
    case bands
    case bodyweight

    public var id: String {
        rawValue
    }

    public var title: String {
        switch self {
        case .gym: "Full gym"
        case .dumbbells: "Dumbbells"
        case .bands: "Resistance bands"
        case .bodyweight: "Bodyweight"
        }
    }
}

/// One equipment-matched exercise and its deterministic next-session target.
public struct TrainingCoveragePrescription: Codable, Equatable, Sendable, Identifiable {
    public let group: TrainingCoverageGroup
    public let recommendation: TrainingRecommendation

    public var id: String {
        group.rawValue
    }

    public init(group: TrainingCoverageGroup, recommendation: TrainingRecommendation) {
        self.group = group
        self.recommendation = recommendation
    }
}

/// Deterministic full-body exercise choices that reuse the established progression rules.
public enum TrainingCoveragePlanner {
    /// The time policy keeps all five movement groups: one set for 15 through 29 minutes,
    /// two sets for 30 through 44 minutes, and three sets from 45 minutes onward.
    public static func plan(
        equipment: TrainingEquipment,
        availableMinutes: Int,
        history: [WorkoutSession],
        feedback: TrainingRecoveryFeedback = .neutral
    ) -> [TrainingCoveragePrescription] {
        let timeFitSets = availableMinutes < 30 ? 1 : (availableMinutes < 45 ? 2 : 3)
        return exerciseNames(for: equipment).map { group, name in
            let recommendation = TrainingProgressionEngine.recommend(
                history: history,
                exerciseName: name,
                feedback: feedback
            )
            let target = TrainingSetTarget(
                loadKg: recommendation.target.loadKg,
                reps: recommendation.target.reps,
                sets: min(timeFitSets, recommendation.target.sets)
            )
            let sets = target.sets
            let explanation = "\(recommendation.explanation) "
                + "Time fit: \(sets) set(s) in your selected session."
            return TrainingCoveragePrescription(
                group: group,
                recommendation: TrainingRecommendation(
                    exerciseName: name,
                    action: recommendation.action,
                    target: target,
                    explanation: explanation,
                    basedOnSessionCount: recommendation.basedOnSessionCount,
                    isOverridden: recommendation.isOverridden
                )
            )
        }
    }

    private static func exerciseNames(
        for equipment: TrainingEquipment
    ) -> [(TrainingCoverageGroup, String)] {
        switch equipment {
        case .gym:
            [
                (.lowerBody, "Leg Press"),
                (.hipHinge, "Romanian Deadlift"),
                (.push, "Machine Chest Press"),
                (.pull, "Seated Cable Row"),
                (.trunk, "Cable Pallof Press"),
            ]
        case .dumbbells:
            [
                (.lowerBody, "Goblet Squat"),
                (.hipHinge, "Dumbbell Romanian Deadlift"),
                (.push, "Dumbbell Floor Press"),
                (.pull, "One-Arm Dumbbell Row"),
                (.trunk, "Dead Bug"),
            ]
        case .bands:
            [
                (.lowerBody, "Band Squat"),
                (.hipHinge, "Band Hip Hinge"),
                (.push, "Band Chest Press"),
                (.pull, "Band Row"),
                (.trunk, "Pallof Press"),
            ]
        case .bodyweight:
            [
                (.lowerBody, "Sit-to-Stand"),
                (.hipHinge, "Glute Bridge"),
                (.push, "Incline Push-Up"),
                (.pull, "Prone W Raise"),
                (.trunk, "Dead Bug"),
            ]
        }
    }
}
