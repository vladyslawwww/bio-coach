import BioCoachDomain
import SwiftUI

struct CalendarPlanListSection: View {
    @ObservedObject var planner: CalendarPlanner

    var body: some View {
        Section("Planned blocks") {
            if planner.plans.isEmpty {
                Text("No plans yet.").foregroundStyle(.secondary)
            }
            ForEach(planner.plans) { plan in
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.activityKind.displayTitle).font(.headline)
                    Text(plan.startDate, format: .dateTime)
                    Text(planSubtitle(plan)).foregroundStyle(.secondary)
                }
                if plan.activityKind == .gym {
                    Button("Convert to 15-min MVS") {
                        Task { await planner.convertToMVS(plan) }
                    }
                }
                Button("Move +30 min") {
                    Task { await planner.reschedule(plan, by: 1800) }
                }
                Button("Delete plan", role: .destructive) { Task { await planner.delete(plan) } }
                    .accessibilityIdentifier(AccessibilityID.calendarDelete)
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

    private func planSubtitle(_ plan: PlannedActivityBlock) -> String {
        let base = "\(plan.durationMinutes) min"
        return plan.calendarEventId == nil ? "\(base) · Local" : "\(base) · Calendar event"
    }
}

private extension PlannedActivityKind {
    var displayTitle: String {
        switch self {
        case .gym: "Gym"
        case .walk: "Walk"
        case .minimumViableSession: "Minimum Viable Session"
        }
    }
}
