import BioCoachDomain
import Foundation
import Testing

@Suite("Conditioning scheduling agreement")
struct ConditioningScheduleTests {
    @Test("A recurring conditioning proposal schedules nothing before approval")
    func proposalNeedsApproval() throws {
        let proposal = try ConditioningGoal(sessionsPerWeek: 2, durationMinutes: 30)
        let window = DateInterval(start: Date(timeIntervalSince1970: 10000), duration: 3600)

        #expect(ConditioningSchedulePlanner.schedule(goal: proposal, availability: [window], occupied: [])
            .isEmpty)
    }

    @Test("Approved conditioning uses available time after existing plans")
    func approvedScheduleRespectsAvailabilityAndPlans() throws {
        let proposal = try ConditioningGoal(sessionsPerWeek: 1, durationMinutes: 30)
        let approved = try proposal.approved()
        let window = DateInterval(start: Date(timeIntervalSince1970: 10000), duration: 5400)
        let lift = DateInterval(start: window.start, duration: 1800)

        let result = ConditioningSchedulePlanner.schedule(
            goal: approved,
            availability: [window],
            occupied: [lift]
        )

        #expect(result == [DateInterval(start: lift.end, duration: 1800)])
    }

    @Test("An approved session fits when it ends exactly at the availability boundary")
    func approvedSessionMayEndAtAvailabilityBoundary() throws {
        let proposal = try ConditioningGoal(sessionsPerWeek: 1, durationMinutes: 30)
        let approved = try proposal.approved()
        let window = DateInterval(
            start: Date(timeIntervalSince1970: 10000),
            duration: 1800
        )

        let result = ConditioningSchedulePlanner.schedule(
            goal: approved,
            availability: [window],
            occupied: []
        )

        #expect(result == [window])
    }

    @Test("Conflicts are processed chronologically even when input order is reversed")
    func conflictsAreSortedBeforeScheduling() throws {
        let goal = try ConditioningGoal(sessionsPerWeek: 1, durationMinutes: 30).approved()
        let start = Date(timeIntervalSince1970: 10000)
        let availability = DateInterval(start: start, duration: 10800)
        let earlyConflict = DateInterval(start: start, duration: 1800)
        let lateConflict = DateInterval(start: start + 3600, duration: 1800)

        let result = ConditioningSchedulePlanner.schedule(
            goal: goal,
            availability: [availability],
            occupied: [lateConflict, earlyConflict]
        )

        #expect(result == [DateInterval(start: earlyConflict.end, duration: 1800)])
    }

    @Test("A requested activity displaces a lift only when its agreed priority is higher")
    func competingActivityUsesAgreedPriority() {
        let activityWins = ActivityPriorityDecision(requestedActivityPriority: 3, liftPriority: 2)
        let liftWinsTie = ActivityPriorityDecision(requestedActivityPriority: 2, liftPriority: 2)

        #expect(activityWins.winner == .requestedActivity)
        #expect(activityWins.reason.contains("higher priority"))
        #expect(liftWinsTie.winner == .plannedLift)
    }

    @Test func conditioningUsesTheEarliestAvailableWindow() throws {
        let goal = try ConditioningGoal(sessionsPerWeek: 1, durationMinutes: 30).approved()
        let early = DateInterval(start: Date(timeIntervalSince1970: 10000), duration: 1800)
        let late = DateInterval(start: early.end, duration: 1800)
        #expect(ConditioningSchedulePlanner
            .schedule(goal: goal, availability: [late, early], occupied: []) == [early])
    }
}
