import BioCoachAnalytics
public import BioCoachDomain

/// Picks a small action from local data without a model or network request.
public struct OfflineDailyCoach: Sendable {
    public init() {}

    public func brief(
        scores: CoachPillarScores?,
        finding: CorrelationFinding? = nil,
        sleep: SleepRecord? = nil
    ) -> CoachingBriefResponse {
        if let sleep, sleep.durationHours < SleepWindDownPlanner.defaultSleepGoalHours {
            return CoachingBriefResponse(
                headline: "Protect your next wind-down",
                oneNextAction: "Keep the prescribed workout; move only flexible plans that conflict.",
                explanation: "One short night is a cue to protect sleep, not to reduce today's training."
            )
        }
        guard let scores else {
            return CoachingBriefResponse(
                headline: "Start with today",
                oneNextAction: "Log how you feel today.",
                explanation: "A check-in gives you a starting point for tomorrow."
            )
        }
        if scores.readiness < 40 {
            return CoachingBriefResponse(
                headline: "Keep today manageable",
                oneNextAction: "Pick a 15-minute Minimum Viable Session for today.",
                explanation: "Your recent recovery and check-ins suggest a shorter session may fit better."
            )
        }
        if let finding {
            return CoachingBriefResponse(
                headline: finding.triggerSummary,
                oneNextAction: finding.actionableNudge,
                explanation: "This pattern came from \(finding.sampleSize) day pairs."
                    + " Other factors may explain it."
            )
        }
        return CoachingBriefResponse(
            headline: "Make time for movement",
            oneNextAction: "Choose one time for your next workout or walk.",
            explanation: "A specific time makes it easier to see whether your plan fits the day."
        )
    }
}
