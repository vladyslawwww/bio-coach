import Foundation
import SpindleDomain
import SpindleSync
import Testing

@Suite("SpindleSync Calendar Tests")
struct CalendarSyncTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("AC-1: InMemoryCalendarDataSource handles permission flow from notDetermined to authorized")
    func handlesPermissionFlow() async throws {
        let source = InMemoryCalendarDataSource(status: .notDetermined)
        let initialStatus = await source.permissionStatus()
        #expect(initialStatus == .notDetermined)

        let granted = try await source.requestAccess()
        #expect(granted)

        let finalStatus = await source.permissionStatus()
        #expect(finalStatus == .authorized)
    }

    @Test("AC-1: Calendar fetch throws permissionDenied when unauthorized")
    func rejectsFetchWhenDenied() async {
        let source = InMemoryCalendarDataSource(status: .denied)

        await #expect(throws: CalendarSyncError.permissionDenied) {
            _ = try await source.fetchCalendars()
        }

        await #expect(throws: CalendarSyncError.permissionDenied) {
            _ = try await source.fetchBusyWindows(
                calendarIds: ["cal-1"],
                startDate: day,
                endDate: day.addingTimeInterval(3600)
            )
        }
    }

    @Test("AC-1: Multi-calendar selection filters busy windows accurately")
    func filtersBusyWindowsBySelectedCalendars() async throws {
        let window1 = CalendarBusyWindow(
            id: "w1",
            calendarId: "work",
            title: "Work Meeting",
            startDate: day,
            endDate: day.addingTimeInterval(1800)
        )
        let window2 = CalendarBusyWindow(
            id: "w2",
            calendarId: "personal",
            title: "Dentist",
            startDate: day.addingTimeInterval(3600),
            endDate: day.addingTimeInterval(5400)
        )
        let window3 = CalendarBusyWindow(
            id: "w3",
            calendarId: "sports",
            title: "Soccer",
            startDate: day.addingTimeInterval(7200),
            endDate: day.addingTimeInterval(9000)
        )

        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [
                CalendarSourceInfo(id: "work", title: "Work"),
                CalendarSourceInfo(id: "personal", title: "Personal"),
                CalendarSourceInfo(id: "sports", title: "Sports"),
            ],
            busyWindows: [window1, window2, window3]
        )

        // Select only work and personal
        let fetched = try await source.fetchBusyWindows(
            calendarIds: ["work", "personal"],
            startDate: day.addingTimeInterval(-100),
            endDate: day.addingTimeInterval(10000)
        )

        #expect(fetched.count == 2)
        let fetchedIds = Set(fetched.map(\.id))
        #expect(fetchedIds.contains("w1"))
        #expect(fetchedIds.contains("w2"))
        #expect(!fetchedIds.contains("w3"))
    }

    @Test("Busy window starting at the exact query end boundary is included")
    func includesBusyWindowAtExactEndBoundary() async throws {
        let edgeWindow = CalendarBusyWindow(
            id: "edge",
            calendarId: "work",
            startDate: day.addingTimeInterval(3600),
            endDate: day.addingTimeInterval(7200)
        )
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            busyWindows: [edgeWindow]
        )
        let boundary = try await source.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: day,
            endDate: edgeWindow.startDate
        )
        #expect(boundary.map(\.id) == ["edge"])
        let touchingStart = try await source.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: edgeWindow.endDate,
            endDate: edgeWindow.endDate.addingTimeInterval(3600)
        )
        #expect(touchingStart.map(\.id) == ["edge"])
    }

    @Test("An event with a changed ID can be recovered at the end of the ownership search window")
    func recoversLinkedEventAtSearchBoundary() async throws {
        let plannedEnd = day.addingTimeInterval(3600)
        let movedStart = plannedEnd.addingTimeInterval(30 * 24 * 60 * 60)
        let plan = PlannedActivityBlock(
            activityKind: .gym,
            startDate: movedStart,
            endDate: movedStart.addingTimeInterval(3600),
            calendarEventId: "current-id",
            targetCalendarId: "work"
        )
        let source = InMemoryCalendarDataSource(
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            ownedPlans: [plan]
        )

        let lookup = try await source.fetchLinkedEvent(
            eventId: "old-id",
            calendarId: "work",
            planID: plan.id,
            planStartDate: day,
            planEndDate: plannedEnd
        )

        let event = try #require(await source.eventWindow(for: "current-id"))
        #expect(lookup == .located(event, eventId: "current-id", calendarId: "work"))
    }

    @Test("An event that is gone is told apart from a calendar that is gone")
    func missingEvent() async throws {
        let source = InMemoryCalendarDataSource(calendars: [CalendarSourceInfo(id: "work", title: "Work")])
        for (calendarId, expected) in [
            ("work", CalendarLinkedEventLookup.deleted), ("home", .calendarUnavailable),
        ] {
            let lookup = try await source.fetchLinkedEvent(
                eventId: "gone",
                calendarId: calendarId,
                planID: UUID(),
                planStartDate: day,
                planEndDate: day + 3600
            )
            #expect(lookup == expected)
        }
    }

    @Test("AC-1: Error propagation throws expected CalendarSyncError")
    func propagatesErrorsProperly() async {
        let source = InMemoryCalendarDataSource(status: .authorized, shouldThrowError: true)

        await #expect(throws: CalendarSyncError.calendarFetchFailed("Simulated calendar fetch failure")) {
            _ = try await source.fetchCalendars()
        }

        await #expect(throws: CalendarSyncError.eventFetchFailed("Simulated event fetch failure")) {
            _ = try await source.fetchBusyWindows(
                calendarIds: ["cal-1"],
                startDate: day,
                endDate: day.addingTimeInterval(3600)
            )
        }

        await #expect(throws: CalendarSyncError.accessRequestFailed("Simulated access failure")) {
            _ = try await source.requestAccess()
        }
    }
}

@Test func calendarPermissionRequestDoesNotOverrideDenial() async throws {
    let denied = InMemoryCalendarDataSource(status: .denied)
    let authorized = InMemoryCalendarDataSource(status: .authorized)
    #expect(try await denied.requestAccess() == false)
    #expect(try await authorized.requestAccess() == true)
}
