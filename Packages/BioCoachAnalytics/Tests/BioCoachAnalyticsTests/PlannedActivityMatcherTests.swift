import BioCoachAnalytics
import BioCoachDomain
import Foundation
import Testing

@Suite("Imported activity matching")
struct PlannedActivityMatcherTests {
    private let matcher = PlannedActivityMatcher()
    private let start = Date(timeIntervalSince1970: 1_780_000_000)

    @Test("AC-1 automatically matches a unique Apple Health walk and carries source evidence into adherence")
    func matchesUniqueWalk() {
        let plan = plan(1, kind: .walk)
        let activity = imported(10, kind: .walk)
        let matches = matcher.resolve(plans: [plan], activities: [activity])
        #expect(matches.count == 1)
        #expect(matches[0].source == .appleHealth)
        #expect(matches[0].outcome == .matched(planID: plan.id))

        let summary = PlanAdherence.evaluate(
            plans: [plan], workouts: [], matches: matches, through: start + 7200, calendar: utc
        )
        #expect(summary.movement.planned == 1)
        #expect(summary.movement.completed == 1)
    }

    @Test("AC-1 asks for review when multiple plans fit and when imported lifting has no set detail")
    func requestsReview() {
        let first = plan(1, kind: .walk)
        let second = plan(1, kind: .walk, id: 2)
        let walk = matcher.resolve(plans: [first, second], activities: [imported(10, kind: .walk)])
        #expect(walk[0].outcome == .needsReview(
            candidatePlanIDs: [first.id, second.id],
            reason: .ambiguousPlan
        ))

        let gym = plan(1, kind: .gym)
        let lifting = matcher.resolve(plans: [gym], activities: [imported(11, kind: .gym)])
        #expect(lifting[0].outcome == .needsReview(
            candidatePlanIDs: [gym.id],
            reason: .liftingNeedsSetDetail
        ))
    }

    @Test("AC-1 corrections preserve source and retries or overlapping owned events cannot earn extra credit")
    func correctionAndDuplicateProtection() throws {
        let first = plan(1, kind: .walk)
        let second = plan(1, kind: .walk, id: 2)
        let activity = imported(10, kind: .walk)
        let pending = try #require(matcher.resolve(plans: [first, second], activities: [activity]).first)
        let corrected = try #require(matcher.correct(
            pending, activity: activity, to: second.id, among: [first, second]
        ))
        #expect(corrected.source == .appleHealth)
        #expect(corrected.wasCorrected)
        #expect(corrected.outcome == .matched(planID: second.id))

        let retry = imported(10, kind: .walk)
        let owned = imported(12, kind: .walk, owned: true)
        let resolved = matcher.resolve(
            plans: [first, second],
            activities: [activity, retry, owned],
            existingMatches: [corrected]
        )
        #expect(resolved.count == 2)
        #expect(resolved.first?.outcome == .matched(planID: second.id))
        #expect(resolved.last?.outcome == .unmatched)
        let summary = PlanAdherence.evaluate(
            plans: [first, second], workouts: [], matches: resolved, through: start + 7200, calendar: utc
        )
        #expect(summary.movement.completed == 1)
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func date(_ hour: Int) -> Date {
        start.addingTimeInterval(Double(hour) * 3600)
    }

    private func plan(_ hour: Int, kind: PlannedActivityKind, id: Int = 1) -> PlannedActivityBlock {
        PlannedActivityBlock(
            id: identifier("00000000-0000-0000-0000-%012d", id),
            activityKind: kind,
            startDate: date(hour),
            endDate: date(hour + 1)
        )
    }

    private func imported(_ id: Int, kind: PlannedActivityKind, owned: Bool = false) -> ImportedActivity {
        ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", id),
            activityKind: kind,
            startedAt: date(1) + 60,
            durationMinutes: 60,
            source: .appleHealth,
            isBioCoachOwned: owned
        )
    }

    @Test("AC-1 (#62): imported walk starting at exact plan start boundary matches")
    func matchesWalkAtExactStartBoundary() {
        let walkPlan = PlannedActivityBlock(
            id: identifier("00000000-0000-0000-0000-%012d", 91),
            activityKind: .walk,
            startDate: date(1),
            endDate: date(2)
        )
        let exactStartWalk = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 91),
            activityKind: .walk,
            startedAt: walkPlan.startDate,
            durationMinutes: walkPlan.durationMinutes,
            source: .appleHealth
        )

        let matches = PlannedActivityMatcher().resolve(plans: [walkPlan], activities: [exactStartWalk])

        #expect(matches.count == 1)
        #expect(matches.first?.outcome == ActivityMatchOutcome.matched(planID: walkPlan.id))
    }

    private func identifier(_ format: String, _ value: Int) -> UUID {
        UUID(uuidString: String(format: format, value)) ?? UUID(uuid: (
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0,
            0
        ))
    }

    @Test func ambiguousPlanIDsHaveStableOrder() {
        let first = plan(1, kind: .walk, id: 1)
        let second = plan(1, kind: .walk, id: 2)
        let matches = matcher.resolve(plans: [second, first], activities: [imported(10, kind: .walk)])
        #expect(matches.map(\.outcome) == [
            .needsReview(candidatePlanIDs: [first.id, second.id], reason: .ambiguousPlan),
        ])
    }

    @Test func activityStartingAtPlanEndIsOutsideThePlan() {
        let scheduled = plan(1, kind: .walk)
        let activity = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 92),
            activityKind: .walk,
            startedAt: scheduled.endDate,
            durationMinutes: 60,
            source: .appleHealth,
            isBioCoachOwned: false
        )
        let matches = matcher.resolve(plans: [scheduled], activities: [activity])
        #expect(matches.allSatisfy { $0.outcome != .matched(planID: scheduled.id) })

        let gymPlan = plan(1, kind: .gym)
        let gymAtEnd = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 93),
            activityKind: .gym,
            startedAt: gymPlan.endDate,
            durationMinutes: 45,
            source: .appleHealth,
            hasSetDetail: false,
            isBioCoachOwned: false
        )
        let gymMatches = matcher.resolve(plans: [gymPlan], activities: [gymAtEnd])
        #expect(gymMatches.first?.outcome == .needsReview(
            candidatePlanIDs: [],
            reason: .liftingNeedsSetDetail
        ))
    }

    @Test func nonAppleHealthOverlapDoesNotMakeAppleHealthWalkAmbiguous() {
        let walkPlan = plan(1, kind: .walk)
        let healthWalk = imported(20, kind: .walk)
        let manualWalk = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 21),
            activityKind: .walk,
            startedAt: date(1) + 60,
            durationMinutes: 60,
            source: .manualEntry,
            isBioCoachOwned: false
        )
        let matches = matcher.resolve(plans: [walkPlan], activities: [healthWalk, manualWalk])
        #expect(matches.first { $0.activityID == healthWalk.id }?.outcome == .matched(planID: walkPlan.id))

        let competingHealthWalk = imported(22, kind: .walk)
        let competingMatches = matcher.resolve(
            plans: [walkPlan],
            activities: [healthWalk, competingHealthWalk]
        )
        #expect(competingMatches.allSatisfy {
            $0.outcome == .needsReview(candidatePlanIDs: [walkPlan.id], reason: .ambiguousPlan)
        })
    }

    @Test("Gym import without set detail starting at exact plan start includes that plan candidate")
    func gymWithoutSetDetailAtExactPlanStartIncludesCandidate() {
        let gymPlan = plan(1, kind: .gym)
        let exactGym = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 99),
            activityKind: .gym,
            startedAt: gymPlan.startDate,
            durationMinutes: gymPlan.durationMinutes,
            source: .appleHealth,
            hasSetDetail: false
        )
        let matches = matcher.resolve(plans: [gymPlan], activities: [exactGym])
        #expect(matches.first?.outcome == .needsReview(
            candidatePlanIDs: [gymPlan.id],
            reason: .liftingNeedsSetDetail
        ))
    }

    @Test("A second activity starting exactly with the plan makes the match ambiguous")
    func competingActivityAtExactStart() {
        let walkPlan = plan(1, kind: .walk)
        let atStart = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 31),
            activityKind: .walk,
            startedAt: walkPlan.startDate,
            durationMinutes: walkPlan.durationMinutes,
            source: .appleHealth
        )
        let later = imported(32, kind: .walk)
        let matches = matcher.resolve(plans: [walkPlan], activities: [later, atStart])
        #expect(matches.first { $0.activityID == later.id }?.outcome
            == .needsReview(candidatePlanIDs: [walkPlan.id], reason: .ambiguousPlan))
    }

    @Test("A correction cannot move an activity to a plan that ended as the activity began")
    func correctionAtPlanEnd() throws {
        let earlier = plan(0, kind: .walk)
        let activity = ImportedActivity(
            id: identifier("10000000-0000-0000-0000-%012d", 41),
            activityKind: .walk,
            startedAt: earlier.endDate,
            durationMinutes: 60,
            source: .appleHealth
        )
        let match = try #require(matcher.resolve(plans: [], activities: [activity]).first)
        #expect(matcher.correct(match, activity: activity, to: earlier.id, among: [earlier]) == nil)
    }
}
