#if canImport(EventKit) && !os(watchOS)
    public import BioCoachDomain
    import EventKit
    public import Foundation

    public extension EventKitCalendarDataSource {
        func permissionStatus() async -> CalendarPermissionStatus {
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

        func requestAccess() async throws -> Bool {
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

        func fetchCalendars() async throws -> [CalendarSourceInfo] {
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

        func fetchBusyWindows(
            calendarIds: Set<String>,
            startDate: Date,
            endDate: Date
        ) async throws -> [CalendarBusyWindow] {
            try await fetchBusyWindows(
                calendarIds: calendarIds, startDate: startDate, endDate: endDate, includeTitles: false
            )
        }

        func fetchBusyWindows(
            calendarIds: Set<String>, startDate: Date, endDate: Date, includeTitles: Bool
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
                    title: includeTitles ? ekEvent.title ?? "Busy" : "Busy",
                    startDate: ekEvent.startDate,
                    endDate: ekEvent.endDate,
                    isAllDay: ekEvent.isAllDay,
                    calendarName: includeTitles ? ekEvent.calendar?.title : nil
                )
            }
        }

        func fetchLinkedEvent(
            eventId: String,
            calendarId: String,
            planID: UUID,
            planStartDate: Date,
            planEndDate: Date
        ) async throws -> CalendarLinkedEventLookup {
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
                throw CalendarSyncError.permissionDenied
            }
            let ownershipTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planID.uuidString)"
            if let event = eventStore.event(withIdentifier: eventId) {
                guard Self.owns(event, tag: ownershipTag) else { return .indeterminate }
                return linkedLookup(event)
            }

            let calendars = eventStore.calendars(for: .event)
            let searchWindow = Self.markerSearchMargin
            let predicate = eventStore.predicateForEvents(
                withStart: planStartDate.addingTimeInterval(-searchWindow),
                end: planEndDate.addingTimeInterval(searchWindow),
                calendars: calendars
            )
            let markerMatches = eventStore.events(matching: predicate).filter {
                Self.owns($0, tag: ownershipTag)
            }
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
                throw CalendarSyncError.permissionDenied
            }
            guard markerMatches.count <= 1 else { return .indeterminate }
            if let match = markerMatches.first {
                return linkedLookup(match)
            }
            guard calendars.contains(where: { $0.calendarIdentifier == calendarId }) else {
                return .calendarUnavailable
            }
            return .notFoundOnAccessibleCalendar
        }

        private func linkedLookup(_ event: EKEvent) -> CalendarLinkedEventLookup {
            if event.status == .canceled {
                return .explicitlyDeleted
            }
            guard
                event.endDate > event.startDate,
                let eventId = event.eventIdentifier,
                let calendarId = event.calendar?.calendarIdentifier
            else { return .indeterminate }
            return .located(
                CalendarBusyWindow(
                    id: eventId,
                    calendarId: calendarId,
                    title: "Busy",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    isAllDay: event.isAllDay
                ),
                eventId: eventId,
                calendarId: calendarId
            )
        }

        private static let markerSearchMargin: TimeInterval = 30 * 24 * 60 * 60
    }
#endif
