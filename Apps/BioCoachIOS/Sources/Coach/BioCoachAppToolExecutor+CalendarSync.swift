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
            customAvailabilityEndMinute: existing.customAvailabilityEndMinute
        )
    }

    func linkCalendarEventSafely(for block: PlannedActivityBlock) async -> PlannedActivityBlock {
        guard await calendarSource.permissionStatus() == .authorized else { return block }
        do {
            let calendars = try await calendarSource.fetchCalendars()
            guard let target = calendars.first(where: \.allowsContentModifications) else { return block }
            let eventId = try await calendarSource.saveOwnedEvent(for: block, inCalendarId: target.id)
            let linked = block.withCalendarLink(eventId: eventId, calendarId: target.id)
            if await insertPlanSilently(linked) {
                return linked
            }
            await deleteOwnedEventSilently(eventId: eventId, planId: block.id)
            return block
        } catch {
            return block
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
            _ = await insertPlanSilently(previous)
            throw error
        }
    }

    func deleteCalendarEventOrRollback(for existing: PlannedActivityBlock) async throws {
        guard let eventId = existing.calendarEventId else { return }
        do {
            try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: existing.id)
        } catch {
            _ = await insertPlanSilently(existing)
            throw error
        }
    }

    func insertPlanSilently(_ block: PlannedActivityBlock) async -> Bool {
        do {
            try await planRepository.insert(block)
            return true
        } catch {
            return false
        }
    }

    func deleteOwnedEventSilently(eventId: String, planId: UUID) async {
        do {
            try await calendarSource.deleteOwnedEvent(eventId: eventId, planId: planId)
        } catch {}
    }
}
