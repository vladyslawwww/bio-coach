import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

@Suite("BioCoachSync Calendar Tests")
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

    @Test("AC-1: Busy window boundaries include overlap only at exact query edges")
    func busyWindowBoundaries() async throws {
        let window = CalendarBusyWindow(
            id: "edge",
            calendarId: "work",
            title: "Edge",
            startDate: day,
            endDate: day.addingTimeInterval(3600)
        )
        let source = InMemoryCalendarDataSource(status: .authorized, busyWindows: [window])
        let atEnd = try await source.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: day.addingTimeInterval(3600),
            endDate: day.addingTimeInterval(7200)
        )
        #expect(atEnd.count == 1)
        let beforeStart = try await source.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: day.addingTimeInterval(-3600),
            endDate: day
        )
        #expect(beforeStart.count == 1)
    }
}

@Test func calendarPermissionRequestDoesNotOverrideDenial() async throws {
    let denied = InMemoryCalendarDataSource(status: .denied)
    let authorized = InMemoryCalendarDataSource(status: .authorized)
    #expect(try await denied.requestAccess() == false)
    #expect(try await authorized.requestAccess() == true)
}
