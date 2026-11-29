import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

/// Builds production dependencies or deterministic DEBUG scenario fixtures for `CalendarPlanViewModel`.
enum CalendarPlanDependenciesFactory {
    private struct FixtureEventSpec {
        let id: String
        let calendarId: String
        let title: String
        let startHour: Int
        let startMinute: Int
        let endHour: Int
        let endMinute: Int
    }

    static let fixtureDay = Date(timeIntervalSince1970: 1_760_000_000)

    @MainActor
    static func makeViewModel(explicitScenario: AppLaunchScenario?) -> CalendarPlanViewModel {
        guard let scenario = explicitScenario else {
            return makeProductionViewModel()
        }
        return makeScenarioViewModel(for: scenario)
    }

    @MainActor
    private static func makeProductionViewModel() -> CalendarPlanViewModel {
        let template = CalendarPlanRequest.utcDefault(on: fixtureDay)
        return CalendarPlanViewModel(
            dataSource: EventKitCalendarDataSource(),
            repository: FilePlannedActivityRepository(),
            planner: CalendarSlotPlanner(),
            requestTemplate: template,
            now: Date.init,
            timeZoneProvider: { .autoupdatingCurrent },
            storeChanges: { EventKitCalendarDataSource.storeChangeNotifications() },
            isOfflineMode: false
        )
    }

    @MainActor
    private static func makeScenarioViewModel(for scenario: AppLaunchScenario) -> CalendarPlanViewModel {
        let template = CalendarPlanRequest.utcDefault(on: fixtureDay)
        let dataSource = makeScenarioDataSource(for: scenario)
        let repository = InMemoryPlannedActivityRepository()
        let isOffline = scenario == .calendarOffline || scenario == .offline
        return CalendarPlanViewModel(
            dataSource: dataSource,
            repository: repository,
            planner: CalendarSlotPlanner(),
            requestTemplate: template,
            now: { fixtureDay },
            timeZoneProvider: { .gmt },
            storeChanges: { AsyncStream { $0.finish() } },
            isOfflineMode: isOffline
        )
    }

    private static func makeScenarioDataSource(for scenario: AppLaunchScenario)
        -> InMemoryCalendarDataSource
    {
        let workCal = CalendarSourceInfo(id: "work", title: "Work", accountName: "Office")
        let personalCal = CalendarSourceInfo(id: "personal", title: "Personal", accountName: "iCloud")

        switch scenario {
        case .calendarEmpty, .empty, .populated, .lateBedtimeAlert, .adhdLowEnergy, .error:
            return InMemoryCalendarDataSource(
                status: .notDetermined,
                calendars: [workCal, personalCal],
                busyWindows: populatedWindows()
            )
        case .calendarDenied:
            return InMemoryCalendarDataSource(status: .denied)
        case .calendarRestricted:
            return InMemoryCalendarDataSource(status: .restricted)
        case .calendarEmptyCalendars:
            return InMemoryCalendarDataSource(status: .authorized, calendars: [])
        case .calendarPopulated:
            return InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [workCal, personalCal],
                busyWindows: populatedWindows()
            )
        case .calendarJammed:
            return InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [workCal],
                busyWindows: jammedWindows()
            )
        case .calendarNoFit:
            return InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [workCal],
                busyWindows: fullyBookedWindows()
            )
        case .calendarOffline, .offline:
            return InMemoryCalendarDataSource(status: .notDetermined)
        case .calendarError:
            return InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [workCal, personalCal],
                busyWindows: populatedWindows(),
                remainingFailures: 1
            )
        }
    }

    private static func populatedWindows() -> [CalendarBusyWindow] {
        [
            FixtureEventSpec(
                id: "m1",
                calendarId: "work",
                title: "Standup & Deep Work",
                startHour: 7,
                startMinute: 0,
                endHour: 10,
                endMinute: 30
            ),
            FixtureEventSpec(
                id: "m2",
                calendarId: "work",
                title: "Design Review",
                startHour: 13,
                startMinute: 0,
                endHour: 15,
                endMinute: 0
            ),
            FixtureEventSpec(
                id: "m3",
                calendarId: "personal",
                title: "Errands",
                startHour: 17,
                startMinute: 0,
                endHour: 18,
                endMinute: 0
            ),
        ].compactMap(makeFixtureWindow)
    }

    private static func jammedWindows() -> [CalendarBusyWindow] {
        // Leaves only 12:15 - 12:30 (15 min) free after 15-min buffers so planner computes an MVS fallback.
        [
            FixtureEventSpec(
                id: "j1",
                calendarId: "work",
                title: "Morning Block",
                startHour: 7,
                startMinute: 0,
                endHour: 12,
                endMinute: 0
            ),
            FixtureEventSpec(
                id: "j2",
                calendarId: "work",
                title: "Afternoon Block",
                startHour: 12,
                startMinute: 45,
                endHour: 21,
                endMinute: 0
            ),
        ].compactMap(makeFixtureWindow)
    }

    private static func fullyBookedWindows() -> [CalendarBusyWindow] {
        [
            FixtureEventSpec(
                id: "f1",
                calendarId: "work",
                title: "All-Day Offsite",
                startHour: 7,
                startMinute: 0,
                endHour: 21,
                endMinute: 0
            ),
        ].compactMap(makeFixtureWindow)
    }

    private static func makeFixtureWindow(_ spec: FixtureEventSpec) -> CalendarBusyWindow? {
        let planner = CalendarSlotPlanner()
        let start = planner.resolveLocalTime(
            hour: spec.startHour,
            minute: spec.startMinute,
            on: fixtureDay,
            timeZoneIdentifier: "UTC"
        )
        let end = planner.resolveLocalTime(
            hour: spec.endHour,
            minute: spec.endMinute,
            on: fixtureDay,
            timeZoneIdentifier: "UTC"
        )
        do {
            return try CalendarBusyWindow(
                id: spec.id,
                calendarId: spec.calendarId,
                title: spec.title,
                startDate: start,
                endDate: end
            )
        } catch {
            return nil
        }
    }
}
