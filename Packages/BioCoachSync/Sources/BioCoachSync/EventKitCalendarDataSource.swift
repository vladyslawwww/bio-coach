public import BioCoachDomain
public import Foundation

#if canImport(EventKit)
    import EventKit

    /// Production EventKit adapter strictly performing read-only calendar queries.
    public actor EventKitCalendarDataSource: CalendarDataSourceProtocol {
        private let eventStore: EKEventStore

        public init() {
            eventStore = EKEventStore()
        }

        init(eventStore: EKEventStore) {
            self.eventStore = eventStore
        }

        public func permissionStatus() async -> CalendarPermissionStatus {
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
            if #available(iOS 17.0, macOS 14.0, watchOS 10.0, *) {
                try await eventStore.requestFullAccessToEvents()
            } else {
                try await withCheckedThrowingContinuation { continuation in
                    eventStore.requestAccess(to: .event) { granted, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume(returning: granted)
                        }
                    }
                }
            }
        }

        public func fetchCalendars() async throws -> [CalendarSourceInfo] {
            let status = await permissionStatus()
            guard status == .authorized else {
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
            let status = await permissionStatus()
            guard status == .authorized else {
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
                $0.availability != .free && $0.status != .canceled && $0.endDate > $0.startDate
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
#endif
