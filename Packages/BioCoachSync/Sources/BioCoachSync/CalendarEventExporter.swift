package import BioCoachDomain
package import Foundation

package protocol CalendarExportEvent: AnyObject {
    var exportID: String? { get }
    var exportCalendarID: String? { get }
    var allowsExportModification: Bool { get }
    var url: URL? { get set }

    func change(title: String?, start: Date, end: Date)
}

package protocol CalendarExportStore {
    associatedtype Event: CalendarExportEvent

    func makeEvent(inWritableCalendar calendarID: String) -> Event?
    func event(withID id: String) -> Event?
    func save(_ event: Event) throws
    func remove(_ event: Event) throws
}

package struct CalendarEventExporter<Store: CalendarExportStore> {
    private let store: Store

    package init(store: Store) {
        self.store = store
    }

    package func create(_ plan: PlannedActivityBlock, calendarID: String) throws -> String {
        guard plan.calendarEventId == nil else { throw CalendarSyncError.alreadyExported }
        guard plan.startDate < plan.endDate else { throw CalendarSyncError.invalidEventDuration }
        guard let event = store.makeEvent(inWritableCalendar: calendarID) else {
            throw CalendarSyncError.calendarNotWritable
        }
        event.url = try marker(for: plan.id)
        event.change(title: title(for: plan.activityKind), start: plan.startDate, end: plan.endDate)
        try store.save(event)
        guard let id = event.exportID, !id.isEmpty else { throw CalendarSyncError.eventIdentifierMissing }
        return id
    }

    private func marker(for id: UUID) throws -> URL {
        guard let url = URL(string: "biocoach://calendar-plan/\(id.uuidString.lowercased())") else {
            throw CalendarSyncError.eventIdentifierMissing
        }
        return url
    }

    private func title(for kind: PlannedActivityKind) -> String {
        switch kind {
        case .gym: "Gym"
        case .walk: "Walk"
        case .minimumViableSession: "Minimum Viable Session"
        }
    }
}
