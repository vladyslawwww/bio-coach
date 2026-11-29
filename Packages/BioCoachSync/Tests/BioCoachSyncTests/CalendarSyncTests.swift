import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

private actor StubEventKitStoreAdapter: EventKitStoreAdapterProtocol {
    private var status: CalendarPermissionStatus
    private let grantOnRequest: Bool
    private let calendars: [CalendarSourceInfo]
    private let events: [EventKitRawEvent]
    private(set) var lastCalendarIds: Set<String>?
    private(set) var lastStartDate: Date?
    private(set) var lastEndDate: Date?
    private(set) var fetchEventsCallCount = 0

    init(
        status: CalendarPermissionStatus,
        grantOnRequest: Bool = true,
        calendars: [CalendarSourceInfo] = [],
        events: [EventKitRawEvent] = []
    ) {
        self.status = status
        self.grantOnRequest = grantOnRequest
        self.calendars = calendars
        self.events = events
    }

    func authorizationStatus() async -> CalendarPermissionStatus {
        status
    }

    func requestFullAccess() async throws -> Bool {
        if status == .notDetermined {
            status = grantOnRequest ? .authorized : .denied
        }
        return status == .authorized
    }

    func fetchCalendars() async -> [CalendarSourceInfo] {
        calendars
    }

    func fetchEvents(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async -> [EventKitRawEvent] {
        fetchEventsCallCount += 1
        lastCalendarIds = calendarIds
        lastStartDate = startDate
        lastEndDate = endDate
        return events.filter { calendarIds.contains($0.calendarId) }
    }
}

@Suite("BioCoachSync Calendar Coordinator & EventKit Seam Tests")
struct CalendarSyncTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)
    private let planner = CalendarSlotPlanner()

    private func utcTime(hour: Int, minute: Int = 0) -> Date {
        planner.resolveLocalTime(hour: hour, minute: minute, on: baseDay, timeZoneIdentifier: "UTC")
    }

    private func makeBoundaryEvents() throws -> [CalendarBusyWindow] {
        try [
            CalendarBusyWindow(
                id: "touch-before",
                calendarId: "work",
                startDate: utcTime(hour: 6, minute: 0),
                endDate: utcTime(hour: 6, minute: 45)
            ),
            CalendarBusyWindow(
                id: "buffer-cross-start",
                calendarId: "work",
                startDate: utcTime(hour: 6, minute: 0),
                endDate: utcTime(hour: 6, minute: 55)
            ),
            CalendarBusyWindow(
                id: "buffer-cross-end",
                calendarId: "work",
                startDate: utcTime(hour: 21, minute: 10),
                endDate: utcTime(hour: 22, minute: 0)
            ),
            CalendarBusyWindow(
                id: "touch-after",
                calendarId: "work",
                startDate: utcTime(hour: 21, minute: 15),
                endDate: utcTime(hour: 22, minute: 0)
            ),
        ]
    }

    private func makeTwoCalendarSource() throws -> InMemoryCalendarDataSource {
        let windows = try [
            CalendarBusyWindow(
                id: "work-1",
                calendarId: "work",
                title: "Morning Block",
                startDate: utcTime(hour: 8),
                endDate: utcTime(hour: 10)
            ),
            CalendarBusyWindow(
                id: "personal-1",
                calendarId: "personal",
                title: "Dentist",
                startDate: utcTime(hour: 14),
                endDate: utcTime(hour: 15)
            ),
        ]
        return InMemoryCalendarDataSource(
            status: .notDetermined,
            calendars: [
                CalendarSourceInfo(id: "work", title: "Work"),
                CalendarSourceInfo(id: "personal", title: "Personal"),
            ],
            busyWindows: windows
        )
    }

    @Test("AC-1: Coordinator drives permission grant, picker toggles, and real planner slots")
    func coordinatorDrivesPickerAndRealPlannerOutput() async throws {
        let request = try CalendarPlanRequest(targetDate: baseDay, dayStartHour24: 8.0, dayEndHour24: 18.0)
        let range = planner.fetchRange(for: request)
        let coordinator = try CalendarSyncCoordinator(dataSource: makeTwoCalendarSource())

        let initial = await coordinator.refresh(startDate: range.startDate, endDate: range.endDate)
        #expect(initial.phase == .needsPermission)

        let connected = await coordinator.requestAccessAndLoad(
            startDate: range.startDate,
            endDate: range.endDate
        )
        #expect(connected.phase == .ready)
        #expect(connected.selectedCalendarIds == ["work", "personal"])
        let planBoth = planner.planDay(request: request, busyWindows: connected.busyWindows)
        #expect(planBoth.gymRecommendation.block?.startDate == utcTime(hour: 10, minute: 15))
        #expect(planBoth.walkRecommendation.block?.startDate == utcTime(hour: 11, minute: 15))

        let onlyPersonal = await coordinator.toggleCalendar(
            id: "work",
            startDate: range.startDate,
            endDate: range.endDate
        )
        #expect(onlyPersonal.selectedCalendarIds == ["personal"])
        let planPersonal = planner.planDay(request: request, busyWindows: onlyPersonal.busyWindows)
        #expect(planPersonal.gymRecommendation.block?.startDate == utcTime(hour: 8))
        #expect(planPersonal.walkRecommendation.block?.startDate == utcTime(hour: 9))
    }

    @Test("AC-1: Coordinator handles denied, restricted, empty calendars, error, and retry outcomes")
    func coordinatorHandlesDeniedRestrictedEmptyAndRetry() async {
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)

        let deniedCoord = CalendarSyncCoordinator(
            dataSource: InMemoryCalendarDataSource(status: .notDetermined, grantAccessOnRequest: false)
        )
        #expect(await deniedCoord.requestAccessAndLoad(startDate: start, endDate: end).phase == .denied)

        let restrictedCoord = CalendarSyncCoordinator(
            dataSource: InMemoryCalendarDataSource(status: .restricted)
        )
        #expect(await restrictedCoord.refresh(startDate: start, endDate: end).phase == .restricted)

        let emptyCoord = CalendarSyncCoordinator(
            dataSource: InMemoryCalendarDataSource(status: .authorized, calendars: [])
        )
        #expect(await emptyCoord.refresh(startDate: start, endDate: end).phase == .emptyCalendars)

        let flakyCoord = CalendarSyncCoordinator(
            dataSource: InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "work", title: "Work")],
                remainingFailures: 1
            )
        )
        let failed = await flakyCoord.refresh(startDate: start, endDate: end)
        guard case .error = failed.phase else {
            Issue.record("Expected .error phase on first fetch but got \(failed.phase)")
            return
        }
        let recovered = await flakyCoord.retry(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.availableCalendars.map(\.id) == ["work"])

        // Retry while permission is notDetermined triggers requestAccessAndLoad.
        let undeterminedCoord = CalendarSyncCoordinator(
            dataSource: InMemoryCalendarDataSource(
                status: .notDetermined,
                calendars: [CalendarSourceInfo(id: "work", title: "Work")]
            )
        )
        let retriedAccess = await undeterminedCoord.retry(startDate: start, endDate: end)
        #expect(retriedAccess.phase == .ready)
    }

    @Test("AC-1/AC-3: EventKit seam enforces empty vs non-empty selections")
    func eventKitAdapterHandlesEmptyAndNonEmptySelection() async throws {
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        let meeting = try CalendarBusyWindow(
            id: "ek-1",
            calendarId: "work",
            title: "Sync",
            startDate: utcTime(hour: 10),
            endDate: utcTime(hour: 11)
        )
        let raw = EventKitRawEvent(
            id: meeting.id,
            calendarId: meeting.calendarId,
            title: meeting.title,
            startDate: meeting.startDate,
            endDate: meeting.endDate
        )
        let store = StubEventKitStoreAdapter(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            events: [raw]
        )
        let adapter = EventKitCalendarDataSource(store: store)
        #expect(try await adapter.fetchCalendars().map(\.id) == ["work"])

        #expect(try await adapter.fetchBusyWindows(calendarIds: [], startDate: start, endDate: end).isEmpty)
        #expect(await store.fetchEventsCallCount == 0)

        let unknown = try await adapter.fetchBusyWindows(
            calendarIds: ["nonexistent"],
            startDate: start,
            endDate: end
        )
        #expect(unknown.isEmpty)
        #expect(await store.fetchEventsCallCount == 0)

        let matched = try await adapter.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: start,
            endDate: end
        )
        #expect(matched == [meeting])
        #expect(await store.fetchEventsCallCount == 1)
        #expect(await store.lastCalendarIds == Set(["work"]))
        #expect(await store.lastStartDate == start)
        #expect(await store.lastEndDate == end)
    }

    @Test("AC-1/AC-3: EventKit adapter and InMemory fake agree on boundary and cross-buffer semantics")
    func eventKitAdapterAndInMemoryFakeAgreeOnBoundarySemantics() async throws {
        let request = try CalendarPlanRequest(
            targetDate: baseDay,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 7.0,
            dayEndHour24: 21.0,
            preferredGymDurationMinutes: 60,
            bufferMinutes: 15
        )
        let fetchRange = planner.fetchRange(for: request)
        let events = try makeBoundaryEvents()
        let calendars = [CalendarSourceInfo(id: "work", title: "Work")]

        let fake = InMemoryCalendarDataSource(status: .authorized, calendars: calendars, busyWindows: events)
        let rawEvents = events.map { window in
            EventKitRawEvent(
                id: window.id,
                calendarId: window.calendarId,
                title: window.title,
                startDate: window.startDate,
                endDate: window.endDate,
                isAllDay: window.isAllDay
            )
        }
        let adapter = EventKitCalendarDataSource(
            store: StubEventKitStoreAdapter(status: .authorized, calendars: calendars, events: rawEvents)
        )

        let fakeWindows = try await fake.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: fetchRange.startDate,
            endDate: fetchRange.endDate
        )
        let adapterWindows = try await adapter.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: fetchRange.startDate,
            endDate: fetchRange.endDate
        )

        #expect(fakeWindows == adapterWindows)
        #expect(Set(adapterWindows.map(\.id)) == ["buffer-cross-start", "buffer-cross-end"])

        let gym = planner.recommendGymSlot(request: request, busyWindows: adapterWindows)
        #expect(gym.block?.startDate == utcTime(hour: 7, minute: 10))
        #expect(gym.block?.endDate == utcTime(hour: 8, minute: 10))
    }

    @Test("AC-1/AC-3: Point events match at startDate and empty query ranges return empty")
    func pointEventsAndEmptyQueryRangeSemantics() async throws {
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        let calendars = [CalendarSourceInfo(id: "work", title: "Work")]
        let pointEvent = try CalendarBusyWindow(
            id: "pt-start",
            calendarId: "work",
            startDate: start,
            endDate: start
        )
        let fake = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: calendars,
            busyWindows: [pointEvent]
        )
        #expect(
            try await fake.fetchBusyWindows(
                calendarIds: ["work"],
                startDate: start,
                endDate: start
            ).isEmpty
        )
        #expect(
            try await fake.fetchBusyWindows(
                calendarIds: ["work"],
                startDate: start,
                endDate: end
            ) == [pointEvent]
        )
    }
}
