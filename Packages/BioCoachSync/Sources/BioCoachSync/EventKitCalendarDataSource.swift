#if canImport(EventKit) && !os(watchOS)
    public import BioCoachDomain
    import EventKit
    public import Foundation

    /// Production EventKit adapter. Reads busy windows and writes strictly Bio-Coach-owned events.
    public actor EventKitCalendarDataSource: CalendarDataSourceProtocol, CalendarEventWriterProtocol {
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

        public func fetchLinkedEvent(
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
                guard event.notes == ownershipTag else { return .indeterminate }
                return linkedLookup(event)
            }

            let calendars = eventStore.calendars(for: .event)
            let searchWindow = Self.markerSearchMargin
            let predicate = eventStore.predicateForEvents(
                withStart: planStartDate.addingTimeInterval(-searchWindow),
                end: planEndDate.addingTimeInterval(searchWindow),
                calendars: calendars
            )
            let markerMatches = eventStore.events(matching: predicate).filter { $0.notes == ownershipTag }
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

        public func saveOwnedEvent(
            for plan: PlannedActivityBlock,
            inCalendarId calendarId: String
        ) async throws -> String {
            let status = await permissionStatus()
            guard status == .authorized else { throw CalendarSyncError.permissionDenied }
            guard let target = eventStore.calendar(withIdentifier: calendarId) else {
                throw CalendarSyncError.calendarNotFound
            }
            guard target.allowsContentModifications else { throw CalendarSyncError.calendarReadOnly }
            let existingPredicate = eventStore.predicateForEvents(
                withStart: plan.startDate.addingTimeInterval(-86400),
                end: plan.endDate.addingTimeInterval(86400),
                calendars: [target]
            )
            if
                let existing = eventStore.events(matching: existingPredicate)
                    .filter({ $0.notes == plan.ownershipTag })
                    .min(by: { ($0.eventIdentifier ?? "") < ($1.eventIdentifier ?? "") }),
                let identifier = existing.eventIdentifier
            {
                return identifier
            }
            let event = EKEvent(eventStore: eventStore)
            event.calendar = target
            event.title = plan.calendarEventTitle
            event.startDate = plan.startDate
            event.endDate = plan.endDate
            event.notes = plan.ownershipTag
            do {
                try eventStore.save(event, span: .thisEvent)
            } catch {
                eventStore.reset()
                throw CalendarSyncError.eventWriteFailed(error.localizedDescription)
            }
            guard let identifier = event.eventIdentifier else {
                throw CalendarSyncError.eventWriteFailed("Missing EventKit identifier after save.")
            }
            return identifier
        }

        public func updateOwnedEvent(for plan: PlannedActivityBlock) async throws {
            let status = await permissionStatus()
            guard status == .authorized else { throw CalendarSyncError.permissionDenied }
            guard
                let eventId = plan.calendarEventId,
                let event = eventStore.event(withIdentifier: eventId),
                event.notes == plan.ownershipTag
            else {
                throw CalendarSyncError.unownedEvent
            }
            event.title = plan.calendarEventTitle
            event.startDate = plan.startDate
            event.endDate = plan.endDate
            do {
                try eventStore.save(event, span: .thisEvent)
            } catch {
                eventStore.reset()
                throw CalendarSyncError.eventWriteFailed(error.localizedDescription)
            }
        }

        public func deleteOwnedEvent(eventId: String, planId: UUID) async throws {
            let status = await permissionStatus()
            guard status == .authorized else { throw CalendarSyncError.permissionDenied }
            let expectedTag = "\(PlannedActivityBlock.bioCoachOwnershipPrefix)\(planId.uuidString)"
            guard
                let event = eventStore.event(withIdentifier: eventId),
                event.notes == expectedTag
            else {
                throw CalendarSyncError.unownedEvent
            }
            do {
                try eventStore.remove(event, span: .thisEvent)
            } catch {
                eventStore.reset()
                throw CalendarSyncError.eventWriteFailed(error.localizedDescription)
            }
        }
    }
#endif
