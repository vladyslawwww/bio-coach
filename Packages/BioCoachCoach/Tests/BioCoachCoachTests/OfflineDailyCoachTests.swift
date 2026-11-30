import BioCoachCoach
import BioCoachDomain
import Testing

@Suite("Offline daily coach")
struct OfflineDailyCoachTests {
    @Test("AC-1: Late Fitatu evidence amends the review without alerting when the next action stays the same")
    func lateNutritionWithoutRecommendationChangeDoesNotAlert() {
        let result = WeeklyReviewCorrection.evaluate(
            reviewID: "2026-W48",
            previousRecommendation: "Choose a workout time.",
            updatedRecommendation: "Choose a workout time.",
            context: WeeklyReviewCorrection.Context(
                hasLateFitatuEvidence: true,
                notificationsAuthorized: true,
                previouslyAlertedReviewIDs: []
            )
        )

        #expect(result.isAmended)
        #expect(!result.shouldAlert)
    }

    @Test("AC-1: Late Fitatu evidence alerts once when the next action changes and permission exists")
    func lateNutritionWithRecommendationChangeAlertsOnce() {
        let first = WeeklyReviewCorrection.evaluate(
            reviewID: "2026-W48",
            previousRecommendation: "Choose a workout time.",
            updatedRecommendation: "Pick a 15-minute Minimum Viable Session for today.",
            context: WeeklyReviewCorrection.Context(
                hasLateFitatuEvidence: true,
                notificationsAuthorized: true,
                previouslyAlertedReviewIDs: []
            )
        )
        let repeated = WeeklyReviewCorrection.evaluate(
            reviewID: "2026-W48",
            previousRecommendation: "Choose a workout time.",
            updatedRecommendation: "Pick a 15-minute Minimum Viable Session for today.",
            context: WeeklyReviewCorrection.Context(
                hasLateFitatuEvidence: true,
                notificationsAuthorized: true,
                previouslyAlertedReviewIDs: ["2026-W48"]
            )
        )

        #expect(first.isAmended)
        #expect(first.shouldAlert)
        #expect(!repeated.shouldAlert)
    }

    @Test("AC-1: A changed recommendation does not alert without notification permission")
    func changedRecommendationRespectsPermission() {
        let result = WeeklyReviewCorrection.evaluate(
            reviewID: "2026-W48",
            previousRecommendation: "Choose a workout time.",
            updatedRecommendation: "Pick a 15-minute Minimum Viable Session for today.",
            context: WeeklyReviewCorrection.Context(
                hasLateFitatuEvidence: true,
                notificationsAuthorized: false,
                previouslyAlertedReviewIDs: []
            )
        )

        #expect(result.isAmended)
        #expect(!result.shouldAlert)
    }

    @Test("AC-1: Empty history suggests a check-in")
    func startsWithCheckIn() {
        #expect(OfflineDailyCoach().brief(scores: nil).oneNextAction == "Log how you feel today.")
    }

    @Test("AC-1: One short night protects wind-down without changing the prescribed workout")
    func shortNightDoesNotReduceTraining() {
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 45,
            strength: 80,
            consistency: 75,
            readiness: 30
        )
        let brief = OfflineDailyCoach().brief(
            scores: scores,
            sleep: SleepRecord(durationHours: 5.5, bedtimeHour24: 22)
        )

        #expect(brief.headline == "Protect your next wind-down")
        #expect(brief.oneNextAction.contains("Keep the prescribed workout"))
        #expect(brief.oneNextAction.contains("move only flexible plans"))
    }

    @Test("AC-1: Missing or corrected sleep evidence does not trigger wind-down priority")
    func missingOrCorrectedSleepDoesNotTriggerPriority() {
        let coach = OfflineDailyCoach()
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 80,
            strength: 0,
            consistency: 10,
            readiness: 70
        )
        let missing = coach.brief(scores: scores)
        let corrected = coach.brief(
            scores: scores,
            sleep: SleepRecord(durationHours: 7.8, bedtimeHour24: 22.5)
        )

        #expect(missing.headline != "Protect your next wind-down")
        #expect(corrected.headline != "Protect your next wind-down")
    }

    @Test("AC-1: Low readiness takes priority over a training suggestion")
    func favorsReadiness() {
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 80,
            strength: 0,
            consistency: 10,
            readiness: 30
        )
        let finding = CorrelationFinding(
            id: "sample",
            triggerSummary: "Later bedtime",
            outcomeSummary: "Fewer training days",
            effectDelta: 0.4,
            sampleSize: 10,
            actionableNudge: "Set out training clothes."
        )
        let brief = OfflineDailyCoach().brief(scores: scores, finding: finding)
        #expect(brief.oneNextAction == "Pick a 15-minute Minimum Viable Session for today.")
    }

    @Test("AC-1: A supported observation supplies a next action when readiness is adequate")
    func surfacesObservedPattern() {
        let scores = CoachPillarScores(
            physique: 70,
            longevity: 80,
            strength: 0,
            consistency: 10,
            readiness: 70
        )
        let finding = CorrelationFinding(
            id: "sample",
            triggerSummary: "Later bedtime",
            outcomeSummary: "Fewer training days",
            effectDelta: 0.4,
            sampleSize: 10,
            actionableNudge: "Set out training clothes."
        )
        let brief = OfflineDailyCoach().brief(scores: scores, finding: finding)
        #expect(brief.oneNextAction == "Set out training clothes.")
        #expect(brief.explanation.contains("10 day pairs"))
    }
}
