import BioCoachDomain
import Foundation

#if canImport(EventKit)
    import EventKit

    /// Live read-only `EKEventStore` bridge producing platform-independent `EventKitRawEvent` values.
    actor LiveEventKitStoreAdapter: EventKitStoreAdapterProtocol {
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
        ) async -> [EventKitRawEvent] {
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
            return eventStore.events(matching: predicate).map { ekEvent in
                EventKitRawEvent(
                    id: ekEvent.eventIdentifier ?? UUID().uuidString,
                    calendarId: ekEvent.calendar?.calendarIdentifier ?? "unknown",
                    title: ekEvent.title ?? "Busy",
                    startDate: ekEvent.startDate,
                    endDate: ekEvent.endDate,
                    isAllDay: ekEvent.isAllDay,
                    availability: Self.mapAvailability(ekEvent.availability),
                    status: Self.mapStatus(ekEvent.status)
                )
            }
        }

        private static func mapAvailability(_ availability: EKEventAvailability) -> EventKitAvailability {
            switch availability {
            case .notSupported:
                .notSupported
            case .busy:
                .busy
            case .free:
                .free
            case .tentative:
                .tentative
            case .unavailable:
                .unavailable
            @unknown default:
                .busy
            }
        }

        private static func mapStatus(_ status: EKEventStatus) -> EventKitEventStatus {
            switch status {
            case .none:
                .none
            case .confirmed:
                .confirmed
            case .tentative:
                .tentative
            case .canceled:
                .canceled
            @unknown default:
                .none
            }
        }
    }
#endif
