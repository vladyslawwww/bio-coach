import BioCoachDomain
import BioCoachSync
import Foundation

extension AppLaunchScenario {
    #if DEBUG
        static var releaseProofWeekStart: Date {
            fixtureCalendar.dateInterval(of: .weekOfYear, for: fixtureDate)?.start ?? fixtureDayStart
        }

        static var releaseProofMissedPlan: PlannedActivityBlock {
            let start = releaseProofWeekStart.addingTimeInterval(24 * 3600 + 8 * 3600)
            let id: uuid_t = (77, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
            return PlannedActivityBlock(
                id: UUID(uuid: id),
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600),
                createdAt: releaseProofWeekStart
            )
        }

        static var releaseProofConflictedPlan: PlannedActivityBlock {
            let start = fixtureDate.addingTimeInterval(4 * 3600)
            let id: uuid_t = (77, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)
            return PlannedActivityBlock(
                id: UUID(uuid: id),
                activityKind: .gym,
                startDate: start,
                endDate: start.addingTimeInterval(3600),
                calendarEventId: "release-proof-gym",
                targetCalendarId: "release-proof-work",
                createdAt: releaseProofWeekStart
            )
        }

        static var releaseProofConflictWindow: CalendarBusyWindow {
            let plan = releaseProofConflictedPlan
            return CalendarBusyWindow(
                id: "release-proof-meeting",
                calendarId: "release-proof-work",
                title: "Synthetic meeting",
                startDate: plan.startDate.addingTimeInterval(15 * 60),
                endDate: plan.startDate.addingTimeInterval(45 * 60)
            )
        }

        static var releaseProofRecoveryWindow: DateInterval {
            DateInterval(
                start: fixtureDate.addingTimeInterval(2 * 3600),
                end: fixtureDate.addingTimeInterval(8 * 3600)
            )
        }

        static var releaseProofCalendarSource: InMemoryCalendarDataSource {
            InMemoryCalendarDataSource(
                status: .authorized,
                calendars: [CalendarSourceInfo(id: "release-proof-work", title: "Synthetic work")],
                busyWindows: [releaseProofConflictWindow],
                ownedPlans: [releaseProofConflictedPlan]
            )
        }
    #endif
}
