import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

private struct RecoveryReminderPlanningFixture {
    let plans: [PlannedActivityBlock]
    let changes: [ActivityPlanChange]
    let workouts: [WorkoutSession]
    let missedPlan: PlannedActivityBlock
}

@Suite("Recovery reminder action source")
struct RecoveryReminderActionSourceTests {
    @Test("AC-1 includes a missed plan at its end time alongside check-in and nutrition")
    func buildsPrioritizedTodayActions() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fixture = planningFixture(now: now)
        let nutrition = incompleteNutrition()
        let actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: now,
            calendar: calendar,
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: false,
                nutrition: nutrition,
                nutritionReviewed: false,
                skippedActionIDs: []
            ),
            planning: RecoveryReminderPlanningState(
                plans: fixture.plans,
                planChanges: fixture.changes,
                workouts: fixture.workouts
            )
        ))

        #expect(actions.map(\.id) == [
            "recovery-plan-\(fixture.missedPlan.id.uuidString)",
            "daily-check-in",
            "nutrition-evidence",
        ])
        #expect(actions.first?.destination == .recoveryPlan(fixture.missedPlan.id))
        #expect(actions.last?.needsFollowUp == true)
    }

    @Test("AC-1 completion, review, and skip remove Today actions from the same source")
    func removesResolvedAndSkippedActions() throws {
        let actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: Date(timeIntervalSince1970: 1_800_000_000),
            calendar: Calendar(identifier: .gregorian),
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: true,
                nutrition: nil,
                nutritionReviewed: true,
                skippedActionIDs: ["nutrition-evidence"]
            ),
            planning: RecoveryReminderPlanningState(plans: [], planChanges: [], workouts: [])
        ))
        #expect(actions.isEmpty)
    }

    @Test("Confirmed imported evidence removes only its matched plan's recovery action")
    func excludesMatchedActivityFromRecovery() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let matched = plan(id: 1, start: now - 7200, end: now - 3600)
        let awaitingReview = plan(id: 2, start: now - 3600, end: now - 1800)
        let matches = [
            ActivityMatch(
                id: matched.id,
                activityID: matched.id,
                source: .appleHealth,
                outcome: .matched(planID: matched.id),
                wasCorrected: true
            ),
            ActivityMatch(
                id: awaitingReview.id,
                activityID: awaitingReview.id,
                source: .appleHealth,
                outcome: .needsReview(
                    candidatePlanIDs: [awaitingReview.id],
                    reason: .liftingNeedsSetDetail
                )
            ),
        ]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: now,
            calendar: calendar,
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: true, nutrition: nil, nutritionReviewed: true, skippedActionIDs: []
            ),
            planning: RecoveryReminderPlanningState(
                plans: [matched, awaitingReview], planChanges: [], workouts: [], activityMatches: matches
            )
        ))

        #expect(actions.map(\.destination) == [.recoveryPlan(awaitingReview.id)])
    }

    @Test("A workout starting at the planned start time completes the plan")
    func matchesWorkoutAtPlanStart() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fixture = planningFixture(now: now)
        let exactStartWorkout = WorkoutSession(
            startedAt: fixture.missedPlan.startDate,
            durationMinutes: 30,
            sets: []
        )
        let nutrition = incompleteNutrition()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: now,
            calendar: calendar,
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: false,
                nutrition: nutrition,
                nutritionReviewed: false,
                skippedActionIDs: []
            ),
            planning: RecoveryReminderPlanningState(
                plans: fixture.plans,
                planChanges: fixture.changes,
                workouts: fixture.workouts + [exactStartWorkout]
            )
        ))

        #expect(actions.map(\.id) == ["daily-check-in", "nutrition-evidence"])
    }

    private func planningFixture(now: Date) -> RecoveryReminderPlanningFixture {
        let missed = plan(id: 1, start: now - 3600, end: now)
        let completed = plan(id: 2, start: now - 14400, end: now - 10800)
        let skipped = plan(id: 3, start: now - 10800, end: now - 7200)
        let future = plan(id: 4, start: now + 600, end: now + 3600)
        let walk = PlannedActivityBlock(
            activityKind: .walk,
            startDate: now - 7200,
            endDate: now - 3600
        )
        let skipChange = ActivityPlanChange(
            planID: skipped.id,
            before: skipped,
            after: nil,
            reason: "Recorded this workout as skipped.",
            changedAt: now
        )
        let workout = WorkoutSession(
            startedAt: completed.startDate.addingTimeInterval(60),
            durationMinutes: 30,
            sets: []
        )
        return RecoveryReminderPlanningFixture(
            plans: [missed, completed, skipped, future, walk],
            changes: [skipChange],
            workouts: [workout],
            missedPlan: missed
        )
    }

    private func incompleteNutrition() -> DailyNutrition {
        DailyNutrition(
            caloriesKcal: 500,
            proteinGrams: 20,
            carbsGrams: 40,
            fatGrams: 10,
            targetCaloriesKcal: 2000,
            targetProteinGrams: 140,
            reportedFields: [.protein]
        )
    }

    private func plan(id: UInt8, start: Date, end: Date) -> PlannedActivityBlock {
        let uuid = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, id))
        return PlannedActivityBlock(id: uuid, activityKind: .gym, startDate: start, endDate: end)
    }

    @Test("Equal-priority recovery actions sort deterministically by identifier")
    func equalPriorityActionsSortByID() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let second = plan(id: 2, start: now - 7200, end: now - 3600)
        let first = plan(id: 1, start: now - 5400, end: now - 1800)
        let actions = try RecoveryReminderActionSource().actions(for: RecoveryReminderActionSourceInput(
            now: now,
            calendar: calendar,
            evidence: RecoveryReminderEvidenceState(
                dailyCheckInComplete: true,
                nutrition: nil,
                nutritionReviewed: true,
                skippedActionIDs: []
            ),
            planning: RecoveryReminderPlanningState(
                plans: [second, first],
                planChanges: [],
                workouts: []
            )
        ))
        #expect(actions.map(\.id) == [
            "recovery-plan-\(first.id.uuidString)",
            "recovery-plan-\(second.id.uuidString)",
        ])
    }
}
