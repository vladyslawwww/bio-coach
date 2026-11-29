import BioCoachAnalytics
import BioCoachDomain
import BioCoachSync
import Foundation
import Testing

private actor RawEventKitStoreStub: EventKitStoreAdapterProtocol {
    private let calendars: [CalendarSourceInfo]
    private let events: [EventKitRawEvent]

    init(calendars: [CalendarSourceInfo], events: [EventKitRawEvent]) {
        self.calendars = calendars
        self.events = events
    }

    func authorizationStatus() async -> CalendarPermissionStatus {
        .authorized
    }

    func requestFullAccess() async throws -> Bool {
        true
    }

    func fetchCalendars() async -> [CalendarSourceInfo] {
        calendars
    }

    func fetchEvents(
        calendarIds: Set<String>,
        startDate _: Date,
        endDate _: Date
    ) async -> [EventKitRawEvent] {
        events.filter { calendarIds.contains($0.calendarId) }
    }
}

private actor SuspendingCalendarDataSource: CalendarDataSourceProtocol {
    private let calendars: [CalendarSourceInfo]
    private let busyWindows: [CalendarBusyWindow]
    private var holdSelection: Set<String>?
    private var heldReturnSelection: Set<String> = []
    private var heldFetchContinuation: CheckedContinuation<[CalendarBusyWindow], Never>?
    private var heldReachedContinuation: CheckedContinuation<Bool, Never>?
    private var didReachHeldFetch = false
    private var didCancelWaiter = false

    init(calendars: [CalendarSourceInfo], busyWindows: [CalendarBusyWindow]) {
        self.calendars = calendars
        self.busyWindows = busyWindows
    }

    func armHold(for selection: Set<String>) {
        holdSelection = selection
        heldReturnSelection = selection
        didReachHeldFetch = false
        didCancelWaiter = false
    }

    func waitUntilHeldFetchStarts() async -> Bool {
        if didReachHeldFetch {
            return true
        }
        if didCancelWaiter {
            return false
        }
        return await withCheckedContinuation { continuation in
            heldReachedContinuation = continuation
        }
    }

    func cancelWaiterIfNotHeld() {
        guard !didReachHeldFetch else { return }
        didCancelWaiter = true
        heldReachedContinuation?.resume(returning: false)
        heldReachedContinuation = nil
    }

    func releaseHeldFetch() {
        let continuation = heldFetchContinuation
        heldFetchContinuation = nil
        let target = heldReturnSelection
        let result = busyWindows.filter { target.contains($0.calendarId) }
        continuation?.resume(returning: result)
    }

    func permissionStatus() async -> CalendarPermissionStatus {
        .authorized
    }

    func requestAccess() async throws -> Bool {
        true
    }

    func fetchCalendars() async throws -> [CalendarSourceInfo] {
        calendars
    }

    func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow] {
        if holdSelection == calendarIds {
            holdSelection = nil
            return await withCheckedContinuation { continuation in
                heldFetchContinuation = continuation
                didReachHeldFetch = true
                heldReachedContinuation?.resume(returning: true)
                heldReachedContinuation = nil
            }
        }
        return busyWindows.filter { window in
            CalendarEventQueryMatcher.matches(
                window: window,
                calendarIds: calendarIds,
                startDate: startDate,
                endDate: endDate
            )
        }
    }
}

@Suite("BioCoachSync Calendar Concurrency & Availability Regressions")
struct CalendarSyncRegressionTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)
    private let planner = CalendarSlotPlanner()

    private func utcTime(hour: Int, minute: Int = 0) -> Date {
        planner.resolveLocalTime(hour: hour, minute: minute, on: baseDay, timeZoneIdentifier: "UTC")
    }

    private func makeRawEvent(
        id: String,
        startHour: Int,
        endHour: Int,
        isAllDay: Bool = false,
        availability: EventKitAvailability = .busy,
        status: EventKitEventStatus = .confirmed
    ) -> EventKitRawEvent {
        EventKitRawEvent(
            id: id,
            calendarId: "work",
            title: id,
            startDate: utcTime(hour: startHour),
            endDate: utcTime(hour: endHour),
            isAllDay: isAllDay,
            availability: availability,
            status: status
        )
    }

    @Test("AC-1: Overlapping picker toggles preserve synchronous intent and discard stale responses")
    func concurrentPickerTogglesPreserveLatestSelectionAndBusyWindows() async throws {
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        let source = try SuspendingCalendarDataSource(
            calendars: [
                CalendarSourceInfo(id: "work", title: "Work"),
                CalendarSourceInfo(id: "personal", title: "Personal"),
            ],
            busyWindows: [
                CalendarBusyWindow(
                    id: "work-busy",
                    calendarId: "work",
                    startDate: utcTime(hour: 9),
                    endDate: utcTime(hour: 10)
                ),
                CalendarBusyWindow(
                    id: "personal-busy",
                    calendarId: "personal",
                    startDate: utcTime(hour: 14),
                    endDate: utcTime(hour: 15)
                ),
            ]
        )
        let coordinator = CalendarSyncCoordinator(dataSource: source)
        let initial = await coordinator.refresh(startDate: start, endDate: end)
        #expect(initial.selectedCalendarIds == ["work", "personal"])

        await source.armHold(for: ["personal"])
        let firstToggleTask = Task {
            let result = await coordinator.toggleCalendar(id: "work", startDate: start, endDate: end)
            await source.cancelWaiterIfNotHeld()
            return result
        }
        let didSuspend = await source.waitUntilHeldFetchStarts()
        #expect(didSuspend)

        let secondResult = await coordinator.toggleCalendar(id: "personal", startDate: start, endDate: end)
        #expect(secondResult.selectedCalendarIds.isEmpty)
        #expect(secondResult.busyWindows.isEmpty)

        await source.releaseHeldFetch()
        let firstResult = await firstToggleTask.value
        #expect(firstResult.selectedCalendarIds.isEmpty)
        #expect(firstResult.busyWindows.isEmpty)

        let settled = await coordinator.currentState()
        #expect(settled.selectedCalendarIds.isEmpty)
        #expect(settled.busyWindows.isEmpty)
    }

    @Test("AC-1: Permission recovery preserves custom selection on access-request path")
    func permissionRecoveryPreservesCustomSelection() async throws {
        let (source, coordinator) = try await makeCoordinatorWithCustomSelection()
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        await source.setStatus(.denied)
        let denied = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(denied.phase == .denied)
        #expect(denied.availableCalendars.map(\.id) == ["work", "personal"])
        #expect(denied.selectedCalendarIds == Set(["work"]))
        #expect(denied.busyWindows.isEmpty)

        await source.setStatus(.authorized)
        let recovered = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.selectedCalendarIds == Set(["work"]))
        #expect(recovered.busyWindows.map(\.id) == ["work-busy"])
    }

    @Test("AC-1: Refresh preserves custom selection while permission is denied")
    func refreshPreservesCustomSelectionWhenDenied() async throws {
        let (source, coordinator) = try await makeCoordinatorWithCustomSelection()
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)

        await source.setStatus(.denied)
        let denied = await coordinator.refresh(startDate: start, endDate: end)
        #expect(denied.phase == .denied)
        #expect(denied.availableCalendars.map(\.id) == ["work", "personal"])
        #expect(denied.selectedCalendarIds == Set(["work"]))
        #expect(denied.busyWindows.isEmpty)

        await source.setStatus(.authorized)
        let recovered = await coordinator.refresh(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.selectedCalendarIds == Set(["work"]))
    }

    @Test("AC-1: Refresh recovery retains intentionally-empty selection")
    func refreshPreservesEmptySelectionWhenDenied() async throws {
        let (source, coordinator) = try await makeCoordinatorWithCustomSelection()
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        _ = await coordinator.setSelectedCalendars([], startDate: start, endDate: end)

        await source.setStatus(.denied)
        let denied = await coordinator.refresh(startDate: start, endDate: end)
        #expect(denied.phase == .denied)
        #expect(denied.availableCalendars.map(\.id) == ["work", "personal"])
        #expect(denied.selectedCalendarIds.isEmpty)
        #expect(denied.busyWindows.isEmpty)

        await source.setStatus(.authorized)
        let recovered = await coordinator.refresh(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.selectedCalendarIds.isEmpty)
        #expect(recovered.busyWindows.isEmpty)
    }

    @Test("AC-1: Permission recovery retains intentional-empty selection")
    func permissionRecoveryPreservesEmptySelection() async throws {
        let (source, coordinator) = try await makeCoordinatorWithCustomSelection()
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        _ = await coordinator.setSelectedCalendars([], startDate: start, endDate: end)
        await source.setStatus(.denied)
        let denied = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(denied.phase == .denied)
        #expect(denied.selectedCalendarIds.isEmpty)
        #expect(denied.busyWindows.isEmpty)

        await source.setStatus(.authorized)
        let recovered = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.selectedCalendarIds.isEmpty)
    }

    @Test("AC-1: Empty calendar responses retain the prior selection intent")
    func emptyCalendarResponsePreservesSelection() async throws {
        let (source, coordinator) = try await makeCoordinatorWithCustomSelection()
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        await source.setCalendars([])
        let noCalendars = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(noCalendars.phase == .emptyCalendars)
        #expect(noCalendars.availableCalendars.map(\.id) == ["work", "personal"])
        #expect(noCalendars.selectedCalendarIds == Set(["work"]))
        #expect(noCalendars.busyWindows.isEmpty)

        await source.setCalendars([
            CalendarSourceInfo(id: "work", title: "Work"),
            CalendarSourceInfo(id: "personal", title: "Personal"),
        ])
        let recovered = await coordinator.requestAccessAndLoad(startDate: start, endDate: end)
        #expect(recovered.phase == .ready)
        #expect(recovered.selectedCalendarIds == Set(["work"]))
    }

    private func makeCoordinatorWithCustomSelection() async throws -> (
        InMemoryCalendarDataSource,
        CalendarSyncCoordinator
    ) {
        let workBusy = try CalendarBusyWindow(
            id: "work-busy",
            calendarId: "work",
            startDate: utcTime(hour: 9),
            endDate: utcTime(hour: 10)
        )
        let source = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [
                CalendarSourceInfo(id: "work", title: "Work"),
                CalendarSourceInfo(id: "personal", title: "Personal"),
            ],
            busyWindows: [workBusy]
        )
        let start = utcTime(hour: 7)
        let end = utcTime(hour: 21)
        let coordinator = CalendarSyncCoordinator(dataSource: source)

        _ = await coordinator.refresh(startDate: start, endDate: end)
        _ = await coordinator.toggleCalendar(id: "personal", startDate: start, endDate: end)
        #expect(await coordinator.currentState().selectedCalendarIds == Set(["work"]))
        return (source, coordinator)
    }

    @Test("AC-1/AC-3: EventKit production mapping filters free and canceled events and retains others")
    func eventKitProductionMappingFiltersFreeAndCanceledEvents() async throws {
        let rawEvents = [
            makeRawEvent(id: "free-all-day", startHour: 0, endHour: 24, isAllDay: true, availability: .free),
            makeRawEvent(id: "canceled-busy", startHour: 9, endHour: 10, status: .canceled),
            makeRawEvent(id: "real-busy", startHour: 10, endHour: 11, availability: .busy),
            makeRawEvent(
                id: "tentative",
                startHour: 12,
                endHour: 13,
                availability: .tentative,
                status: .tentative
            ),
            makeRawEvent(id: "unavailable", startHour: 14, endHour: 15, availability: .unavailable),
            makeRawEvent(
                id: "not-supported",
                startHour: 16,
                endHour: 17,
                availability: .notSupported,
                status: .none
            ),
            makeRawEvent(id: "out-of-range", startHour: 22, endHour: 23),
            makeRawEvent(id: "reversed", startHour: 18, endHour: 17),
        ]

        let adapter = EventKitCalendarDataSource(
            store: RawEventKitStoreStub(
                calendars: [CalendarSourceInfo(id: "work", title: "Work")],
                events: rawEvents
            )
        )
        let windows = try await adapter.fetchBusyWindows(
            calendarIds: ["work"],
            startDate: utcTime(hour: 7),
            endDate: utcTime(hour: 21)
        )
        #expect(Set(windows.map(\.id)) == ["real-busy", "tentative", "unavailable", "not-supported"])
    }
}
