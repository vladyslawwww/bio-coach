import Foundation
import SpindleDomain
import SpindleSync

extension LinkedPlans {
    /// Saves new versions of plans, keeping the old ones when a calendar event cannot follow.
    func replace(_ previous: [PlannedActivityBlock], with plans: [PlannedActivityBlock]) async throws {
        try await self.plans.insert(plans)
        do {
            for plan in plans where plan.calendarEventId != nil {
                try await updateEvent(for: plan)
            }
        } catch {
            try await self.plans.insert(previous)
            await putEventsBack(previous)
            throw error
        }
    }

    /// Puts earlier versions back, whether the plans were moved or deleted since.
    func restore(_ earlier: [PlannedActivityBlock]) async throws {
        let saved = try await plans.fetchAll()
        let current = earlier.compactMap { plan in saved.first { $0.id == plan.id } }
        let moved = current.compactMap { plan in
            earlier.first { $0.id == plan.id }?.withCalendarLink(
                eventId: plan.calendarEventId,
                calendarId: plan.targetCalendarId
            )
        }
        try await replace(current, with: moved)
        for plan in earlier where !current.contains(where: { $0.id == plan.id }) {
            if plan.calendarEventId != nil, let calendarId = plan.targetCalendarId {
                _ = try await link(plan, to: calendarId)
            } else {
                try await plans.insert(plan)
            }
        }
    }

    private func putEventsBack(_ plans: [PlannedActivityBlock]) async {
        for plan in plans {
            do {
                try await calendar.updateOwnedEvent(for: plan)
            } catch {
                // The next read follows whatever the calendar still shows.
            }
        }
    }
}
