import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct WeeklyReviewCustomCommitmentRow: View {
    let plans: [PlannedActivityBlock]
    let matches: [ActivityMatch]
    let through: Date
    let calendar: Calendar

    var body: some View {
        let count = PlanAdherence.evaluate(
            plans: plans,
            workouts: [],
            matches: matches,
            through: through,
            calendar: calendar
        ).customCommitments
        if count.planned > 0 {
            Text("Custom commitments: \(count.completed) of \(count.planned) confirmed.")
                .accessibilityIdentifier("biocoach.weeklyReview.customCommitments")
        }
    }
}

struct WeeklyReviewEvidenceSummary {
    let proteinTargetDays: Int
    let stepGoalDays: Int
    let hardSets: Int
    let activeDays: Int
    let checkInDays: Int
    let sleepDays: Int

    init(snapshots: [DailyHealthSnapshot], dailyStepGoal: Int) {
        proteinTargetDays = snapshots.filter { snapshot in
            guard let nutrition = snapshot.nutrition, nutrition.isComplete else { return false }
            return nutrition.proteinGrams >= nutrition.targetProteinGrams
        }.count
        stepGoalDays = snapshots.filter { ($0.measuredSteps ?? 0) >= dailyStepGoal }.count
        hardSets = snapshots.flatMap(\.workouts).flatMap(\.sets).filter { $0.rir <= 3 }.count
        activeDays = snapshots.filter { ($0.measuredSteps ?? 0) >= dailyStepGoal / 2 }.count
        checkInDays = snapshots.filter { $0.mood != nil }.count
        sleepDays = snapshots.filter { $0.sleep != nil }.count
    }
}
