import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    var canUndoStarterWeek: Bool {
        guard let starterWeek else { return false }
        let keys = Set(starterWeek.sessions.map { reservationKey(for: $0, in: starterWeek) })
        return plans.contains { plan in
            guard let key = plan.reservationKey else { return false }
            return keys.contains(key) && plan.calendarEventId != nil
        }
    }

    var canRetryStarterWeek: Bool {
        guard
            let starterWeek, let targetCalendarId,
            writableCalendars.contains(where: { $0.id == targetCalendarId }) else { return false }
        let linkedKeys = Set(plans.compactMap { plan -> String? in
            guard plan.calendarEventId != nil, plan.targetCalendarId == targetCalendarId else { return nil }
            return plan.reservationKey
        })
        return starterWeek.sessions.contains { session in
            !linkedKeys.contains(reservationKey(for: session, in: starterWeek))
        }
    }
}
