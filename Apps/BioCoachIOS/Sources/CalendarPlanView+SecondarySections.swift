import SwiftUI

extension CalendarPlanView {
    @ViewBuilder
    var secondaryPlannerSections: some View {
        CalendarWindDownSection(sleep: sleep, evidenceDay: sleepEvidenceDay, planner: planner)
        CalendarLatestChangeSection(
            changes: planner.changes,
            canUndoLatest: planner.canUndoLatestChange,
            onUndo: { change in Task { await planner.undoRecovery(change) } }
        )
        Section {
            DisclosureGroup("Adherence & trial insights", isExpanded: $detailsExpanded) {
                PlanAdherenceSection(
                    plans: planner.plans,
                    workouts: workouts,
                    matches: activityMatches
                )
                CoachingTrialReviewSection()
            }
        }
    }
}
