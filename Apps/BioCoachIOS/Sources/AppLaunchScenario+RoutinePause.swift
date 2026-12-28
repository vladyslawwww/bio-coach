import BioCoachDomain
import Foundation

extension AppLaunchScenario {
    static var routinePauseStartDate: Date {
        Date(timeIntervalSince1970: 1_800_000_000)
    }

    static var routinePauseCalendarWindow: CalendarBusyWindow {
        CalendarBusyWindow(
            id: "fixture-holiday",
            calendarId: "personal",
            title: "Family holiday",
            startDate: routinePauseStartDate,
            endDate: routinePauseStartDate.addingTimeInterval(4 * 86400),
            isAllDay: true
        )
    }
}
