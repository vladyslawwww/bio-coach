public import BioCoachDomain
public import Foundation

public extension InMemoryCalendarDataSource {
    func saveOwnedEvent(
        for plan: PlannedActivityBlock,
        inCalendarId calendarId: String
    ) async throws -> String {
        try ensureWritableReady()
        guard let target = calendars.first(where: { $0.id == calendarId }) else {
            throw CalendarSyncError.calendarNotFound
        }
        guard target.allowsContentModifications else { throw CalendarSyncError.calendarReadOnly }
        if let existing = ownedEvents.values.first(where: {
            $0.calendarId == calendarId && $0.notes == plan.ownershipTag
        }) {
            return existing.id
        }
        nextEventNumber += 1
        let eventId = "biocoach-ev-\(nextEventNumber)"
        ownedEvents[eventId] = StoredEvent(
            id: eventId,
            calendarId: calendarId,
            title: plan.calendarEventTitle,
            startDate: plan.startDate,
            endDate: plan.endDate,
            notes: plan.ownershipTag
        )
        return eventId
    }

    func updateOwnedEvent(for plan: PlannedActivityBlock) async throws {
        try ensureWritableReady()
        guard
            let eventId = plan.calendarEventId,
            var existing = ownedEvents[eventId],
            existing.notes == plan.ownershipTag
        else {
            throw CalendarSyncError.unownedEvent
        }
        existing.title = plan.calendarEventTitle
        existing.startDate = plan.startDate
        existing.endDate = plan.endDate
        ownedEvents[eventId] = existing
    }

    func deleteOwnedEvent(eventId: String, planId: UUID) async throws {
        try ensureWritableReady()
        let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planId.uuidString)"
        guard let existing = ownedEvents[eventId], existing.notes == expectedTag else {
            throw CalendarSyncError.unownedEvent
        }
        ownedEvents.removeValue(forKey: eventId)
    }

    private func ensureWritableReady() throws {
        if shouldThrowError {
            throw CalendarSyncError.eventWriteFailed("Simulated write failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
    }
}
