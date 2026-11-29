import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Local activity plans")
struct ActivityPlanRepositoryTests {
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
}
