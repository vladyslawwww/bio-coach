import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Planned strength sessions")
struct PlanAdherenceTests {
    private let day = Date(timeIntervalSince1970: 0)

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

    @Test("AC-3 does not count a workout that starts exactly at plan end")
    func exactPlanBoundary() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8)],
            workouts: [workout(9)],
            through: date(20),
            calendar: utc
        )
        #expect(summary.total.planned == 1)
        #expect(summary.total.completed == 0)

        let exactThrough = PlanAdherence.evaluate(
            plans: [plan(19)],
            workouts: [],
            through: date(20),
            calendar: utc
        )
        #expect(exactThrough.total.planned == 1)
    }

    @Test("AC-3 classifies a plan at noon as after noon")
    func exactNoonBoundary() {
        let summary = PlanAdherence.evaluate(
            plans: [plan(8), plan(9), plan(10), plan(12), plan(13), plan(14)],
            workouts: [workout(8), workout(9), workout(10), workout(12), workout(13), workout(14)],
            through: date(20),
            calendar: utc
        )
        #expect(summary.pattern?.beforeNoon.planned == 3)
        #expect(summary.pattern?.afterNoon.planned == 3)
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
