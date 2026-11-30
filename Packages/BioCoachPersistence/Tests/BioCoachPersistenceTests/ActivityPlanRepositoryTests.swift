import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Local activity plans")
struct ActivityPlanRepositoryTests {
    @Test("Activity matches and their Apple Health provenance survive repository reopen")
    func persistsActivityMatches() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .walk, startDate: day, endDate: day + 3600)
        let activityID = fixedID(8)
        let match = ActivityMatch(
            id: activityID,
            activityID: activityID,
            source: .appleHealth,
            outcome: .matched(planID: plan.id),
            wasCorrected: true
        )
        let repo = ActivityPlanRepository(file: file)
        try await repo.insert(plan)
        try await repo.saveMatches([match])
        #expect(try await ActivityPlanRepository(file: file).fetchMatches() == [match])
        try FileManager.default.removeItem(at: file)
    }

    @Test("AC-2: An overlapping plan cannot be restored after its slot has been filled")
    func refusesOverlappingRestore() async throws {
        let repo = ActivityPlanRepository(file: nil)
        let start = Date(timeIntervalSince1970: 0)
        let first = PlannedActivityBlock(activityKind: .gym, startDate: start, endDate: start + 3600)
        let replacement = PlannedActivityBlock(
            activityKind: .walk,
            startDate: start + 1800,
            endDate: start + 2700
        )
        try await repo.insert(first)
        try await repo.delete(id: first.id)
        try await repo.insert(replacement)

        await #expect(throws: ActivityPlanConflict.self) {
            try await repo.insert(first)
        }
        #expect(try await repo.fetchAll() == [replacement])

        try await repo.delete(id: replacement.id)
        try await repo.insert(first)
        #expect(try await repo.fetchAll() == [first])
    }

    @Test("Adjacent plans survive a repository reopen")
    func reopensPersistedPlans() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let repo = ActivityPlanRepository(file: file)
        let day = Date(timeIntervalSince1970: 0)
        let first = PlannedActivityBlock(activityKind: .walk, startDate: day, endDate: day + 900)
        let second = PlannedActivityBlock(activityKind: .gym, startDate: day + 900, endDate: day + 4500)
        try await repo.insert(first)
        try await repo.insert(second)
        #expect(try await ActivityPlanRepository(file: file).fetchAll() == [first, second])
        try FileManager.default.removeItem(at: file)
    }

    @Test("Recovery writes preserve legacy saved plans when the file format changes")
    func migratesLegacyPlanArrayOnWrite() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "legacy-activity-plans-\(UUID().uuidString).json")
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        try JSONEncoder().encode([plan]).write(to: file)
        let moved = plan.rescheduled(by: 7200)
        let change = revision(
            plan,
            after: moved,
            reason: "A later opening fits.",
            changedAt: day + 7200,
            id: fixedID(9)
        )

        try await ActivityPlanRepository(file: file).apply(change)

        let reopened = ActivityPlanRepository(file: file)
        #expect(try await reopened.fetchAll() == [moved])
        #expect(try await reopened.fetchChanges() == [change])
        try FileManager.default.removeItem(at: file)
    }

    @Test("AC-1 keeps the latest explained recovery change and moved plan after reopen")
    func recoveryChangeReopens() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "activity-recovery-\(UUID().uuidString).json")
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        try await ActivityPlanRepository(file: file).insert(plan)
        let change = try await ActivityPlanRepository(file: file).apply(revision(
            plan,
            after: plan.rescheduled(by: 7200),
            reason: "The original time no longer fit.",
            changedAt: day + 7200,
            id: fixedID(1)
        ))

        let reopened = ActivityPlanRepository(file: file)
        #expect(try await reopened.fetchAll().first?.startDate == day + 7200)
        #expect(try await reopened.fetchChanges().last == change)
        try FileManager.default.removeItem(at: file)
    }

    @Test("AC-1 rejects undo after a newer conflicting replan")
    func staleRecoveryUndoIsRejected() async throws {
        let repo = ActivityPlanRepository(file: nil)
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        try await repo.insert(plan)
        let firstAfter = plan.rescheduled(by: 7200)
        let first = try await repo.apply(revision(
            plan,
            after: firstAfter,
            reason: "The first slot no longer fit.",
            changedAt: day + 7200,
            id: fixedID(1)
        ))
        _ = try await repo.apply(revision(
            firstAfter,
            after: firstAfter.rescheduled(by: 3600),
            reason: "A newer saved plan took priority.",
            changedAt: day + 10800,
            id: fixedID(2)
        ))

        await #expect(throws: ActivityPlanConflict.self) {
            try await repo.undo(changeID: first.id, changedAt: day + 10900)
        }
        #expect(try await repo.fetchAll().first?.startDate == day + 10800)
    }

    @Test("AC-1 rescheduling a missed plan leaves the recorded workout outcome unchanged")
    func recoveryPreservesWorkoutOutcome() async throws {
        let repo = ActivityPlanRepository(file: nil)
        let sessions = InMemoryWorkoutSessionRepository()
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        let outcome = WorkoutSession(
            id: fixedID(3),
            startedAt: day + 1800,
            durationMinutes: 32,
            sets: [],
            isShortened: true
        )
        try await repo.insert(plan)
        try await sessions.upsert(outcome)
        _ = try await repo.apply(revision(
            plan,
            after: plan.rescheduled(by: 7200),
            reason: "Move the missed plan to a later opening.",
            changedAt: day + 7200,
            id: fixedID(4)
        ))

        #expect(try await sessions.fetch(id: outcome.id) == outcome)
    }

    @Test("AC-1 restores an unchanged missed plan when undo is still applicable")
    func applicableRecoveryUndoRestoresPlan() async throws {
        let repo = ActivityPlanRepository(file: nil)
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        try await repo.insert(plan)
        let change = try await repo.apply(revision(
            plan,
            after: plan.rescheduled(by: 7200),
            reason: "The original time no longer fit.",
            changedAt: day + 7200,
            id: fixedID(1)
        ))

        _ = try await repo.undo(changeID: change.id, changedAt: day + 7300)

        #expect(try await repo.fetchAll() == [plan])
    }

    @Test("AC-1 rest closes a missed plan and a current undo restores it")
    func restChoiceCanBeUndone() async throws {
        let repo = ActivityPlanRepository(file: nil)
        let day = Date(timeIntervalSince1970: 0)
        let plan = PlannedActivityBlock(activityKind: .gym, startDate: day, endDate: day + 3600)
        try await repo.insert(plan)
        let restChange = revision(
            plan,
            after: nil,
            reason: "No saved session fits; rest remains available.",
            changedAt: day + 7200,
            id: fixedID(5)
        )
        try await repo.apply(restChange)

        #expect(try await repo.fetchAll().isEmpty)
        _ = try await repo.undo(changeID: restChange.id, changedAt: day + 7300)
        #expect(try await repo.fetchAll() == [plan])
    }

    private func fixedID(_ value: UInt8) -> UUID {
        let bytes: uuid_t = (value, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        return UUID(uuid: bytes)
    }

    private func revision(
        _ before: PlannedActivityBlock,
        after: PlannedActivityBlock?,
        reason: String,
        changedAt: Date,
        id: UUID
    ) -> ActivityPlanChange {
        ActivityPlanChange(
            id: id,
            planID: before.id,
            before: before,
            after: after,
            reason: reason,
            changedAt: changedAt
        )
    }
}
