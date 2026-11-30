import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
    func scheduleConditioning(goal: ConditioningGoal, starting start: Date, ending end: Date) async {
        guard goal.isApproved else {
            message = "Approve a conditioning goal before scheduling recurring sessions."
            return
        }
        guard end > start else {
            message = "Choose an availability window that ends after it starts."
            return
        }

        await write(failureMessage: "Could not schedule conditioning. Your existing plan was kept.") {
            let existing = try await repository.fetchAll()
            let weeks = 4
            var occupied = existing.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            guard !conditioningIsScheduled(existing, starting: start, weeks: weeks) else {
                return "Conditioning is already scheduled in this window."
            }
            if !selected.isEmpty {
                let busy = try await source.fetchBusyWindows(
                    calendarIds: selected,
                    startDate: start,
                    endDate: start.addingTimeInterval(TimeInterval(weeks * 7 * 86400))
                )
                occupied += busy.map { DateInterval(start: $0.startDate, end: $0.endDate) }
            }
            let additions = makeConditioningPlans(
                goal: goal,
                starting: start,
                ending: end,
                occupied: occupied,
                weeks: weeks
            )
            try await persistNewPlans(additions)
            return conditioningScheduleSummary(additions.count)
        }
    }

    private func makeConditioningPlans(
        goal: ConditioningGoal,
        starting start: Date,
        ending end: Date,
        occupied initialOccupied: [DateInterval],
        weeks: Int
    ) -> [PlannedActivityBlock] {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: start)
        let startOffset = start.timeIntervalSince(dayStart)
        let windowDuration = end.timeIntervalSince(start)
        var additions: [PlannedActivityBlock] = []
        var occupied = initialOccupied
        for week in 0 ..< weeks {
            let availability = (0 ..< 7).compactMap { day -> DateInterval? in
                guard let date = calendar.date(byAdding: .day, value: week * 7 + day, to: dayStart) else {
                    return nil
                }
                return DateInterval(start: date.addingTimeInterval(startOffset), duration: windowDuration)
            }
            let intervals = ConditioningSchedulePlanner.schedule(
                goal: goal,
                availability: availability,
                occupied: occupied
            )
            additions += intervals.map {
                PlannedActivityBlock(
                    activityKind: .conditioning,
                    startDate: $0.start,
                    endDate: $0.end,
                    createdAt: Date()
                )
            }
            occupied += intervals
        }
        return additions
    }

    private func conditioningIsScheduled(
        _ plans: [PlannedActivityBlock],
        starting start: Date,
        weeks: Int
    ) -> Bool {
        let end = start.addingTimeInterval(TimeInterval(weeks * 7 * 86400))
        return plans.contains {
            $0.activityKind == .conditioning && $0.startDate >= start && $0.startDate < end
        }
    }

    private func conditioningScheduleSummary(_ count: Int) -> String {
        guard count > 0 else {
            return "No conditioning slots fit your availability and current plans. Nothing was changed."
        }
        return "Scheduled \(count) sessions for four weeks. These local plans are not calendar bookings."
    }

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

    func save(
        activity: PlannedActivityKind,
        exportToCalendar: Bool = false,
        requestedActivityPriority: Int = 0,
        liftPriority: Int = 2
    ) async {
        guard let suggestion else { return }
        if
            activity == .conditioning,
            !UserDefaults.standard.bool(forKey: "biocoach.calendar.conditioningApproved")
        {
            message = "Approve a conditioning goal before scheduling recurring sessions."
            return
        }
        let kind = suggestion.duration == 900 && activity == .gym ? .minimumViableSession : activity
        let plan = PlannedActivityBlock(
            activityKind: kind,
            startDate: suggestion.start,
            endDate: suggestion.end,
            createdAt: Date()
        )
        let calendarId = exportToCalendar ? targetCalendarId : nil
        await write(failureMessage: "Could not save the plan.") {
            if let result = try await resolveActivityConflict(
                plan: plan,
                kind: kind,
                requestedPriority: requestedActivityPriority,
                liftPriority: liftPriority
            ) {
                clearSuggestion()
                return result
            }
            try await repository.insert(plan)
            let components = Calendar.current.dateComponents([.hour, .minute], from: plan.startDate)
            let minuteOfDay = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            _ = try await preferenceRepository.recordChoice(minuteOfDay: minuteOfDay)
            clearSuggestion()
            guard let calendarId else { return "Saved plan." }
            return await exportNewPlan(plan, to: calendarId)
        }
    }

    private func resolveActivityConflict(
        plan: PlannedActivityBlock,
        kind: PlannedActivityKind,
        requestedPriority: Int,
        liftPriority: Int
    ) async throws -> String? {
        guard kind != .gym, kind != .minimumViableSession else { return nil }
        let plans = try await repository.fetchAll()
        guard let lift = plans.first(where: {
            ($0.activityKind == .gym || $0.activityKind == .minimumViableSession) &&
                $0.startDate < plan.endDate && $0.endDate > plan.startDate
        }) else { return nil }
        let decision = ActivityPriorityDecision(
            requestedActivityPriority: requestedPriority,
            liftPriority: liftPriority
        )
        guard decision.winner == .requestedActivity else {
            return "Kept your lift. \(decision.reason)"
        }
        guard lift.calendarEventId == nil else {
            return "This lift has a linked calendar event. Change that event first; no plan was changed."
        }
        let replacement = PlannedActivityBlock(
            id: lift.id,
            activityKind: kind,
            startDate: plan.startDate,
            endDate: plan.endDate,
            createdAt: lift.createdAt
        )
        let reason = "Request priority \(requestedPriority) exceeded lift priority \(liftPriority); "
            + "the prior lift and outcome stay in history."
        let change = ActivityPlanChange(
            planID: lift.id,
            before: lift,
            after: replacement,
            reason: reason,
            changedAt: Date()
        )
        _ = try await repository.apply(change)
        return "\(reason) You can undo this plan change."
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
