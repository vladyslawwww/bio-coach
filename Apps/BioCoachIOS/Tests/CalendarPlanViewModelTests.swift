import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: CalendarPlanViewModel is app-internal; test rollover, permission recovery, and MVS binding.
@testable import BioCoachIOS

private final class MutableClock: @unchecked Sendable {
    // SAFETY: Tests advance `currentDate` and `currentTimeZone` sequentially on `@MainActor`.
    private var currentDate: Date
    private var currentTimeZone: TimeZone

    init(date: Date, timeZone: TimeZone = .gmt) {
        currentDate = date
        currentTimeZone = timeZone
    }

    func now() -> Date {
        currentDate
    }

    func timeZone() -> TimeZone {
        currentTimeZone
    }

    func set(date: Date, timeZone: TimeZone? = nil) {
        currentDate = date
        if let timeZone {
            currentTimeZone = timeZone
        }
    }
}

private actor SuspendingCalendarDataSource: CalendarDataSourceProtocol {
    private let calendars: [CalendarSourceInfo]
    private let busyWindows: [CalendarBusyWindow]
    private var heldSelection: Set<String>?
    private var heldResultSelection: Set<String> = []
    private var continuation: CheckedContinuation<[CalendarBusyWindow], Never>?
    private var reachedContinuation: CheckedContinuation<Bool, Never>?
    private var didReachFetch = false

    init(calendars: [CalendarSourceInfo], busyWindows: [CalendarBusyWindow]) {
        self.calendars = calendars
        self.busyWindows = busyWindows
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

    func armHold(for selection: Set<String>) {
        heldSelection = selection
        heldResultSelection = selection
        didReachFetch = false
    }

    func waitUntilHeldFetchStarts() async -> Bool {
        if didReachFetch {
            return true
        }
        return await withCheckedContinuation { continuation in
            reachedContinuation = continuation
        }
    }

    func releaseHeldFetch() {
        continuation?.resume(returning: busyWindows.filter { heldResultSelection.contains($0.calendarId) })
        continuation = nil
    }

    func fetchBusyWindows(
        calendarIds: Set<String>,
        startDate: Date,
        endDate: Date
    ) async throws -> [CalendarBusyWindow] {
        if heldSelection == calendarIds {
            heldSelection = nil
            return await withCheckedContinuation { continuation in
                self.continuation = continuation
                didReachFetch = true
                reachedContinuation?.resume(returning: true)
                reachedContinuation = nil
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

@Suite("BioCoachIOS CalendarPlanViewModel Behavioral Regressions")
@MainActor
struct CalendarPlanViewModelTests {
    private let dayOne = Date(timeIntervalSince1970: 1_760_000_000)
    private let dayTwo = Date(timeIntervalSince1970: 1_760_086_400)

    private func utcTime(on day: Date, hour: Int, minute: Int = 0) -> Date {
        CalendarSlotPlanner().resolveLocalTime(hour: hour, minute: minute, on: day, timeZoneIdentifier: "UTC")
    }

    @Test("AC-1: Day rollover rebuilds request and recomputes recommendations on tab entry and foreground")
    func dayRolloverRebuildsRequestForNewLocalDay() async throws {
        let clock = MutableClock(date: dayOne, timeZone: .gmt)
        let dayTwoMeeting = try CalendarBusyWindow(
            id: "day2-morning",
            calendarId: "work",
            title: "All-Hands",
            startDate: utcTime(on: dayTwo, hour: 7),
            endDate: utcTime(on: dayTwo, hour: 10)
        )
        let dataSource = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            busyWindows: [dayTwoMeeting]
        )
        let viewModel = CalendarPlanViewModel(
            dataSource: dataSource,
            repository: InMemoryPlannedActivityRepository(),
            requestTemplate: CalendarPlanRequest.utcDefault(on: dayOne),
            now: { clock.now() },
            timeZoneProvider: { clock.timeZone() }
        )

        await viewModel.refreshForTabEntry()
        #expect(viewModel.baseRequest.targetDate == dayOne)
        #expect(viewModel.dayPlan?.gymRecommendation.block?.startDate == dayOne)

        // Advance overnight to dayTwo and change time zone without recreating the view model.
        let warsaw = try #require(TimeZone(identifier: "Europe/Warsaw"))
        clock.set(date: dayTwo, timeZone: warsaw)
        await viewModel.refreshOnForeground()
        #expect(viewModel.baseRequest.targetDate == dayTwo)
        #expect(viewModel.baseRequest.timeZoneIdentifier == "Europe/Warsaw")

        clock.set(date: dayTwo, timeZone: .gmt)
        await viewModel.refreshForTabEntry()
        #expect(viewModel.baseRequest.targetDate == dayTwo)
        #expect(viewModel.dayPlan?.gymRecommendation.block?.startDate == utcTime(
            on: dayTwo,
            hour: 10,
            minute: 15
        ))
    }

    @Test("AC-1: Permission recovery from denied to authorized refreshes into ready slots")
    func permissionRecoveryFromDeniedTransitionsToReadySlots() async {
        let dataSource = InMemoryCalendarDataSource(
            status: .denied,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            busyWindows: []
        )
        let viewModel = CalendarPlanViewModel(
            dataSource: dataSource,
            repository: InMemoryPlannedActivityRepository(),
            requestTemplate: CalendarPlanRequest.utcDefault(on: dayOne),
            now: { dayOne },
            timeZoneProvider: { .gmt }
        )

        await viewModel.refreshForTabEntry()
        #expect(viewModel.syncState.phase == .denied)

        // User grants calendar access in iOS Settings and returns to the app / taps Refresh.
        await dataSource.setStatus(.authorized)
        await viewModel.refreshOnForeground()
        #expect(viewModel.syncState.phase == .ready)
        #expect(viewModel.syncState.availableCalendars.map(\.id) == ["work"])
        #expect(viewModel.dayPlan?.gymRecommendation.isRecommended == true)
    }

    @Test("AC-1: EventKit store change stream triggers live reload with updated busy windows")
    func storeChangeNotificationTriggersReload() async throws {
        let planner = CalendarSlotPlanner()
        let dataSource = InMemoryCalendarDataSource(
            status: .authorized,
            calendars: [CalendarSourceInfo(id: "work", title: "Work")],
            busyWindows: []
        )
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let viewModel = CalendarPlanViewModel(
            dataSource: dataSource,
            repository: InMemoryPlannedActivityRepository(),
            planner: planner,
            requestTemplate: CalendarPlanRequest.utcDefault(on: dayOne),
            now: { dayOne },
            timeZoneProvider: { .gmt },
            storeChanges: { stream }
        )

        await viewModel.refreshForTabEntry()
        #expect(
            viewModel.dayPlan?.gymRecommendation.block?.startDate == dayOne
        )

        let addedMeeting = try CalendarBusyWindow(
            id: "new-meeting",
            calendarId: "work",
            title: "Urgent Sync",
            startDate: planner.resolveLocalTime(hour: 7, minute: 0, on: dayOne, timeZoneIdentifier: "UTC"),
            endDate: planner.resolveLocalTime(hour: 9, minute: 0, on: dayOne, timeZoneIdentifier: "UTC")
        )
        await dataSource.setBusyWindows([addedMeeting])

        continuation.yield(())
        continuation.finish()
        await viewModel.observeStoreChanges()

        #expect(
            viewModel.dayPlan?.gymRecommendation.block?.startDate == planner.resolveLocalTime(
                hour: 9,
                minute: 15,
                on: dayOne,
                timeZoneIdentifier: "UTC"
            )
        )
    }

    @Test("AC-1: Saving during a suspended refresh does not use the previous recommendation")
    func saveDuringSuspendedRefreshIsBlocked() async throws {
        let refreshStart = utcTime(on: dayOne, hour: 10)
        let laterCutoff = utcTime(on: dayOne, hour: 11)
        let clock = MutableClock(date: refreshStart)
        let workMeeting = try CalendarBusyWindow(
            id: "work-meeting",
            calendarId: "work",
            startDate: utcTime(on: dayOne, hour: 7),
            endDate: utcTime(on: dayOne, hour: 9)
        )
        let source = SuspendingCalendarDataSource(
            calendars: [
                CalendarSourceInfo(id: "work", title: "Work"),
                CalendarSourceInfo(id: "personal", title: "Personal"),
            ],
            busyWindows: [workMeeting]
        )
        let repository = InMemoryPlannedActivityRepository()
        let viewModel = CalendarPlanViewModel(
            dataSource: source,
            repository: repository,
            requestTemplate: CalendarPlanRequest.utcDefault(on: dayOne),
            now: { clock.now() },
            timeZoneProvider: { .gmt }
        )

        await viewModel.refreshForTabEntry()
        #expect(viewModel.dayPlan?.gymRecommendation.block?.startDate == refreshStart)

        await source.armHold(for: ["personal"])
        let toggleTask = Task.detached {
            await viewModel.toggleCalendar(id: "work")
        }
        #expect(await source.waitUntilHeldFetchStarts())
        #expect(viewModel.isRefreshingPlan && viewModel.dayPlan == nil)

        clock.set(date: laterCutoff)
        viewModel.manualStartHour = 17
        await viewModel.scheduleManualPlan()
        #expect(try await repository.fetchAll().isEmpty)
        #expect(viewModel.baseRequest.targetDate == refreshStart)

        await source.releaseHeldFetch()
        await toggleTask.value
        #expect(!viewModel.isRefreshingPlan && viewModel.syncState.phase == .ready)
        #expect(viewModel.dayPlan?.gymRecommendation.block?.startDate == laterCutoff)

        await viewModel.scheduleManualPlan()
        let saved = try await repository.fetchAll()
        #expect(saved.count == 1)
        #expect(saved.first?.activityKind == .gym)
    }

    @Test("AC-2: Selecting manual 15m MVS binds fixed 15-minute duration and persists a 15-minute block")
    func manualMinimumViableSessionPersistsFifteenMinutesWithoutTouchingDuration() async throws {
        let repository = InMemoryPlannedActivityRepository()
        let viewModel = CalendarPlanViewModel(
            dataSource: InMemoryCalendarDataSource(status: .notDetermined),
            repository: repository,
            requestTemplate: CalendarPlanRequest.utcDefault(on: dayOne),
            now: { dayOne },
            timeZoneProvider: { .gmt },
            isOfflineMode: true
        )

        // Default duration is 30 minutes before selecting MVS.
        #expect(viewModel.manualDurationMinutes == 30)

        // Switch activity to 15m MVS without touching the duration picker.
        viewModel.manualActivityKind = .minimumViableSession
        #expect(viewModel.manualDurationMinutes == CalendarPlanRequest.minimumViableSessionMinutes)
        #expect(viewModel.effectiveManualDurationMinutes == CalendarPlanRequest.minimumViableSessionMinutes)

        await viewModel.scheduleManualPlan()

        let saved = try await repository.fetchAll()
        #expect(saved.count == 1)
        let block = try #require(saved.first)
        #expect(block.activityKind == .minimumViableSession)
        #expect(block.durationMinutes == 15)
        #expect(block.endDate.timeIntervalSince(block.startDate) == 900.0)
    }
}
