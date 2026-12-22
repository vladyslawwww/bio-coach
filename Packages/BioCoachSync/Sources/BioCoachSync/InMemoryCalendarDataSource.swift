public import BioCoachDomain
public import Foundation

/// Deterministic in-memory calendar fake for tests, offline mode, and DEBUG scenarios.
public actor InMemoryCalendarDataSource: CalendarDataSourceProtocol, CalendarEventWriterProtocol {
    struct StoredEvent {
        var id: String
        var calendarId: String
        var title: String
        var startDate: Date
        var endDate: Date
        let notes: String
    }

    var status: CalendarPermissionStatus
    var calendars: [CalendarSourceInfo]
    var busyWindows: [CalendarBusyWindow]
    var ownedEvents: [String: StoredEvent] = [:]
    var explicitlyDeletedEvents: [String: (calendarId: String, planID: UUID)] = [:]
    var nextEventNumber = 0
    var shouldThrowError: Bool
    var shouldThrowEventFetchError = false

    public init(
        status: CalendarPermissionStatus = .authorized,
        calendars: [CalendarSourceInfo] = [],
        busyWindows: [CalendarBusyWindow] = [],
        ownedPlans: [PlannedActivityBlock] = [],
        shouldThrowError: Bool = false
    ) {
        self.status = status
        self.calendars = calendars
        self.busyWindows = busyWindows
        ownedEvents = Dictionary(uniqueKeysWithValues: ownedPlans.compactMap { plan in
            guard
                let eventId = plan.calendarEventId,
                let calendarId = plan.targetCalendarId
            else { return nil }
            return (
                eventId,
                StoredEvent(
                    id: eventId,
                    calendarId: calendarId,
                    title: plan.calendarEventTitle,
                    startDate: plan.startDate,
                    endDate: plan.endDate,
                    notes: plan.ownershipTag
                )
            )
        })
        self.shouldThrowError = shouldThrowError
    }

    public func setStatus(_ newStatus: CalendarPermissionStatus) {
        status = newStatus
    }

    public func setCalendars(_ newCalendars: [CalendarSourceInfo]) {
        calendars = newCalendars
    }

    public func setBusyWindows(_ newWindows: [CalendarBusyWindow]) {
        busyWindows = newWindows
    }

    public func moveOwnedEventExternally(eventId: String, startDate: Date, endDate: Date) {
        guard var event = ownedEvents[eventId] else { return }
        event.startDate = startDate
        event.endDate = max(startDate, endDate)
        ownedEvents[eventId] = event
    }

    public func moveOwnedEventToCalendarExternally(eventId: String, calendarId: String) -> String? {
        guard
            calendars.contains(where: { $0.id == calendarId }),
            var event = ownedEvents.removeValue(forKey: eventId)
        else { return nil }
        nextEventNumber += 1
        let newEventId = "biocoach-ev-\(nextEventNumber)"
        event.id = newEventId
        event.calendarId = calendarId
        ownedEvents[newEventId] = event
        return newEventId
    }

    public func makeOwnedEventUnresolvable(eventId: String) {
        ownedEvents.removeValue(forKey: eventId)
    }

    public func setShouldThrowError(_ flag: Bool) {
        shouldThrowError = flag
    }

    public func setEventFetchShouldThrowError(_ flag: Bool) {
        shouldThrowEventFetchError = flag
    }

    public func externallyDeleteOwnedEvent(eventId: String, planID: UUID) {
        guard
            let event = ownedEvents.removeValue(forKey: eventId),
            event.notes == "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planID.uuidString)"
        else { return }
        explicitlyDeletedEvents[eventId] = (event.calendarId, planID)
    }

    public func ownedEventCount() -> Int {
        ownedEvents.count
    }

    public func eventNotes(for eventId: String) -> String? {
        ownedEvents[eventId]?.notes
    }

    public func eventWindow(for eventId: String) -> CalendarBusyWindow? {
        guard let stored = ownedEvents[eventId] else { return nil }
        return CalendarBusyWindow(
            id: stored.id,
            calendarId: stored.calendarId,
            title: stored.title,
            startDate: stored.startDate,
            endDate: stored.endDate
        )
    }

    static let markerSearchMargin: TimeInterval = 30 * 24 * 60 * 60
}
