import BioCoachDomain
import SwiftUI

extension CalendarPlanListRow {
    var planTint: Color {
        switch plan.activityKind {
        case .gym, .minimumViableSession: BioColor.strength
        case .walk, .conditioning, .standingBreak: BioColor.longevity
        case .custom: BioColor.readiness
        }
    }

    @ViewBuilder
    var planTitle: some View {
        switch plan.activityKind {
        case .walk:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier(AccessibilityID.calendarPlannedWalk)
        case .standingBreak:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier(AccessibilityID.calendarPlannedStandingBreak)
        case .gym, .conditioning, .minimumViableSession:
            Text(plan.activityKind.displayTitle).font(.headline)
                .accessibilityIdentifier("biocoach.calendar.plannedActivity")
        case .custom:
            Text(plan.customTitle ?? "Custom commitment").font(.headline)
                .accessibilityIdentifier("biocoach.customCommitment.occurrence")
        }
    }

    var planSubtitle: String {
        let base = "\(plan.durationMinutes) min"
        return plan.calendarEventId == nil ? "\(base) · Local" : "\(base) · Calendar event"
    }
}
