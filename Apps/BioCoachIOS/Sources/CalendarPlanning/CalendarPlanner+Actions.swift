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

    func save(activity: PlannedActivityKind, exportToCalendar: Bool = false) async {
        guard let suggestion else { return }
        let kind = suggestion.duration == 900 && activity == .gym ? .minimumViableSession : activity
        let plan = PlannedActivityBlock(
            activityKind: kind,
            startDate: suggestion.start,
            endDate: suggestion.end,
            createdAt: Date()
        )
        let calendarId = exportToCalendar ? targetCalendarId : nil
        await write(failureMessage: "Could not save the plan.") {
            try await repository.insert(plan)
            let components = Calendar.current.dateComponents([.hour, .minute], from: plan.startDate)
            let minuteOfDay = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            _ = try await preferenceRepository.recordChoice(minuteOfDay: minuteOfDay)
            clearSuggestion()
            guard let calendarId else { return "Saved plan." }
            return await exportNewPlan(plan, to: calendarId)
        }
    }

    func convertToMVS(_ plan: PlannedActivityBlock) async {
        guard plan.activityKind == .gym else { return }
        await edit(
            plan,
            to: plan.convertedToMVS(),
            success: "Converted to a 15-minute Minimum Viable Session."
        )
    }

    func reschedule(_ plan: PlannedActivityBlock, by offset: TimeInterval) async {
        await edit(plan, to: plan.rescheduled(by: offset), success: "Rescheduled plan.")
    }

    func delete(_ plan: PlannedActivityBlock) async {
        await write(failureMessage: "Could not delete the plan.") {
            try await requireCurrent(plan)
            dismissDeletionConfirmation(for: plan.id)
            if plan.calendarEventId != nil, plan.targetCalendarId == nil {
                throw CalendarSyncError.calendarNotFound
            }
            try await repository.delete(id: plan.id)
            if let eventId = plan.calendarEventId {
                try await withRollback {
                    try await source.deleteOwnedEvent(eventId: eventId, planId: plan.id)
                } rollback: { [repository] in
                    try await repository.insert(plan)
                }
            }
            undoHistory.append(.delete(plan))
            return "Deleted plan."
        }
    }

    func undo() async {
        await write(failureMessage: "Could not undo the last change.") {
            guard let action = undoHistory.last else { return message }
            switch action {
            case let .edit(before, after):
                try await replace(after, with: before)
            case let .delete(plan):
                try await restore(plan)
            }
            undoHistory.removeLast()
            return "Undid the last change."
        }
    }

    func retryRepair() async {
        guard let repair = writes.repair else { return }
        await write(failureMessage: "Could not repair the last change.", repairing: true) {
            try await repair()
            writes.repair = nil
            return "Repaired the last change. You can try again."
        }
    }

    func requireCurrent(_ plan: PlannedActivityBlock) async throws {
        guard try await repository.fetchAll().first(where: { $0.id == plan.id }) == plan else {
            throw WriteError.stalePlan
        }
    }

    private func edit(_ before: PlannedActivityBlock, to after: PlannedActivityBlock, success: String) async {
        guard before != after else { return }
        await write(failureMessage: "Could not change the plan.") {
            try await replace(before, with: after)
            undoHistory.append(.edit(before: before, after: after))
            return success
        }
    }
}
