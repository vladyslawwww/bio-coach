import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func undoStarterWeek(_ week: StarterWeek) async {
        await write(failureMessage: "Could not undo the starter-week reservations.") {
            let keys = Set(week.sessions.map { reservationKey(for: $0, in: week) })
            let reservations = try await repository.fetchAll().filter {
                guard let key = $0.reservationKey else { return false }
                return keys.contains(key) && $0.calendarEventId != nil
            }
            for plan in reservations {
                try await requireCurrent(plan)
                try await repository.delete(id: plan.id)
                if let eventId = plan.calendarEventId {
                    try await withRollback {
                        try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
                    } rollback: { [repository] in
                        try await repository.insert(plan)
                    }
                }
            }
            return "Undid the starter-week calendar reservations."
        }
    }
}
