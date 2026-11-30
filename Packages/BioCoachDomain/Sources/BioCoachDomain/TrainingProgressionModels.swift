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

    /// Shows one focused readiness question only when low energy could affect planned training.
    public static func shouldAskPlanQuestion(energyScore: Int?, hasPlannedTraining: Bool) -> Bool {
        guard hasPlannedTraining, let energyScore else { return false }
        return energyScore <= 2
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

/// User-reported concern that pauses proactive changes to the saved training plan.
public enum TrainingConcern: String, Codable, Equatable, Sendable {
    case pain
    case illness
}

/// Explicit user choice after reviewing a reported training concern.
public enum TrainingConcernDecision: String, Codable, Equatable, Sendable {
    case pause
    case skip
    case alternative
}

/// Concrete load, rep, and set target for the next session.
public struct TrainingSetTarget: Codable, Equatable, Sendable {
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
        let combinedExplanation = explanation.contains(note) ? explanation : "\(explanation) \(note)"
        return Self(
            exerciseName: exerciseName,
            action: action,
            target: TrainingSetTarget(loadKg: loadKg, reps: reps, sets: sets),
            explanation: combinedExplanation,
            basedOnSessionCount: basedOnSessionCount,
            isOverridden: true
        )
    }
}

/// Persisted next-session plan and gym fee settings retained across screen re-entry.
public struct TrainingPlanSnapshot: Codable, Equatable, Sendable {
    public let lastSessionID: UUID?
    public let historyRevision: String?
    public let feedback: TrainingRecoveryFeedback
    public let recommendation: TrainingRecommendation?
    public let isSuggestionKept: Bool
    public let monthlyFee: Double
    public let venuePreferences: TrainingVenuePreferences?
    public let pendingConcern: TrainingConcern?
    public let concernDecision: TrainingConcernDecision?
    public let concernDecisionDate: Date?
    public let coachingTrial: CoachingTrial?
    public let goalConfiguration: LongTermGoalConfiguration?
    public let goalStrategyState: GoalStrategyState?

    private enum CodingKeys: String, CodingKey {
        case lastSessionID
        case historyRevision
        case feedback
        case recommendation
        case isSuggestionKept
        case monthlyFee
        case venuePreferences
        case pendingConcern
        case concernDecision
        case concernDecisionDate
        case coachingTrial
        case goalConfiguration
        case goalStrategyState
    }

    public init(
        lastSessionID: UUID?,
        historyRevision: String? = nil,
        feedback: TrainingRecoveryFeedback,
        recommendation: TrainingRecommendation?,
        isSuggestionKept: Bool = false,
        monthlyFee: Double = 0,
        venuePreferences: TrainingVenuePreferences? = nil,
        pendingConcern: TrainingConcern? = nil,
        concernDecision: TrainingConcernDecision? = nil,
        concernDecisionDate: Date? = nil,
        coachingTrial: CoachingTrial? = nil,
        goalConfiguration: LongTermGoalConfiguration? = nil,
        goalStrategyState: GoalStrategyState? = nil
    ) {
        self.lastSessionID = lastSessionID
        self.historyRevision = historyRevision
        self.feedback = feedback
        self.recommendation = recommendation
        self.isSuggestionKept = isSuggestionKept
        self.monthlyFee = monthlyFee.isFinite ? max(0, monthlyFee) : 0
        self.venuePreferences = venuePreferences
        self.pendingConcern = pendingConcern
        self.concernDecision = concernDecision
        self.concernDecisionDate = concernDecisionDate
        self.coachingTrial = coachingTrial
        self.goalConfiguration = goalConfiguration
        self.goalStrategyState = goalStrategyState
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastSessionID = try container.decodeIfPresent(UUID.self, forKey: .lastSessionID)
        historyRevision = try container.decodeIfPresent(String.self, forKey: .historyRevision)
        feedback = try container.decode(TrainingRecoveryFeedback.self, forKey: .feedback)
        recommendation = try container.decodeIfPresent(TrainingRecommendation.self, forKey: .recommendation)
        isSuggestionKept = try container.decodeIfPresent(Bool.self, forKey: .isSuggestionKept) ?? false
        let decodedFee = try container.decodeIfPresent(Double.self, forKey: .monthlyFee) ?? 0
        monthlyFee = decodedFee.isFinite ? max(0, decodedFee) : 0
        venuePreferences = try container.decodeIfPresent(
            TrainingVenuePreferences.self,
            forKey: .venuePreferences
        )
        pendingConcern = try container.decodeIfPresent(TrainingConcern.self, forKey: .pendingConcern)
        concernDecision = try container.decodeIfPresent(
            TrainingConcernDecision.self,
            forKey: .concernDecision
        )
        concernDecisionDate = try container.decodeIfPresent(Date.self, forKey: .concernDecisionDate)
        coachingTrial = try container.decodeIfPresent(CoachingTrial.self, forKey: .coachingTrial)
        goalConfiguration = try container.decodeIfPresent(
            LongTermGoalConfiguration.self,
            forKey: .goalConfiguration
        )
        goalStrategyState = try container.decodeIfPresent(GoalStrategyState.self, forKey: .goalStrategyState)
    }
}

public extension GymMembershipROI {
    /// Counts completed gym visits inside the half-open interval `[period.start, period.end)`
    /// and derives cost per visit.
    static func from(
        sessions: [WorkoutSession],
        monthlyFee: Double,
        currencyCode: String,
        period: DateInterval
    ) -> GymMembershipROI {
        let visits = sessions.count(where: { session in
            session.isGymVisit && session.startedAt >= period.start && session.startedAt < period.end
        })
        return GymMembershipROI(
            monthlyFee: monthlyFee,
            currencyCode: currencyCode,
            visitsInPeriod: visits
        )
    }
}
