import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import SwiftUI

extension CalendarPlanView {
    func loadCalendarPlanner() async {
        await planner.load()
        do {
            try await planner.proposeRoutinePauseIfNeeded(in: DateInterval(start: start, end: end))
        } catch {
            planner.message = "Could not check the selected dates for routine disruption."
        }
        activityMatches = await planner.loadActivityMatches()
        resolveActivityMatches()
    }

    func checkRoutinePauseForSelectedDates() async {
        do {
            try await planner.proposeRoutinePauseIfNeeded(in: DateInterval(start: start, end: end))
        } catch {
            await MainActor.run {
                planner.message = "Could not check the selected dates for routine disruption."
            }
        }
    }

    func resolveActivityMatches() {
        let manualConfirmations = activityMatches.filter { $0.source == .manualEntry }
        let importedMatches = PlannedActivityMatcher().resolve(
            plans: planner.plans,
            activities: importedActivities,
            existingMatches: activityMatches.filter { match in
                if case .matched = match.outcome {
                    return true
                }
                return false
            }
        )
        activityMatches = importedMatches + manualConfirmations.filter { confirmation in
            planner.plans.contains(where: { $0.id == confirmation.activityID })
        }
    }
}
