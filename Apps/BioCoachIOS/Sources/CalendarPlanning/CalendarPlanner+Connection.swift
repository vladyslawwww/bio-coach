import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func connect(availability: DateInterval? = nil) async {
        do {
            guard try await source.requestAccess() else {
                resetCalendars(message: "Calendar access is off. You can still plan manually.")
                return
            }
            calendars = try await source.fetchCalendars()
            try await reloadPlans()
            reconcileSelections()
            do {
                try await proposeRoutinePauseIfNeeded(in: availability)
            } catch {
                message = "Calendar loaded, but a routine pause suggestion could not be saved."
            }
            message = calendars.isEmpty
                ? "No calendars found. You can plan manually."
                : "Select calendars to check for conflicts."
            await reconcileLinkedPlans(in: availability)
            if
                targetCalendarId == nil,
                let savedCalendarId = plans.first(where: { $0.reservationKey != nil })?.targetCalendarId,
                writableCalendars.contains(where: { $0.id == savedCalendarId })
            {
                targetCalendarId = savedCalendarId
            }
            if let targetCalendarId, let starterWeek {
                await reserveStarterWeek(starterWeek, in: targetCalendarId)
            }
        } catch {
            resetCalendars(message: "Calendar access failed. You can still plan manually.")
        }
    }
}
