#if canImport(EventKit) && !os(watchOS)
    public import BioCoachDomain
    import EventKit
    public import Foundation

    /// Production EventKit adapter. Reads busy windows and writes strictly Bio-Coach-owned events.
    public actor EventKitCalendarDataSource: CalendarDataSourceProtocol, CalendarEventWriterProtocol {
        let eventStore: EKEventStore

        public init() {
            eventStore = EKEventStore()
        }

        init(eventStore: EKEventStore) {
            self.eventStore = eventStore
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
