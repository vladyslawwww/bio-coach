import BioCoachAnalytics
import BioCoachDomain
import SwiftUI

struct CalendarPlanListSection: View {
    @ObservedObject var planner: CalendarPlanner
    let availability: DateInterval
    let workouts: [WorkoutSession]
    @Binding var matches: [ActivityMatch]

    var body: some View {
        Section("Planned blocks") {
            if planner.plans.isEmpty {
                Text("No plans yet.").foregroundStyle(.secondary)
            }
            ForEach(planner.plans) { plan in
                CalendarPlanListRow(
                    planner: planner,
                    plan: plan,
                    availability: availability,
                    workouts: workouts,
                    matches: $matches
                )
            }
            if planner.needsRepair {
                Button("Retry repair") { Task { await planner.retryRepair() } }
            } else if !planner.undoHistory.isEmpty {
                Button("Undo last change") { Task { await planner.undo() } }
                    .accessibilityIdentifier(AccessibilityID.calendarUndo)
            }
        }
        .disabled(planner.isWriting)
    }
}
