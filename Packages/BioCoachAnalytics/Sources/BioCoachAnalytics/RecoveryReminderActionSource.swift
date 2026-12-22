public import BioCoachDomain
public import Foundation

public struct RecoveryReminderEvidenceState: Sendable {
    public let dailyCheckInComplete: Bool
    public let nutrition: DailyNutrition?
    public let nutritionReviewed: Bool
    public let skippedActionIDs: Set<String>

    public init(
        dailyCheckInComplete: Bool,
        nutrition: DailyNutrition?,
        nutritionReviewed: Bool,
        skippedActionIDs: Set<String>
    ) {
        self.dailyCheckInComplete = dailyCheckInComplete
        self.nutrition = nutrition
        self.nutritionReviewed = nutritionReviewed
        self.skippedActionIDs = skippedActionIDs
    }
}

public struct RecoveryReminderPlanningState: Sendable {
    public let plans: [PlannedActivityBlock]
    public let planChanges: [ActivityPlanChange]
    public let workouts: [WorkoutSession]
    public let activityMatches: [ActivityMatch]

    public init(
        plans: [PlannedActivityBlock],
        planChanges: [ActivityPlanChange],
        workouts: [WorkoutSession],
        activityMatches: [ActivityMatch] = []
    ) {
        self.plans = plans
        self.planChanges = planChanges
        self.workouts = workouts
        self.activityMatches = activityMatches
    }
}

public struct RecoveryReminderActionSourceInput: Sendable {
    public let now: Date
    public let calendar: Calendar
    public let evidence: RecoveryReminderEvidenceState
    public let planning: RecoveryReminderPlanningState

    public init(
        now: Date,
        calendar: Calendar,
        evidence: RecoveryReminderEvidenceState,
        planning: RecoveryReminderPlanningState
    ) {
        self.now = now
        self.calendar = calendar
        self.evidence = evidence
        self.planning = planning
    }
}

/// Builds the current same-day action set from saved plans and local evidence state.
public struct RecoveryReminderActionSource: Sendable {
    private let alternativePlanner = MissedSessionAlternativePlanner()

    public init() {}

    public func actions(for input: RecoveryReminderActionSourceInput) throws -> [RecoveryReminderAction] {
        guard let dayEnd = input.calendar.date(
            byAdding: .day,
            value: 1,
            to: input.calendar.startOfDay(for: input.now)
        ) else { return [] }

        var actions: [RecoveryReminderAction] = []
        try appendCheckInAction(
            to: &actions,
            dayEnd: dayEnd,
            complete: input.evidence.dailyCheckInComplete,
            skipped: input.evidence.skippedActionIDs.contains("daily-check-in")
        )
        try appendNutritionAction(
            to: &actions,
            dayEnd: dayEnd,
            nutrition: input.evidence.nutrition,
            reviewed: input.evidence.nutritionReviewed,
            skipped: input.evidence.skippedActionIDs.contains("nutrition-evidence")
        )
        try appendRecoveryActions(to: &actions, input: input, dayEnd: dayEnd)
        return actions.sorted { lhs, rhs in
            lhs.priority == rhs.priority ? lhs.id < rhs.id : lhs.priority < rhs.priority
        }
    }

    private func appendCheckInAction(
        to actions: inout [RecoveryReminderAction],
        dayEnd: Date,
        complete: Bool,
        skipped: Bool
    ) throws {
        guard !complete, !skipped else { return }
        try actions.append(RecoveryReminderAction(
            id: "daily-check-in",
            title: "Complete your daily check-in",
            priority: 1,
            usefulUntil: dayEnd,
            destination: .dailyCheckIn
        ))
    }

    private func appendNutritionAction(
        to actions: inout [RecoveryReminderAction],
        dayEnd: Date,
        nutrition: DailyNutrition?,
        reviewed: Bool,
        skipped: Bool
    ) throws {
        guard nutrition?.isComplete != true, !reviewed, !skipped else { return }
        try actions.append(RecoveryReminderAction(
            id: "nutrition-evidence",
            title: "Review incomplete nutrition evidence",
            priority: 2,
            usefulUntil: dayEnd,
            needsFollowUp: true,
            destination: .nutritionEvidence
        ))
    }

    private func appendRecoveryActions(
        to actions: inout [RecoveryReminderAction],
        input: RecoveryReminderActionSourceInput,
        dayEnd: Date
    ) throws {
        let now = input.now
        let plans = input.planning.plans
        let workouts = input.planning.workouts
        let matchedPlanIDs = Set(input.planning.activityMatches.compactMap { match -> UUID? in
            guard case let .matched(planID) = match.outcome else { return nil }
            return planID
        })
        let availability = DateInterval(start: now, end: dayEnd)
        let closedPlanIDs = Set(input.planning.planChanges.changesStillInEffect.filter { $0.after == nil }
            .map(\.planID))
        for plan in plans where isEligibleRecoveryPlan(plan, now: now, calendar: input.calendar) {
            let actionID = "recovery-plan-\(plan.id.uuidString)"
            guard
                !input.evidence.skippedActionIDs.contains(actionID),
                !matchedPlanIDs.contains(plan.id),
                !closedPlanIDs.contains(plan.id),
                !hasWorkout(for: plan, in: workouts) else { continue }
            let busy = plans.filter { $0.id != plan.id }.map {
                DateInterval(start: $0.startDate, end: $0.endDate)
            }
            let alternatives = alternativePlanner.alternatives(
                for: plan,
                in: availability,
                busy: busy,
                now: now,
                recordedWorkouts: workouts
            )
            guard !alternatives.isEmpty else { continue }
            try actions.append(RecoveryReminderAction(
                id: actionID,
                title: "Choose recovery for today’s plan",
                priority: 0,
                usefulUntil: dayEnd,
                destination: .recoveryPlan(plan.id)
            ))
        }
    }

    private func isEligibleRecoveryPlan(
        _ plan: PlannedActivityBlock,
        now: Date,
        calendar: Calendar
    ) -> Bool {
        (plan.activityKind == .gym || plan.activityKind == .minimumViableSession) &&
            plan.endDate <= now && calendar.isDate(plan.endDate, inSameDayAs: now)
    }

    private func hasWorkout(for plan: PlannedActivityBlock, in workouts: [WorkoutSession]) -> Bool {
        workouts.contains { $0.startedAt >= plan.startDate && $0.startedAt < plan.endDate }
    }
}
