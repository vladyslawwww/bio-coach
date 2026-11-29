import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Live Calendar Planning Cutoff")
struct LivePlanningCutoffTests {
    @Test("AC-3: Live planning never recommends elapsed today slots")
    func livePlanningUsesSuppliedCutoff() throws {
        let planner = CalendarSlotPlanner()
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        let request = try CalendarPlanRequest(
            targetDate: base,
            timeZoneIdentifier: "UTC",
            dayStartHour24: 7,
            dayEndHour24: 22,
            sleepWindDownHour24: 21,
            preferredGymDurationMinutes: 60,
            allowMVSFallback: true
        )
        let cutoff = planner.resolveLocalTime(hour: 16, minute: 0, on: base, timeZoneIdentifier: "UTC")

        let recommendation = planner.recommendGymSlot(
            request: request,
            busyWindows: [],
            cutoffDate: cutoff
        )
        guard case let .slot(block) = recommendation else {
            Issue.record("Expected a slot from 16:00 onward, got \(recommendation)")
            return
        }
        #expect(block.startDate == cutoff)

        let dayPlan = planner.planDay(
            request: request,
            busyWindows: [],
            cutoffDate: cutoff
        )
        #expect(dayPlan.gymRecommendation.block?.startDate == cutoff)
        #expect(
            dayPlan.walkRecommendation.block?.startDate
                == cutoff.addingTimeInterval(60 * 60)
        )

        let exhausted = planner.recommendGymSlot(
            request: request,
            busyWindows: [],
            cutoffDate: planner.resolveLocalTime(hour: 21, minute: 0, on: base, timeZoneIdentifier: "UTC")
        )
        guard case .noFit = exhausted else {
            Issue.record("Expected no fit after 21:00, got \(exhausted)")
            return
        }
    }
}
