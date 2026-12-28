import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func convertToMVS(_ plan: PlannedActivityBlock) async {
        guard plan.activityKind == .gym else { return }
        await edit(
            plan,
            to: plan.convertedToMVS(),
            success: "Converted to a 15-minute Minimum Viable Session."
        )
    }

    func reschedule(_ plan: PlannedActivityBlock, by offset: TimeInterval) async {
        if plan.activityKind == .custom {
            let updated = plan.rescheduled(by: offset)
            guard customOccurrenceFitsAvailability(updated) else {
                message = "Move this occurrence to a time inside the agreed availability window."
                return
            }
            await write(failureMessage: "Could not reschedule the commitment.") {
                let change = ActivityPlanChange(
                    planID: plan.id,
                    before: plan,
                    after: updated,
                    reason: "Rescheduled the custom commitment occurrence.",
                    changedAt: Date()
                )
                _ = try await repository.apply(change)
                return "Rescheduled commitment occurrence. Its confirmation and earlier review stay recorded."
            }
            return
        }
        await edit(plan, to: plan.rescheduled(by: offset), success: "Rescheduled plan.")
    }

    private func customOccurrenceFitsAvailability(_ plan: PlannedActivityBlock) -> Bool {
        guard
            let availabilityStart = plan.customAvailabilityStartMinute,
            let availabilityEnd = plan.customAvailabilityEndMinute,
            Calendar.current.isDate(plan.startDate, inSameDayAs: plan.endDate)
        else { return false }
        let start = Calendar.current.dateComponents([.hour, .minute], from: plan.startDate)
        let end = Calendar.current.dateComponents([.hour, .minute], from: plan.endDate)
        let startMinute = (start.hour ?? 0) * 60 + (start.minute ?? 0)
        let endMinute = (end.hour ?? 0) * 60 + (end.minute ?? 0)
        return startMinute >= availabilityStart && endMinute <= availabilityEnd
    }

    func edit(_ before: PlannedActivityBlock, to after: PlannedActivityBlock, success: String) async {
        guard before != after else { return }
        await write(failureMessage: "Could not change the plan.") {
            try await replace(before, with: after)
            undoHistory.append(.edit(before: before, after: after))
            return success
        }
    }
}
