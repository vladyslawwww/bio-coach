import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Concurrent and interrupted writes")
struct ConcurrentWriteTests {
    @Test("Concurrent writes across real path and symlink actors lose zero acknowledged updates")
    func concurrentActorsSharePerFileLock() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "spindle-lock-\(UUID().uuidString)", directoryHint: .isDirectory)
        let realDir = dir.appending(path: "real", directoryHint: .isDirectory)
        let linkDir = dir.appending(path: "link", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linkDir, withDestinationURL: realDir)
        defer { do { try FileManager.default.removeItem(at: dir) } catch {} }

        let actorA = WellnessRoutineRepository(file: realDir.appending(path: "shared-wellness.json"))
        let actorB = WellnessRoutineRepository(file: linkDir.appending(path: "shared-wellness.json"))
        let now = Date(timeIntervalSince1970: 1_735_300_000)

        for idx in 1 ... 20 {
            let coffee = try CaffeineIntakeLog(
                milligrams: 50, source: .espresso, loggedAt: now.addingTimeInterval(Double(idx))
            )
            let water = try WaterRoutine(bottleAmountMillilitres: 500 + idx, dailyBottleGoal: 2)
            async let logged: Void = actorA.update { $0.saveCaffeine(coffee) }
            async let goal: Void = actorB.update { $0.waterRoutine = water }
            _ = try await (logged, goal)
        }
        let finalSnap = try await actorA.snapshot()
        #expect(finalSnap.caffeineLogs.count == 20)
        #expect(finalSnap.waterRoutine.bottleAmountMillilitres == 520)
    }

    @Test("Batch exercise deletion and restore roll back cleanly when a multi-session write fails")
    @MainActor
    func batchDeleteAndRestoreRollbackAtomically() async throws {
        let now = Date(timeIntervalSince1970: 1_735_300_000)
        let setA = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 80,
            reps: 8,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let setB = try ExerciseSetLog(
            exerciseName: "Bench Press",
            loadKg: 85,
            reps: 6,
            rir: 1,
            mindMuscleConnection: 4,
            perceivedTension: 4
        )
        let s1 = WorkoutSession(startedAt: now, durationMinutes: 20, sets: [setA], isGymVisit: true)
        let s2 = WorkoutSession(
            startedAt: now.addingTimeInterval(600),
            durationMinutes: 20,
            sets: [setB],
            isGymVisit: true
        )
        let repo = FaultInjectingWorkoutRepository(initial: [s1, s2])
        let coordinator = TrainingSessionCoordinator(repository: repo)
        await coordinator.loadHistory()

        await repo.failDelete(onCall: 2)
        await #expect(throws: FaultInjectingWorkoutError.self) {
            _ = try await coordinator.deleteDirectSets([(s1.id, setA.id), (s2.id, setB.id)])
        }
        #expect(try await repo.fetchAll().count == 2)

        await repo.clearFaults()
        let removed = try await coordinator.deleteDirectSets([(s1.id, setA.id), (s2.id, setB.id)])
        #expect(removed.count == 2)
        #expect(try await repo.fetchAll().isEmpty)

        await repo.failUpsert(onCall: 2)
        await #expect(throws: FaultInjectingWorkoutError.self) {
            try await coordinator.restoreDirectSets(removed)
        }
        #expect(try await repo.fetchAll().isEmpty)
    }
}

private enum FaultInjectingWorkoutError: Error {
    case injectedFailure
}

private actor FaultInjectingWorkoutRepository: WorkoutSessionRepositoryProtocol {
    private var storage: [UUID: WorkoutSession]
    private var failDeleteCall: Int?
    private var failUpsertCall: Int?
    private var deleteCalls = 0
    private var upsertCalls = 0

    init(initial: [WorkoutSession]) {
        storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.id, $0) })
    }

    func failDelete(onCall call: Int) {
        deleteCalls = 0
        failDeleteCall = call
    }

    func failUpsert(onCall call: Int) {
        upsertCalls = 0
        failUpsertCall = call
    }

    func clearFaults() {
        failDeleteCall = nil
        failUpsertCall = nil
        deleteCalls = 0
        upsertCalls = 0
    }

    func upsert(_ session: WorkoutSession) async throws {
        upsertCalls += 1
        if failUpsertCall == upsertCalls {
            throw FaultInjectingWorkoutError.injectedFailure
        }
        storage[session.id] = session
    }

    func fetch(id: UUID) async throws -> WorkoutSession? {
        storage[id]
    }

    func fetchAll() async throws -> [WorkoutSession] {
        storage.values.sorted(by: WorkoutSession.chronologicalOrder)
    }

    func delete(id: UUID) async throws {
        deleteCalls += 1
        if failDeleteCall == deleteCalls {
            throw FaultInjectingWorkoutError.injectedFailure
        }
        storage.removeValue(forKey: id)
    }
}
