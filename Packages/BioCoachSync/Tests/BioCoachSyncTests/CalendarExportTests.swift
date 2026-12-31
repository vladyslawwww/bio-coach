import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Suite("Target Calendar Export & Ownership Protection (#30)")
struct CalendarExportTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("AC-1: Exports Spindle-owned event to a writable target calendar and rejects read-only calendars")
    func exportsToWritableAndRejectsReadOnly() async throws {
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [
                CalendarSourceInfo(id: "work-ro", title: "Work", allowsContentModifications: false),
                CalendarSourceInfo(
                    id: "gym-rw",
                    title: "Spindle Training",
                    allowsContentModifications: true
                ),
            ]
        )
        let plan = PlannedActivityBlock(
            id: UUID(),
            activityKind: .gym,
            startDate: day,
            endDate: day.addingTimeInterval(3600)
        )

        await #expect(throws: CalendarSyncError.calendarReadOnly) {
            _ = try await source.saveOwnedEvent(for: plan, inCalendarId: "work-ro")
        }
        await #expect(throws: CalendarSyncError.calendarNotFound) {
            _ = try await source.saveOwnedEvent(for: plan, inCalendarId: "missing")
        }

        let eventId = try await source.saveOwnedEvent(for: plan, inCalendarId: "gym-rw")
        #expect(await source.ownedEventCount() == 1)
        let notes = await source.eventNotes(for: eventId)
        #expect(notes == plan.ownershipTag)
    }

    @Test("AC-2: Reschedules, converts to 15-min MVS, and deletes app-owned calendar events")
    func reschedulesConvertsToMVSAndDeletesOwnedEvent() async throws {
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(
                id: "personal",
                title: "Personal",
                allowsContentModifications: true
            )]
        )
        let planId = UUID()
        let base = PlannedActivityBlock(
            id: planId,
            activityKind: .gym,
            startDate: day.addingTimeInterval(3600),
            endDate: day.addingTimeInterval(7200)
        )
        let eventId = try await source.saveOwnedEvent(for: base, inCalendarId: "personal")
        let linked = base.withCalendarLink(eventId: eventId, calendarId: "personal")

        let mvs = linked.convertedToMVS()
        try await source.updateOwnedEvent(for: mvs)
        let mvsWindow = await source.eventWindow(for: eventId)
        #expect(mvsWindow?.durationMinutes == 15)
        #expect(mvsWindow?.title == "Spindle: 15-minute session")

        let moved = mvs.rescheduled(by: 1800)
        try await source.updateOwnedEvent(for: moved)
        let movedWindow = await source.eventWindow(for: eventId)
        #expect(movedWindow?.startDate == mvs.startDate.addingTimeInterval(1800))

        try await source.deleteOwnedEvent(eventId: eventId, planId: planId)
        #expect(await source.ownedEventCount() == 0)
    }

    @Test("An owned event moves only to a configured calendar")
    func movesOwnedEventToConfiguredCalendar() async throws {
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [
                CalendarSourceInfo(id: "gym", title: "Gym", allowsContentModifications: true),
                CalendarSourceInfo(id: "personal", title: "Personal", allowsContentModifications: true),
            ]
        )
        let plan = PlannedActivityBlock(
            id: UUID(),
            activityKind: .gym,
            startDate: day,
            endDate: day.addingTimeInterval(3600)
        )
        let originalEventId = try await source.saveOwnedEvent(for: plan, inCalendarId: "gym")
        await source.setCalendars([
            CalendarSourceInfo(id: "personal", title: "Personal", allowsContentModifications: true),
        ])

        let movedEventId = await source.moveOwnedEventToCalendarExternally(
            eventId: originalEventId,
            calendarId: "personal"
        )

        let unconfiguredEventId = await source.moveOwnedEventToCalendarExternally(
            eventId: originalEventId,
            calendarId: "missing"
        )
        #expect(movedEventId == "biocoach-ev-2")
        #expect(unconfiguredEventId == nil)
        #expect(await source.eventNotes(for: movedEventId ?? "") == plan.ownershipTag)
    }

    @Test("AC-2: Rejects modifying or deleting unrelated calendar events and preserves them intact")
    func protectsUnrelatedCalendarEventsFromMutation() async throws {
        let unrelated = CalendarBusyWindow(
            id: "work-standup",
            calendarId: "work",
            title: "Standup",
            startDate: day,
            endDate: day.addingTimeInterval(1800)
        )
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work", allowsContentModifications: true)],
            busyWindows: [unrelated]
        )
        let foreignPlan = PlannedActivityBlock(
            id: UUID(),
            activityKind: .gym,
            startDate: day,
            endDate: day.addingTimeInterval(1800),
            calendarEventId: "work-standup",
            targetCalendarId: "work"
        )
        await #expect(throws: CalendarSyncError.unownedEvent) {
            try await source.updateOwnedEvent(for: foreignPlan)
        }
        await #expect(throws: CalendarSyncError.unownedEvent) {
            try await source.deleteOwnedEvent(eventId: "work-standup", planId: foreignPlan.id)
        }
        let remainingBusy = try await source.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: day.addingTimeInterval(-60),
            endDate: day.addingTimeInterval(3600)
        )
        #expect(remainingBusy == [unrelated])
    }
}
