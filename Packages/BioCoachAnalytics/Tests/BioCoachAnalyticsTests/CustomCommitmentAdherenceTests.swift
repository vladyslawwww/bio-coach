import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Custom commitment adherence")
struct CustomCommitmentAdherenceTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test("FAC-51 AC-1 confirms one custom occurrence in adherence")
    func occurrenceConfirmation() {
        let occurrence = customPlan(day: 3)
        let confirmation = ActivityMatch(
            id: occurrence.id,
            activityID: occurrence.id,
            source: .manualEntry,
            outcome: .matched(planID: occurrence.id)
        )

        let summary = PlanAdherence.evaluate(
            plans: [occurrence],
            workouts: [],
            matches: [confirmation],
            through: instant(day: 4, hour: 0),
            calendar: calendar
        )

        #expect(summary.customCommitments.planned == 1)
        #expect(summary.customCommitments.completed == 1)
    }

    @Test("FAC-51 AC-1 rescheduling keeps confirmation and the reviewed slot")
    func occurrenceReschedulePreservesHistory() {
        let occurrence = customPlan(day: 3)
        let rescheduled = occurrence.rescheduled(by: 86400)
        let change = ActivityPlanChange(
            planID: occurrence.id,
            before: occurrence,
            after: rescheduled,
            reason: "The agreed window changed.",
            changedAt: instant(day: 4, hour: 8)
        )
        let confirmation = ActivityMatch(
            id: occurrence.id,
            activityID: occurrence.id,
            source: .manualEntry,
            outcome: .matched(planID: occurrence.id)
        )

        let reviewed = PlanAdherence.plansInForce(
            currentPlans: [rescheduled],
            changes: [change],
            through: instant(day: 3, hour: 23)
        )
        let adherence = PlanAdherence.evaluate(
            plans: reviewed,
            workouts: [],
            matches: [confirmation],
            through: instant(day: 3, hour: 23),
            calendar: calendar
        )

        #expect(reviewed.first?.startDate == occurrence.startDate)
        #expect(reviewed.first?.customCriteria == "Complete 10 minutes of mobility.")
        #expect(reviewed.first?.customAvailabilityStartMinute == 480)
        #expect(reviewed.first?.customAvailabilityEndMinute == 720)
        #expect(adherence.customCommitments.completed == 1)
    }

    @Test("FAC-51 AC-1 prospective edits leave earlier custom occurrences unchanged")
    func prospectiveEditPreservesEarlierOccurrence() {
        let reviewed = customPlan(day: 2)
        let future = customPlan(day: 8)
        let editedFuture = PlannedActivityBlock(
            id: future.id,
            activityKind: .custom,
            startDate: future.startDate,
            endDate: future.endDate,
            createdAt: future.createdAt,
            customCommitmentID: future.customCommitmentID,
            customTitle: "Mobility",
            customCriteria: "Complete 20 minutes of mobility."
        )
        let change = ActivityPlanChange(
            planID: future.id,
            before: future,
            after: editedFuture,
            reason: "Updated the commitment prospectively.",
            changedAt: instant(day: 7, hour: 12)
        )

        let history = PlanAdherence.plansInForce(
            currentPlans: [reviewed, editedFuture],
            changes: [change],
            through: instant(day: 6, hour: 23)
        )

        #expect(history.count == 2)
        #expect(history.first?.customCriteria == "Complete 10 minutes of mobility.")
        #expect(history.last?.customCriteria == "Complete 10 minutes of mobility.")
    }

    private func instant(day: Int, hour: Int) -> Date {
        Date(timeIntervalSince1970: Double(day * 86400 + hour * 3600))
    }

    private func customPlan(day: Int) -> PlannedActivityBlock {
        let id = UUID(uuid: (74, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(day)))
        return PlannedActivityBlock(
            id: id,
            activityKind: .custom,
            startDate: instant(day: day, hour: 8),
            endDate: instant(day: day, hour: 8) + 1800,
            customCommitmentID: UUID(uuid: (51, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)),
            customTitle: "Mobility",
            customCriteria: "Complete 10 minutes of mobility.",
            customAvailabilityStartMinute: 480,
            customAvailabilityEndMinute: 720
        )
    }
}
