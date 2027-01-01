import Foundation
import SpindleDomain
import SpindleSync

extension LinkedPlans {
    /// Follows upcoming workouts the user moved or deleted in their calendar app.
    func followCalendarChanges(now: Date) async throws {
        guard await calendar.permissionStatus() == .authorized else { return }
        var moved: [PlannedActivityBlock] = []
        var deleted: Set<UUID> = []
        for plan in try await plans.fetchAll() where plan.endDate > now {
            guard let eventId = plan.calendarEventId, let calendarId = plan.targetCalendarId else { continue }
            let event = try await calendar.fetchLinkedEvent(
                eventId: eventId,
                calendarId: calendarId,
                planID: plan.id,
                planStartDate: plan.startDate,
                planEndDate: plan.endDate
            )
            switch event {
            case .deleted:
                deleted.insert(plan.id)
            case let .located(window, newEventId, newCalendarId) where !window.isAllDay:
                moved.append(plan
                    .scheduled(from: window.startDate, to: window.endDate)
                    .withCalendarLink(eventId: newEventId, calendarId: newCalendarId))
            case .located, .calendarUnavailable, .indeterminate:
                continue
            }
        }
        guard !moved.isEmpty || !deleted.isEmpty else { return }
        try await plans.follow(moved: moved, deleted: deleted)
    }
}
