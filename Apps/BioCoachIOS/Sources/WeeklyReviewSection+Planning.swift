import BioCoachAnalytics
import BioCoachDomain
import Foundation

extension WeeklyReviewSection {
    var targetWorkoutsPerWeek: Int {
        max(
            thisWeekPlans.filter { $0.activityKind == .gym || $0.activityKind == .minimumViableSession }
                .count,
            1
        )
    }

    var scoringEngine: PillarScoringEngine {
        PillarScoringEngine(targetWorkoutsPerWeek: targetWorkoutsPerWeek)
    }

    var commitmentSummary: String {
        "Commitments: \(thisWeekPlans.count) planned activities; "
            + "\(adherence.total.completed) of \(adherence.total.planned) strength sessions completed; "
            + "\(workouts.count) workouts and \(loggedSets) sets recorded."
    }

    var missingEvidence: [String] {
        let nutritionDays = weekSnapshots.filter { $0.nutrition?.isComplete == true }.count
        let moodDays = weekSnapshots.filter { $0.mood != nil }.count
        return [
            "Nutrition: \(max(0, 7 - nutritionDays)) days missing",
            "Sleep: \(max(0, 7 - evidence.sleepDays)) days missing",
            "Check-ins: \(max(0, 7 - moodDays)) days missing",
            "Steps: \(max(0, 7 - weekSnapshots.filter(\.hasMeasuredSteps).count)) days unmeasured",
        ]
    }

    var nextWeekPlans: [PlannedActivityBlock] {
        guard let week, let nextEnd = calendar.date(byAdding: .day, value: 7, to: week.end)
        else { return [] }
        return plans.filter { $0.startDate >= week.end && $0.startDate < nextEnd }
    }

    var adherence: PlanAdherence {
        let preservedMatches = matches.filter { match in
            if case .matched = match.outcome {
                return true
            }
            return match.wasCorrected
        }
        let resolvedMatches = PlannedActivityMatcher().resolve(
            plans: thisWeekPlans,
            activities: weekSnapshots.flatMap(\.importedActivities),
            existingMatches: preservedMatches
        )
        return PlanAdherence.evaluate(
            plans: thisWeekPlans,
            workouts: workouts,
            matches: resolvedMatches,
            through: week?.end ?? Date(),
            calendar: calendar
        )
    }
}
