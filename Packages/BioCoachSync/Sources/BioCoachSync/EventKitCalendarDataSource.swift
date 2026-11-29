public import BioCoachDomain
public import Foundation

#if canImport(EventKit)
    import EventKit
#endif

/// Read-only EventKit store seam enabling deterministic adapter testing without touching live calendars.
public protocol EventKitStoreAdapterProtocol: Sendable {
    func authorizationStatus() async -> CalendarPermissionStatus
    func requestFullAccess() async throws -> Bool
    func fetchCalendars() async -> [CalendarSourceInfo]
    func fetchEvents(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> [CalendarBusyWindow]
}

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
        return rawEvents.filter { window in
            CalendarEventQueryMatcher.matches(
                window: window,
                calendarIds: selectedIds,
                startDate: startDate,
                endDate: endDate
            )
        }
    }
}

#if canImport(EventKit)
    private actor LiveEventKitStoreAdapter: EventKitStoreAdapterProtocol {
        private let eventStore: EKEventStore

        init() {
            eventStore = EKEventStore()
        }

        func authorizationStatus() async -> CalendarPermissionStatus {
            switch EKEventStore.authorizationStatus(for: .event) {
            case .authorized, .fullAccess:
                .authorized
            case .denied, .writeOnly:
                .denied
            case .restricted:
                .restricted
            case .notDetermined:
                .notDetermined
            @unknown default:
                .notDetermined
            }
        }

        func requestFullAccess() async throws -> Bool {
            try await eventStore.requestFullAccessToEvents()
        }

        func fetchCalendars() async -> [CalendarSourceInfo] {
            eventStore.calendars(for: .event).map { ek in
                CalendarSourceInfo(
                    id: ek.calendarIdentifier,
                    title: ek.title,
                    accountName: ek.source?.title,
                    colorHex: nil,
                    allowsContentModifications: ek.allowsContentModifications
                )
            }
        }

        func fetchEvents(
            calendarIds: Set<String>,
            startDate: Date,
            endDate: Date
        ) async -> [CalendarBusyWindow] {
            let selected = eventStore.calendars(for: .event).filter {
                calendarIds.contains($0.calendarIdentifier)
            }
            guard !selected.isEmpty else {
                return []
            }
            let predicate = eventStore.predicateForEvents(
                withStart: startDate,
                end: endDate,
                calendars: selected
            )
            return eventStore.events(matching: predicate).compactMap { ekEvent in
                do {
                    return try CalendarBusyWindow(
                        id: ekEvent.eventIdentifier ?? UUID().uuidString,
                        calendarId: ekEvent.calendar?.calendarIdentifier ?? "unknown",
                        title: ekEvent.title ?? "Busy",
                        startDate: ekEvent.startDate,
                        endDate: ekEvent.endDate,
                        isAllDay: ekEvent.isAllDay
                    )
                } catch {
                    return nil
                }
            }
        }
    }
#endif
