import BioCoachDomain
import Foundation

extension BioCoachAppToolExecutor {
    func makeMovedBlock(
        from existing: PlannedActivityBlock,
        start: Date,
        durationMinutes: Int
    ) -> PlannedActivityBlock {
        PlannedActivityBlock(
            id: existing.id,
            activityKind: existing.activityKind,
            startDate: start,
            endDate: start.addingTimeInterval(Double(durationMinutes) * 60),
            calendarEventId: existing.calendarEventId,
            targetCalendarId: existing.targetCalendarId,
            reservationKey: existing.reservationKey,
            createdAt: existing.createdAt,
            customCommitmentID: existing.customCommitmentID,
            customTitle: existing.customTitle,
            customCriteria: existing.customCriteria,
            customAvailabilityStartMinute: existing.customAvailabilityStartMinute,
            customAvailabilityEndMinute: existing.customAvailabilityEndMinute,
            location: existing.location,
            notes: existing.notes
        )
    }

    func linkCalendarEventOrRollback(for block: PlannedActivityBlock) async throws -> PlannedActivityBlock {
        guard
            await calendarSource.permissionStatus() == .authorized,
            let target = try await fetchWritableCalendar() else { return block }
        let eventId = try await calendarSource.saveOwnedEvent(for: block, inCalendarId: target.id)
        let linked = block.withCalendarLink(eventId: eventId, calendarId: target.id)
        do {
            try await planRepository.insert(linked)
            return linked
        } catch {
            try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: block.id)
            throw error
        }
    }

    func syncUpdatedCalendarOrRollback(
        moved: PlannedActivityBlock,
        previous: PlannedActivityBlock
    ) async throws {
        guard moved.calendarEventId != nil else { return }
        do {
            try await calendarSource.updateOwnedEvent(for: moved)
        } catch {
            try await planRepository.insert(previous)
            throw error
        }
    }

    func deleteCalendarEventOrRollback(for existing: PlannedActivityBlock) async throws {
        guard let eventId = existing.calendarEventId else { return }
        do {
            try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: existing.id)
        } catch {
            try await planRepository.insert(existing)
            throw error
        }
    }

    func restoreMissingPlan(_ block: PlannedActivityBlock) async throws {
        guard block.calendarEventId != nil, let calendarId = block.targetCalendarId else {
            try await planRepository.insert(block)
            return
        }
        let newEventId = try await calendarSource.saveOwnedEvent(for: block, inCalendarId: calendarId)
        let linked = block.withCalendarLink(eventId: newEventId, calendarId: calendarId)
        do {
            try await planRepository.insert(linked)
        } catch {
            try await calendarSource.deleteOwnedEvent(eventId: newEventId, planId: block.id)
            throw error
        }
    }

    private func fetchWritableCalendar() async throws -> CalendarSourceInfo? {
        try await calendarSource.fetchCalendars().first(where: \.allowsContentModifications)
    }
}
