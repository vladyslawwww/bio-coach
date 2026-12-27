import SwiftUI

private struct CalendarDeletionConfirmation: ViewModifier {
    @ObservedObject var planner: CalendarPlanner

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Did you delete this workout from Calendar?",
            isPresented: Binding(
                get: { planner.pendingDeletionConfirmation != nil },
                set: { isPresented in
                    if !isPresented {
                        planner.keepUnresolvedCalendarPlan()
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            if let plan = planner.pendingDeletionConfirmation {
                Button("Record skip", role: .destructive) {
                    Task { await planner.confirmExternalDeletion(plan) }
                }
                .accessibilityIdentifier(AccessibilityID.calendarDeletionConfirm)
            }
            Button("Keep plan and recheck later", role: .cancel) {
                planner.keepUnresolvedCalendarPlan()
            }
            .accessibilityIdentifier(AccessibilityID.calendarDeletionKeep)
        } message: {
            Text("Bio-Coach could not find the workout. Confirm only if you deleted it.")
        }
    }
}

extension View {
    func calendarDeletionConfirmation(planner: CalendarPlanner) -> some View {
        modifier(CalendarDeletionConfirmation(planner: planner))
    }
}
