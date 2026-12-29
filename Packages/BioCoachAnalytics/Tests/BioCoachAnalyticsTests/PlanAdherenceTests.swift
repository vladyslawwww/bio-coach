import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Planned strength sessions")
struct PlanAdherenceTests {
    private let day = Date(timeIntervalSince1970: 0)

    @Test("AC-1: Weekly review keeps the plan version that was in force at its cutoff")
    func historicalPlanVersion() {
        let cutoff = date(10)
        let original = plan(8)
        let edited = original.rescheduled(by: 86400)
        let change = ActivityPlanChange(
            planID: original.id,
            before: original,
            after: edited,
            reason: "The saved time changed.",
            changedAt: date(12)
        )

        let result = PlanAdherence.plansInForce(
            currentPlans: [edited],
            changes: [change],
            through: cutoff
        )

        #expect(result == [original])
    }

    @Test("Weekly review includes a plan deletion at the exact cutoff")
    func planDeletionAtCutoff() {
        let original = plan(8)
        let edited = original.rescheduled(by: 86400)
        let cutoff = date(12)
        let changes = [
            ActivityPlanChange(
                planID: original.id,
                before: original,
                after: edited,
                reason: "The saved time changed.",
                changedAt: date(11)
            ),
            ActivityPlanChange(
                planID: original.id,
                before: edited,
                after: nil,
                reason: "The plan was cancelled.",
                changedAt: cutoff
            ),
        ]

        #expect(PlanAdherence.plansInForce(currentPlans: [], changes: changes, through: cutoff).isEmpty)
    }

    @Test("AC-3 counts elapsed strength plans and only workouts starting in their window")
    func elapsedPlans() {
        let plans = [plan(8), plan(10, kind: .minimumViableSession), plan(12, kind: .walk), plan(21)]
        let summary = PlanAdherence.evaluate(
            plans: plans,
            workouts: [workout(8), workout(11), workout(12), workout(21)],
            through: date(20),
            calendar: utc
        )
        #expect(summary.total.planned == 2)
        #expect(summary.total.completed == 1)
        #expect(summary.pattern == nil)
    }

    @Test("AC-1: Walks and standing breaks are not counted as completed strength sessions")
    func movementBreaksStayOutsideStrengthAdherence() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8, kind: .walk), plan(9, kind: .standingBreak), plan(10)],
            workouts: [workout(8), workout(9)],
            through: date(20),
            calendar: utc
        )

        #expect(summary.total.planned == 1)
        #expect(summary.total.completed == 0)
    }

    @Test("Conditioning contributes to movement adherence without counting as a lift")
    func conditioningIsMovementNotStrength() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8, kind: .conditioning)],
            workouts: [],
            through: date(10),
            calendar: utc
        )

        #expect(summary.total.planned == 0)
        #expect(summary.movement.planned == 1)
        #expect(summary.movement.completed == 0)
    }

    @Test("AC-1: Apple Health lifting without set detail requires a confirmed match")
    func importedLiftingNeedsConfirmation() {
        let strengthPlan = plan(8)
        let importedWorkout = WorkoutSession(
            startedAt: date(8),
            durationMinutes: 60,
            sets: [],
            source: .appleHealth
        )
        let withoutConfirmation = PlanAdherence.evaluate(
            plans: [strengthPlan],
            workouts: [importedWorkout],
            through: date(10),
            calendar: utc
        )
        #expect(withoutConfirmation.total.completed == 0)

        let activityID = UUID(uuid: (48, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        let confirmed = ActivityMatch(
            id: activityID,
            activityID: activityID,
            source: .appleHealth,
            outcome: .matched(planID: strengthPlan.id),
            wasCorrected: true
        )
        let afterConfirmation = PlanAdherence.evaluate(
            plans: [strengthPlan],
            workouts: [importedWorkout],
            matches: [confirmed],
            through: date(10),
            calendar: utc
        )
        #expect(afterConfirmation.total.completed == 1)
    }

    @Test("AC-3 counts a plan completed exactly at the reporting cutoff")
    func elapsedPlanAtCutoff() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8), plan(9)],
            workouts: [workout(8)],
            through: date(9),
            calendar: utc
        )
        #expect(summary.total.planned == 1)
        #expect(summary.total.completed == 1)
    }

    @Test("AC-3 reports the sample sizes only when both times have enough plans")
    func evidence() {
        let plans = [plan(8), plan(9), plan(10), plan(14), plan(15), plan(16)]
        let workouts = [workout(8), workout(9), workout(10), workout(14)]
        let summary = PlanAdherence.evaluate(
            plans: plans,
            workouts: workouts,
            through: date(20),
            calendar: utc
        )
        #expect(summary.total.planned == 6)
        #expect(summary.total.completed == 4)
        #expect(summary.pattern?.beforeNoon.completed == 3)
        #expect(summary.pattern?.beforeNoon.planned == 3)
        #expect(summary.pattern?.afterNoon.completed == 1)
        #expect(summary.pattern?.afterNoon.planned == 3)
        #expect(PlanAdherence.evaluate(
            plans: Array(plans.dropLast()),
            workouts: workouts,
            through: date(20),
            calendar: utc
        ).pattern == nil)
    }

    @Test("Noon belongs to the afternoon adherence cohort")
    func noonCountsAfterNoon() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8), plan(9), plan(11), plan(12), plan(15), plan(16)],
            workouts: [workout(12)],
            through: date(20),
            calendar: utc
        )
        #expect(summary.pattern?.beforeNoon.planned == 3)
        #expect(summary.pattern?.beforeNoon.completed == 0)
        #expect(summary.pattern?.afterNoon.completed == 1)
    }

    @Test("AC-3 consumes one workout line only once across overlapping inputs")
    func noDoubleCount() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8), plan(8)],
            workouts: [workout(8)],
            through: date(20),
            calendar: utc
        )
        #expect(summary.total.planned == 2)
        #expect(summary.total.completed == 1)
    }

    @Test("AC-1 offers only rest when neither a full nor shorter session fits")
    func missedSessionHasRestWhenNoSlotFits() {
        let missed = plan(8)
        let options = MissedSessionAlternativePlanner().alternatives(
            for: missed,
            in: DateInterval(start: date(20), end: date(20) + 600),
            busy: [],
            now: date(20)
        )

        #expect(options.map(\.kind) == [.rest])
        #expect(options.first?.reason.contains("fit") == true)
    }

    @Test("AC-1 offers saved shorter and later options inside the supplied window")
    func missedSessionOptionsRespectAvailability() {
        let missed = plan(8)
        let options = MissedSessionAlternativePlanner().alternatives(
            for: missed,
            in: DateInterval(start: date(20), end: date(23)),
            busy: [DateInterval(start: date(20), end: date(20) + 1800)],
            now: date(20)
        )

        #expect(options.map(\.kind) == [.shorter, .later, .rest])
        #expect(options[0].startDate == date(20) + 2400)
        #expect(options[0].durationMinutes == 15)
        #expect(options[1].startDate == date(20) + 2400)
        #expect(options[1].durationMinutes == 60)
    }

    @Test("AC-1 does not offer recovery for a plan with a recorded workout outcome")
    func recordedOutcomeIsNotReplanned() {
        let missed = plan(8)
        let options = MissedSessionAlternativePlanner().alternatives(
            for: missed,
            in: DateInterval(start: date(20), end: date(23)),
            busy: [],
            now: date(20),
            recordedWorkouts: [workout(8)]
        )

        #expect(options.isEmpty)
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func date(_ hour: Int) -> Date {
        day.addingTimeInterval(Double(hour) * 3600)
    }

    private func plan(_ hour: Int, kind: PlannedActivityKind = .gym) -> PlannedActivityBlock {
        PlannedActivityBlock(activityKind: kind, startDate: date(hour), endDate: date(hour + 1))
    }

    private func workout(_ hour: Int) -> WorkoutSession {
        WorkoutSession(startedAt: date(hour), durationMinutes: 20, sets: [])
    }
}
