import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("BioCoachPersistence PlannedActivityRepository")
struct PlannedActivityRepositoryTests {
    private let baseDay = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeBlock(
        id: UUID = UUID(),
        kind: PlannedActivityKind = .gym,
        offsetHours: Double,
        durationMinutes: Double = 60
    ) throws -> PlannedActivityBlock {
        let start = baseDay.addingTimeInterval(offsetHours * 3600.0)
        let end = start.addingTimeInterval(durationMinutes * 60.0)
        return try PlannedActivityBlock(
            id: id,
            activityKind: kind,
            startDate: start,
            endDate: end,
            createdAt: baseDay
        )
    }

    private func makeTempStorageURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("biocoach-planned-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("planned-activities.json", isDirectory: false)
    }

    @Test("AC-2: Save, overlap rejection, repeat delete, replan after undo, and restore")
    func inMemorySaveDeleteRestoreAndOverlapInvariants() async throws {
        let repo = InMemoryPlannedActivityRepository()
        let blockA = try makeBlock(kind: .gym, offsetHours: 10, durationMinutes: 60)
        let overlapping = try makeBlock(kind: .walk, offsetHours: 10.5, durationMinutes: 30)
        let adjacent = try makeBlock(kind: .walk, offsetHours: 11, durationMinutes: 30)

        try await repo.save(blockA)
        #expect(try await repo.fetchAll() == [blockA])

        // Overlapping save must fail cleanly.
        await #expect(throws: PlannedActivityRepositoryError.overlappingBlock(existingId: blockA.id)) {
            try await repo.save(overlapping)
        }

        // Adjacent block touching endpoint succeeds.
        try await repo.save(adjacent)
        #expect(try await repo.fetchAll() == [blockA, adjacent])

        // Delete blockA and verify repeat delete throws .blockNotFound.
        let removed = try await repo.delete(id: blockA.id)
        #expect(removed == blockA)
        await #expect(throws: PlannedActivityRepositoryError.blockNotFound(blockA.id)) {
            _ = try await repo.delete(id: blockA.id)
        }

        // Replan after undo: save a replacement block overlapping blockA's old window.
        try await repo.save(overlapping)

        // Restoring deleted blockA must re-validate overlaps and fail against replacement block!
        await #expect(throws: PlannedActivityRepositoryError.overlappingBlock(existingId: overlapping.id)) {
            try await repo.restore(blockA)
        }

        // Delete overlapping replacement, then restore blockA succeeds.
        _ = try await repo.delete(id: overlapping.id)
        try await repo.restore(blockA)
        #expect(try await repo.fetchAll() == [blockA, adjacent])
    }

    @Test("AC-2: FilePlannedActivityRepository persists across relaunches and supports delete/restore")
    func fileRepositoryPersistsAcrossRelaunch() async throws {
        let url = makeTempStorageURL()
        defer {
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }

        let gym = try makeBlock(kind: .gym, offsetHours: 9, durationMinutes: 60)
        let mvs = try makeBlock(kind: .minimumViableSession, offsetHours: 15, durationMinutes: 15)

        // Launch 1: save two blocks
        do {
            let repo1 = FilePlannedActivityRepository(storageURL: url)
            try await repo1.save(gym)
            try await repo1.save(mvs)
        }

        // Launch 2: fresh instance reads persisted blocks from disk, deletes gym
        do {
            let repo2 = FilePlannedActivityRepository(storageURL: url)
            let loaded = try await repo2.fetchAll()
            #expect(loaded == [gym, mvs])

            let rangeLoaded = try await repo2.fetch(
                from: baseDay.addingTimeInterval(14 * 3600),
                to: baseDay.addingTimeInterval(16 * 3600)
            )
            #expect(rangeLoaded == [mvs])

            let deleted = try await repo2.delete(id: gym.id)
            #expect(deleted == gym)
        }

        // Launch 3: fresh instance sees only mvs, restores gym, verifies overlap check on relaunch
        do {
            let repo3 = FilePlannedActivityRepository(storageURL: url)
            #expect(try await repo3.fetchAll() == [mvs])

            try await repo3.restore(gym)
            #expect(try await repo3.fetchAll() == [gym, mvs])
        }
    }

    @Test("AC-2: Write failure rolls back cleanly without corrupting state")
    func writeAndReadFailuresSurfaceTypedErrorsWithoutCorruption() async throws {
        let memoryRepo = InMemoryPlannedActivityRepository()
        let block = try makeBlock(kind: .walk, offsetHours: 12, durationMinutes: 30)
        await memoryRepo.setWriteFailure("Disk full")

        await #expect(throws: PlannedActivityRepositoryError.storageWriteFailed("Disk full")) {
            try await memoryRepo.save(block)
        }
        await memoryRepo.setWriteFailure(nil)
        #expect(try await memoryRepo.fetchAll().isEmpty)

        // File repository whose parent path is a regular file fails writes cleanly without caching.
        let blockingFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("biocoach-file-blocker-\(UUID().uuidString)", isDirectory: false)
        try Data("blocker".utf8).write(to: blockingFile)
        defer {
            try? FileManager.default.removeItem(at: blockingFile)
        }

        let failingFileRepo = FilePlannedActivityRepository(
            storageURL: blockingFile.appendingPathComponent("planned.json", isDirectory: false)
        )
        var didThrowWriteError = false
        do {
            try await failingFileRepo.save(block)
        } catch let error as PlannedActivityRepositoryError {
            if case .storageWriteFailed = error {
                didThrowWriteError = true
            }
        }
        #expect(didThrowWriteError)
        #expect(try await failingFileRepo.fetchAll().isEmpty)
    }

    @Test("AC-2: Corrupt JSON file surfaces typed storageReadFailed error")
    func corruptStorageFileThrowsTypedReadError() async throws {
        let corruptFile = makeTempStorageURL()
        try FileManager.default.createDirectory(
            at: corruptFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{not-valid-json".utf8).write(to: corruptFile)
        defer {
            try? FileManager.default.removeItem(at: corruptFile.deletingLastPathComponent())
        }
        let corruptRepo = FilePlannedActivityRepository(storageURL: corruptFile)
        var didThrowReadError = false
        do {
            _ = try await corruptRepo.fetchAll()
        } catch let error as PlannedActivityRepositoryError {
            if case .storageReadFailed = error {
                didThrowReadError = true
            }
        }
        #expect(didThrowReadError)
    }
}
