import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Test("Issue #30 AC-1: Export writes only to a selected writable calendar")
func exportUsesSelectedWritableCalendar() throws {
    let store = FakeCalendarExportStore()
    let exporter = CalendarEventExporter(store: store)
    let start = Date(timeIntervalSince1970: 1_760_000_000)
    let plan = PlannedActivityBlock(
        activityKind: .gym,
        startDate: start,
        endDate: start.addingTimeInterval(3600)
    )

    #expect(throws: CalendarSyncError.calendarNotWritable) {
        _ = try exporter.create(plan, calendarID: "read-only")
    }
    #expect(store.events.isEmpty)

    let id = try exporter.create(plan, calendarID: "planned")
    let event = try #require(store.events[id])
    #expect(event.exportCalendarID == "planned")
    #expect(event.title == "Gym")
    #expect(event.start == start)
    #expect(event.end == start.addingTimeInterval(3600))
    #expect(event.url?.lastPathComponent == plan.id.uuidString.lowercased())
}

private final class FakeCalendarExportStore: CalendarExportStore {
    var events: [String: FakeCalendarExportEvent] = [:]

    func makeEvent(inWritableCalendar calendarID: String) -> FakeCalendarExportEvent? {
        guard calendarID == "planned" else { return nil }
        return FakeCalendarExportEvent(id: UUID().uuidString, calendarID: calendarID)
    }

    func event(withID id: String) -> FakeCalendarExportEvent? {
        events[id]
    }

    func save(_ event: FakeCalendarExportEvent) {
        events[event.id] = event
    }

    func remove(_ event: FakeCalendarExportEvent) {
        events[event.id] = nil
    }
}

private final class FakeCalendarExportEvent: CalendarExportEvent {
    let id: String
    let exportCalendarID: String?
    var allowsExportModification = true
    var url: URL?
    var title: String?
    var start: Date?
    var end: Date?

    init(id: String, calendarID: String) {
        self.id = id
        exportCalendarID = calendarID
    }

    var exportID: String? {
        id
    }

    func change(title: String?, start: Date, end: Date) {
        if let title {
            self.title = title
        }
        self.start = start
        self.end = end
    }
}
