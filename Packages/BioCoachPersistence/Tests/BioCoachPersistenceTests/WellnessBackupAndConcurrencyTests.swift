import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Wellness Backup & Concurrency Regressions")
struct WellnessBackupAndConcurrencyTests {
    @Test("Portable backup round-trips full supplement stack, caffeine logs, policy, and water goal")
    func portableBackupPreservesFullWellnessState() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-backup-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: dir) } catch {} }

        let sourceWellness = WellnessRoutineRepository(file: dir.appending(path: "src-wellness.json"))
        let now = Date(timeIntervalSince1970: 1_735_300_000)
        let (creatineID, magnesiumID) = try await seedWellnessBackupFixtures(in: sourceWellness, at: now)

        let sourceBackup = makeBackupRepository(wellness: sourceWellness, root: dir.appending(path: "src"))
        let archive = try await sourceBackup.exportBackup(
            includeProgressPhotos: false,
            includeExercisePhotos: false
        )

        let destWellness = WellnessRoutineRepository(file: dir.appending(path: "dst-wellness.json"))
        let destBackup = makeBackupRepository(wellness: destWellness, root: dir.appending(path: "dst"))
        _ = try await destBackup.merge(archive)

        let restored = try await destWellness.snapshot()
        #expect(restored.waterRoutine?.dailyBottleGoal == 4)
        #expect(restored.allSupplements.count == 2)
        #expect(restored.allSupplements.first { $0.id == creatineID }?.amount == "7")
        #expect(restored.activeSupplementSchedule?.id == magnesiumID)
        #expect(restored.allCaffeineLogs.count == 1)
        #expect(restored.effectiveCaffeinePolicy.dailyLimitMg == 275)
        #expect(restored.effectiveCaffeinePolicy.cutoffMinuteOfDay == 855)
    }

    private func seedWellnessBackupFixtures(
        in repo: WellnessRoutineRepository,
        at now: Date
    ) async throws -> (creatineID: UUID, magnesiumID: UUID) {
        let creatine = try SupplementSchedule(
            name: "Creatine",
            amount: "5",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        )
        let magnesium = try SupplementSchedule(
            name: "Magnesium",
            amount: "400",
            unit: "mg",
            scheduledMinuteOfDay: 1290,
            timingSlot: .evening
        )
        _ = try await repo.configureWaterGoal(bottleAmountMillilitres: 750, dailyBottleGoal: 4)
        try await repo.saveSupplementStackItem(creatine)
        try await repo.saveSupplementStackItem(magnesium)
        try await repo.saveSupplementSchedule(SupplementSchedule(
            id: creatine.id,
            name: "Creatine",
            amount: "7",
            unit: "g",
            scheduledMinuteOfDay: 480,
            timingSlot: .morning
        ))
        try await repo.saveSupplementSchedule(magnesium)
        try await repo.saveCaffeinePolicy(CaffeinePolicy(dailyLimitMg: 275, cutoffMinuteOfDay: 855))
        _ = try await repo.logCaffeine(
            milligrams: 130,
            source: .doubleEspresso,
            customSourceLabel: nil,
            loggedAt: now,
            notes: nil
        )
        return (creatine.id, magnesium.id)
    }

    @Test("Concurrent writes across real path and symlink actors lose zero acknowledged updates")
    func concurrentActorsSharePerFileLock() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-lock-\(UUID().uuidString)", directoryHint: .isDirectory)
        let realDir = dir.appending(path: "real", directoryHint: .isDirectory)
        let linkDir = dir.appending(path: "link", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linkDir, withDestinationURL: realDir)
        defer { do { try FileManager.default.removeItem(at: dir) } catch {} }

        let actorA = WellnessRoutineRepository(file: realDir.appending(path: "shared-wellness.json"))
        let actorB = WellnessRoutineRepository(file: linkDir.appending(path: "shared-wellness.json"))
        let now = Date(timeIntervalSince1970: 1_735_300_000)

        for idx in 1 ... 20 {
            async let caf = actorA.logCaffeine(
                milligrams: 50,
                source: .espresso,
                customSourceLabel: nil,
                loggedAt: now.addingTimeInterval(Double(idx)),
                notes: nil
            )
            async let goal = actorB.configureWaterGoal(bottleAmountMillilitres: 500 + idx, dailyBottleGoal: 2)
            _ = try await (caf, goal)
        }
        let finalSnap = try await actorA.snapshot()
        #expect(finalSnap.allCaffeineLogs.count == 20)
        #expect(finalSnap.waterRoutine != nil)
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

    private func makeBackupRepository(
        wellness: WellnessRoutineRepository,
        root: URL
    ) -> PortableBackupRepository {
        PortableBackupRepository(
            healthSnapshots: InMemoryHealthSnapshotRepository(),
            workouts: FileWorkoutSessionRepository(file: root.appending(path: "workouts.json")),
            plans: ActivityPlanRepository(file: root.appending(path: "plans.json")),
            trainingPlan: FileTrainingPlanRepository(file: root.appending(path: "plan.json")),
            starterWeeks: FileStarterWeekRepository(file: root.appending(path: "starter.json")),
            intake: IntakeDraftStore(file: root.appending(path: "intake.json")),
            coachPreferences: CoachPreferenceRepository(file: root.appending(path: "coach.json")),
            wellness: wellness,
            measurements: MeasurementCheckInRepository(file: root.appending(path: "measurements.json")),
            progressPhotos: LocalProgressPhotoStore(directory: root.appending(path: "photos")),
            userSettings: PortableUserSettingsStore(suiteName: "biocoach.test.\(UUID().uuidString)")
        )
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
