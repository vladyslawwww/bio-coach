import BioCoachDomain
import BioCoachPersistence
import BioCoachSync
import Foundation
import Testing

// WHITEBOX: The planner is internal to the app; tests use its public screen actions.
@testable import BioCoachCalendarPlanning

@MainActor
@Suite("Conditioning and activity priorities")
struct ConditioningAndPriorityTests {
    @Test("A higher-priority requested activity replaces a local lift with history and undo")
    func requestedActivityWinsByAgreedPriority() async throws {
        let repository = ActivityPlanRepository(file: nil)
        let source = InMemoryCalendarDataSource(status: .denied)
        let planner = CalendarPlanner(repository: repository, source: source)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        await planner.find(start: start, end: start + 3600, duration: 1800)
        let slot = try #require(planner.suggestion)
        let lift = PlannedActivityBlock(activityKind: .gym, startDate: slot.start, endDate: slot.end)
        try await repository.insert(lift)
        let activityID = UUID(uuid: (73, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
        let match = ActivityMatch(
            id: activityID,
            activityID: activityID,
            source: .appleHealth,
            outcome: .matched(planID: lift.id),
            wasCorrected: true
        )
        try await repository.saveMatches([match])
        await planner.load()

        await planner.save(activity: .walk, requestedActivityPriority: 3, liftPriority: 2)

        let replacement = try #require(try await repository.fetchAll().first)
        let change = try #require(try await repository.fetchChanges().last)
        #expect(replacement.id == lift.id)
        #expect(replacement.activityKind == .walk)
        #expect(change.before == lift)
        #expect(change.reason.contains("exceeded lift priority"))
        #expect(planner.canUndoLatestChange)
        #expect(try await repository.fetchMatches() == [match])

        await planner.undoRecovery(change)
        #expect(try await repository.fetchAll() == [lift])
    }

    @Test("A lower-priority requested activity leaves the planned lift intact")
    func requestedActivityYieldsToLiftByAgreedPriority() async throws {
        let repository = ActivityPlanRepository(file: nil)
        let source = InMemoryCalendarDataSource(status: .denied)
        let planner = CalendarPlanner(repository: repository, source: source)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        await planner.find(start: start, end: start + 3600, duration: 1800)
        let slot = try #require(planner.suggestion)
        let lift = PlannedActivityBlock(activityKind: .gym, startDate: slot.start, endDate: slot.end)
        try await repository.insert(lift)
        await planner.load()

        await planner.save(activity: .walk, requestedActivityPriority: 1, liftPriority: 2)

        #expect(try await repository.fetchAll() == [lift])
        #expect(try await repository.fetchChanges().isEmpty)
        #expect(planner.message.contains("Kept your lift"))
    }

    @Test("Conditioning requires approval and schedules locally within the chosen hours")
    func schedulesApprovedConditioningLocally() async throws {
        let repository = ActivityPlanRepository(file: nil)
        let source = InMemoryCalendarDataSource(status: .denied)
        let planner = CalendarPlanner(repository: repository, source: source)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start + 4 * 3600
        let goal = try ConditioningGoal(sessionsPerWeek: 2, durationMinutes: 30)

        await planner.scheduleConditioning(goal: goal, starting: start, ending: end)
        #expect(try await repository.fetchAll().isEmpty)
        let lift = PlannedActivityBlock(activityKind: .gym, startDate: start, endDate: start + 3600)
        try await repository.insert(lift)

        try await planner.scheduleConditioning(goal: goal.approved(), starting: start, ending: end)

        let plans = try await repository.fetchAll()
        let conditioning = plans.filter { $0.activityKind == .conditioning }
        #expect(conditioning.count == 8)
        #expect(conditioning.allSatisfy { $0.calendarEventId == nil })
        #expect(conditioning.allSatisfy { $0.startDate >= start && $0.endDate <= start + 28 * 86400 })
        #expect(conditioning.allSatisfy { $0.endDate <= lift.startDate || $0.startDate >= lift.endDate })
        #expect(planner.message.contains("not calendar bookings"))

        try await planner.scheduleConditioning(goal: goal.approved(), starting: start, ending: end)
        #expect(try await repository.fetchAll() == plans)
        #expect(planner.message.contains("already scheduled"))
    }
}
