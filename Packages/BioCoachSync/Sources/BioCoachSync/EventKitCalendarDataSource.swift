public import BioCoachDomain
public import Foundation

#if canImport(EventKit)
    import EventKit

    /// Production EventKit adapter for busy windows and user-requested exports.
    public actor EventKitCalendarDataSource: CalendarDataSourceProtocol, CalendarEventExporting {
        private let eventStore: EKEventStore

        public init() {
            eventStore = EKEventStore()
        }

        public func permissionStatus() -> CalendarPermissionStatus {
            let ekStatus = EKEventStore.authorizationStatus(for: .event)
            switch ekStatus {
            case .authorized, .fullAccess:
                return .authorized
            case .denied, .writeOnly:
                return .denied
            case .restricted:
                return .restricted
            case .notDetermined:
                return .notDetermined
            @unknown default:
                return .notDetermined
            }
        }

        public func requestAccess() async throws -> Bool {
            try await withCheckedThrowingContinuation { continuation in
                eventStore.requestFullAccessToEvents { granted, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: granted)
                    }
                }
            }
        }

        public func createExport(_ plan: PlannedActivityBlock, calendarID: String) throws -> String {
            guard case .authorized = permissionStatus() else { throw CalendarSyncError.permissionDenied }
            return try CalendarEventExporter(store: EventKitExportStore(store: eventStore))
                .create(plan, calendarID: calendarID)
        }

        public func fetchCalendars() async throws -> [CalendarSourceInfo] {
            let status = permissionStatus()
            guard case .authorized = status else {
                throw CalendarSyncError.permissionDenied
            }

            let ekCalendars = eventStore.calendars(for: .event)
            return ekCalendars.map { ek in
                CalendarSourceInfo(
                    id: ek.calendarIdentifier,
                    title: ek.title,
                    accountName: ek.source?.title,
                    colorHex: nil,
                    allowsContentModifications: ek.allowsContentModifications
                )
            }
        }

        public func fetchBusyWindows(
            calendarIds: Set<String>,
            startDate: Date,
            endDate: Date
        ) async throws -> [CalendarBusyWindow] {
            let status = permissionStatus()
            guard case .authorized = status else {
                throw CalendarSyncError.permissionDenied
            }

            let allCalendars = eventStore.calendars(for: .event)
            let selected = allCalendars.filter { calendarIds.contains($0.calendarIdentifier) }
            guard !selected.isEmpty else {
                return []
            }

            let predicate = eventStore.predicateForEvents(
                withStart: startDate,
                end: endDate,
                calendars: selected
            )
            let events = eventStore.events(matching: predicate)

            return events.filter {
                guard
                    $0.availability != .free,
                    $0.status != .canceled
                else {
                    return false
                }
                switch $0.endDate.compare($0.startDate) {
                case .orderedDescending:
                    return true
                case .orderedAscending, .orderedSame:
                    return false
                }
            }.map { ekEvent in
                CalendarBusyWindow(
                    id: ekEvent.eventIdentifier ?? UUID().uuidString,
                    calendarId: ekEvent.calendar?.calendarIdentifier ?? "unknown",
                    title: "Busy",
                    startDate: ekEvent.startDate,
                    endDate: ekEvent.endDate,
                    isAllDay: ekEvent.isAllDay
                )
            }
        }
    }

    private struct EventKitExportStore: CalendarExportStore {
        let store: EKEventStore

        func makeEvent(inWritableCalendar calendarID: String) -> EKEvent? {
            guard
                let calendar = store.calendar(withIdentifier: calendarID),
                calendar.allowsContentModifications,
                calendar.allowedEntityTypes.contains(.event) else { return nil }
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.availability = .busy
            return event
        }

        func event(withID id: String) -> EKEvent? {
            store.event(withIdentifier: id)
        }

        func save(_ event: EKEvent) throws {
            try store.save(event, span: .thisEvent, commit: true)
        }

        func remove(_ event: EKEvent) throws {
            try store.remove(event, span: .thisEvent, commit: true)
        }
    }

    extension EKEvent: CalendarExportEvent {
        package var exportID: String? {
            eventIdentifier
        }

        package var exportCalendarID: String? {
            calendar?.calendarIdentifier
        }

        package var allowsExportModification: Bool {
            if let calendar {
                return calendar.allowsContentModifications && !hasRecurrenceRules && !isDetached
            }
            return false
        }

        package func change(title: String?, start: Date, end: Date) {
            if let title {
                self.title = title
            }
            startDate = start
            endDate = end
        }
    }
#endif
