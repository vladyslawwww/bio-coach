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
        let creatineID = try await seedWellnessBackupFixtures(in: sourceWellness, at: now)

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
        #expect(restored.allCaffeineLogs.count == 1)
        #expect(restored.effectiveCaffeinePolicy.dailyLimitMg == 275)
        #expect(restored.effectiveCaffeinePolicy.cutoffMinuteOfDay == 855)
    }

    private func seedWellnessBackupFixtures(
        in repo: WellnessRoutineRepository,
        at now: Date
    ) async throws -> UUID {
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
        try await repo.saveCaffeinePolicy(CaffeinePolicy(dailyLimitMg: 275, cutoffMinuteOfDay: 855))
        _ = try await repo.logCaffeine(
            milligrams: 130,
            source: .doubleEspresso,
            customSourceLabel: nil,
            loggedAt: now,
            notes: nil
        )
        return creatine.id
    }

    @Test("Concurrent writes across two actors sharing a backing file lose zero acknowledged updates")
    func concurrentActorsSharePerFileLock() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-lock-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: dir) } catch {} }

        let file = dir.appending(path: "shared-wellness.json")
        let actorA = WellnessRoutineRepository(file: file)
        let actorB = WellnessRoutineRepository(file: file)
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
