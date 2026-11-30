import BioCoachAnalytics
import BioCoachCoach
import BioCoachDomain

extension WeeklyReviewSection {
    var scores: CoachPillarScores? {
        guard weekSnapshots.isEmpty == false else { return nil }
        return scoringEngine.score(window: weekSnapshots)
    }

    var previousScores: CoachPillarScores? {
        guard previousSnapshots.isEmpty == false else { return nil }
        let target = max(
            previousWeekPlans.filter { $0.activityKind == .gym || $0.activityKind == .minimumViableSession }
                .count,
            1
        )
        return PillarScoringEngine(targetWorkoutsPerWeek: target).score(window: previousSnapshots)
    }

    var action: String {
        OfflineDailyCoach().brief(scores: scores).oneNextAction
    }

    var workouts: [WorkoutSession] {
        weekSnapshots.flatMap(\.workouts)
    }

    var loggedSets: Int {
        workouts.reduce(0) { $0 + $1.sets.count }
    }

    var evidence: WeeklyReviewEvidenceSummary {
        WeeklyReviewEvidenceSummary(snapshots: weekSnapshots, dailyStepGoal: scoringEngine.dailyStepGoal)
    }
}
