public import Foundation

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
