public import BioCoachDomain
public import Foundation

public extension InMemoryCalendarDataSource {
    func permissionStatus() async -> CalendarPermissionStatus {
        status
    }

    func requestAccess() async throws -> Bool {
        if shouldThrowError {
            throw CalendarSyncError.accessRequestFailed("Simulated access failure")
        }
        if status == .notDetermined {
            status = .authorized
            return true
        }
        return status == .authorized
    }

    func fetchCalendars() async throws -> [CalendarSourceInfo] {
        if shouldThrowError {
            throw CalendarSyncError.calendarFetchFailed("Simulated calendar fetch failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        return calendars
    }

    func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow] {
        if shouldThrowError {
            throw CalendarSyncError.eventFetchFailed("Simulated event fetch failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        return busyWindows.filter { window in
            calendarIds.contains(window.calendarId) &&
                window.endDate >= startDate &&
                window.startDate <= endDate
        }
    }

    func fetchLinkedEvent(
        eventId: String,
        calendarId: String,
        planID: UUID,
        planStartDate: Date,
        planEndDate: Date
    ) async throws -> CalendarLinkedEventLookup {
        if shouldThrowError || shouldThrowEventFetchError {
            throw CalendarSyncError.eventFetchFailed("Simulated event fetch failure")
        }
        guard status == .authorized else { throw CalendarSyncError.permissionDenied }
        let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planID.uuidString)"
        if
            let deleted = explicitlyDeletedEvents[eventId],
            deleted.calendarId == calendarId, deleted.planID == planID
        {
            return .explicitlyDeleted
        }
        if let stored = ownedEvents[eventId] {
            guard stored.notes == expectedTag else { return .indeterminate }
            return located(stored)
        }
        let searchStart = planStartDate.addingTimeInterval(-Self.markerSearchMargin)
        let searchEnd = planEndDate.addingTimeInterval(Self.markerSearchMargin)
        let markerMatches = ownedEvents.values.filter {
            $0.notes == expectedTag && $0.endDate >= searchStart && $0.startDate <= searchEnd
        }
        guard markerMatches.count <= 1 else { return .indeterminate }
        if let match = markerMatches.first {
            return located(match)
        }
        guard calendars.contains(where: { $0.id == calendarId }) else { return .calendarUnavailable }
        return .notFoundOnAccessibleCalendar
    }

    private func located(_ event: StoredEvent) -> CalendarLinkedEventLookup {
        .located(
            CalendarBusyWindow(
                id: event.id,
                calendarId: event.calendarId,
                title: event.title,
                startDate: event.startDate,
                endDate: event.endDate
            ),
            eventId: event.id,
            calendarId: event.calendarId
        )
    }
}
