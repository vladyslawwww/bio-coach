import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Portable backup repository AC-1")
struct PortableBackupRepositoryTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("Synthetic stores reopen after import, photo choices are explicit, and retries merge once")
    func importsAndReopensFileBackedStores() async throws {
        let support = PortableBackupTestSupport(day: day)
        let root = try support.makeTemporaryDirectory(prefix: "portable-backup")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try await support.makeRepository(at: root.appending(path: "source"))
        let target = try await support.makeRepository(at: root.appending(path: "target"))
        let fixture = try await support.seedSource(source)

        let withPhotos = try await source.repository.exportData(
            includeProgressPhotos: true,
            includeExercisePhotos: true
        )
        let withoutPhotos = try await source.repository.exportData(
            includeProgressPhotos: false,
            includeExercisePhotos: false
        )
        let progressOnly = try await source.repository.exportData(
            includeProgressPhotos: true,
            includeExercisePhotos: false
        )
        let equipmentOnly = try await source.repository.exportData(
            includeProgressPhotos: false,
            includeExercisePhotos: true
        )
        try support.assertPhotoOptions(
            withPhotos: withPhotos,
            withoutPhotos: withoutPhotos,
            progressOnly: progressOnly,
            equipmentOnly: equipmentOnly
        )

        let newerLocal = try support.session(id: fixture.session.id, startedAt: day + 100, loadKg: 95)
        try await target.workouts.upsert(newerLocal)
        let firstConflicts = try await target.repository.merge(PortableBackup.decode(withPhotos))
        let retryConflicts = try await target.repository.merge(PortableBackup.decode(withPhotos))
        #expect(firstConflicts.isEmpty)
        #expect(retryConflicts.isEmpty)

        try await support.assertReopenedStores(target, fixture: fixture, newerLocal: newerLocal)

        let photoFreeTarget = try await support.makeRepository(at: root.appending(path: "photo-free"))
        let photoFreeConflicts = try await photoFreeTarget.repository
            .merge(PortableBackup.decode(withoutPhotos))
        #expect(photoFreeConflicts.isEmpty)
        #expect(try await MeasurementCheckInRepository(file: photoFreeTarget.measurementFile)
            .snapshot().checkIns.first?.progressPhotoIDs.isEmpty == true)
        #expect(try await FileTrainingPlanRepository(file: photoFreeTarget.trainingPlanFile)
            .load()?.venuePreferences?.venues.first?.machines?.first?.photoData == nil)
    }

    @Test("Divergent same-record edits remain local until the imported version is chosen")
    func leavesConflictLocalUntilResolved() async throws {
        let support = PortableBackupTestSupport(day: day)
        let root = try support.makeTemporaryDirectory(prefix: "portable-conflict")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try await support.makeRepository(at: root.appending(path: "source"))
        let target = try await support.makeRepository(at: root.appending(path: "target"))
        let id = support.fixedID(7)
        let imported = try support.session(id: id, startedAt: day, loadKg: 80)
        let local = try support.session(id: id, startedAt: day, loadKg: 90)
        try await source.workouts.upsert(imported)
        try await target.workouts.upsert(local)

        let backup = try await source.repository.exportBackup(
            includeProgressPhotos: false,
            includeExercisePhotos: false
        )
        let conflicts = try await target.repository.merge(backup)
        #expect(conflicts.map(\.imported.id) == ["workout:\(id.uuidString)"])
        #expect(try await target.workouts.fetch(id: id) == local)

        try await target.repository.useImportedVersion(of: #require(conflicts.first?.imported))
        #expect(try await FileWorkoutSessionRepository(file: target.workoutFile).fetch(id: id) == imported)
    }

    @Test("An overlapping restored plan waits for the user to choose the imported plan")
    func resolvesOverlappingPlansExplicitly() async throws {
        let support = PortableBackupTestSupport(day: day)
        let root = try support.makeTemporaryDirectory(prefix: "portable-overlap")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try await support.makeRepository(at: root.appending(path: "source"))
        let target = try await support.makeRepository(at: root.appending(path: "target"))
        let imported = PlannedActivityBlock(
            id: support.fixedID(9),
            activityKind: .gym,
            startDate: day + 10000,
            endDate: day + 13600,
            createdAt: day
        )
        let local = PlannedActivityBlock(
            id: support.fixedID(10),
            activityKind: .walk,
            startDate: day + 12000,
            endDate: day + 14000,
            createdAt: day
        )
        try await source.plans.insert(imported)
        try await target.plans.insert(local)

        let archive = try await source.repository.exportBackup(
            includeProgressPhotos: false,
            includeExercisePhotos: false
        )
        let conflicts = try await target.repository.merge(archive)
        #expect(conflicts.map(\.imported.id) == [imported.id.uuidString])
        #expect(try await target.plans.fetchAll() == [local])

        try await target.repository.useImportedVersion(of: #require(conflicts.first?.imported))
        #expect(try await ActivityPlanRepository(file: target.planFile).fetchAll() == [imported])
    }
}
