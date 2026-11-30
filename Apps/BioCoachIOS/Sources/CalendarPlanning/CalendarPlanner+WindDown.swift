import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func protectWindDown(sleep: SleepRecord, during windDown: DateInterval) async {
        await write(failureMessage: "Could not protect the wind-down.") {
            let currentPlans = try await repository.fetchAll()
            guard let change = SleepWindDownPlanner().plan(
                sleep: sleep,
                windDown: windDown,
                activities: currentPlans
            ) else {
                return "No safe move fits this wind-down. Your plans stay unchanged."
            }
            for updated in change.rescheduledActivities {
                guard let before = currentPlans.first(where: { $0.id == updated.id }) else { continue }
                try await replace(before, with: updated)
                undoHistory.append(.edit(before: before, after: updated))
            }
            return change.rescheduledActivities.isEmpty
                ? "Wind-down prioritized. Your prescribed workout stays planned."
                : "Moved conflicting flexible activities. Your prescribed workout stays planned."
        }
    }
}
