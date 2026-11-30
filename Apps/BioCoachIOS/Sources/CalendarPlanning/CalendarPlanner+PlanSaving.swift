import BioCoachAnalytics
import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation

extension CalendarPlanner {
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
}
