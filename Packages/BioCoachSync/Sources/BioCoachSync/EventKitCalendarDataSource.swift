public import BioCoachDomain
public import Foundation

#if canImport(EventKit)
    import EventKit
#endif

/// Production EventKit adapter strictly performing read-only calendar queries.
public actor EventKitCalendarDataSource: CalendarDataSourceProtocol {
    private let store: any EventKitStoreAdapterProtocol

    public init(store: any EventKitStoreAdapterProtocol) {
        self.store = store
    }

    #if canImport(EventKit)
        public init() {
            store = LiveEventKitStoreAdapter()
        }
    #endif

    /// Emits whenever the EventKit store broadcasts `EKEventStoreChanged`.
    public static func storeChangeNotifications() -> AsyncStream<Void> {
        #if canImport(EventKit)
            let name = Notification.Name.EKEventStoreChanged
        #else
            let name = Notification.Name("EKEventStoreChangedNotification")
        #endif
        return AsyncStream { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: name) {
                    continuation.yield(())
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Maps one raw EventKit event into a busy window, excluding explicitly free and canceled events
    /// while retaining busy, tentative, unavailable, and unsupported-availability events.
    public static func mapBusyWindow(from rawEvent: EventKitRawEvent) -> CalendarBusyWindow? {
        guard rawEvent.status != .canceled, rawEvent.availability != .free else {
            return nil
        }
        do {
            return try CalendarBusyWindow(
                id: rawEvent.id,
                calendarId: rawEvent.calendarId,
                title: rawEvent.title,
                startDate: rawEvent.startDate,
                endDate: rawEvent.endDate,
                isAllDay: rawEvent.isAllDay
            )
        } catch {
            return nil
        }
    }

    public func permissionStatus() async -> CalendarPermissionStatus {
        await store.authorizationStatus()
    }

    public func requestAccess() async throws -> Bool {
        do {
            return try await store.requestFullAccess()
        } catch let syncError as CalendarSyncError {
            throw syncError
        } catch {
            throw CalendarSyncError.accessRequestFailed(error.localizedDescription)
        }
    }

    public func fetchCalendars() async throws -> [CalendarSourceInfo] {
        let status = await store.authorizationStatus()
        guard status == .authorized else {
            throw CalendarSyncError.permissionDenied
        }
        return await store.fetchCalendars()
    }

    public func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow] {
        let status = await store.authorizationStatus()
        guard status == .authorized else {
            throw CalendarSyncError.permissionDenied
        }

        let availableIds = await Set(store.fetchCalendars().map(\.id))
        let selectedIds = availableIds.intersection(calendarIds)
        guard !selectedIds.isEmpty else {
            return []
        }

        let rawEvents = await store.fetchEvents(
            calendarIds: selectedIds,
            startDate: startDate,
            endDate: endDate
        )
        return rawEvents.compactMap(Self.mapBusyWindow(from:)).filter { window in
            CalendarEventQueryMatcher.matches(
                window: window,
                calendarIds: selectedIds,
                startDate: startDate,
                endDate: endDate
            )
        }
    }
}
