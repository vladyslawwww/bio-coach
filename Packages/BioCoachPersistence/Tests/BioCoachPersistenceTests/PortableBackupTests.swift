import BioCoachPersistence
import Foundation
import Testing

@Suite("Portable backup AC-1")
struct PortableBackupTests {
    private let stamp = Date(timeIntervalSince1970: 1_760_000_000)

    private func record(
        _ id: String,
        category: PortableBackup.Category = .plans,
        revision: Int = 1,
        name: String = "Plan"
    ) throws -> PortableBackup.Record {
        try PortableBackup.Record(
            id: id,
            category: category,
            revision: revision,
            updatedAt: stamp,
            fields: ["name": name]
        )
    }

    @Test("round trip explicitly includes each photo class only when selected")
    func photoOptions() throws {
        let profile = try PortableBackup.Record(
            id: "profile",
            category: .logs,
            revision: 1,
            updatedAt: stamp,
            fields: ["payload": "session"],
            photos: [.progress: Data([
                1,
                2,
                3,
            ])]
        )
        let exercise = try PortableBackup.Record(
            id: "squat",
            category: .exercises,
            revision: 1,
            updatedAt: stamp,
            fields: ["payload": "exercise"],
            photos: [.exercise: Data([
                4,
                5,
            ])]
        )
        let backup = try PortableBackup(records: [profile, exercise])
        let withoutPhotos = try PortableBackup.decode(backup.encoded(
            includeProfilePhotos: false,
            includeExercisePhotos: false
        ))
        let withPhotos = try PortableBackup.decode(backup.encoded(
            includeProfilePhotos: true,
            includeExercisePhotos: true
        ))
        #expect(withoutPhotos.records.allSatisfy { $0.photos.isEmpty })
        #expect(withPhotos.records.first(where: { $0.id == "profile" })?.photos[.progress] == Data([1, 2, 3]))
        #expect(withPhotos.records.first(where: { $0.id == "squat" })?.photos[.exercise] == Data([4, 5]))
    }

    @Test("unknown credential and permission fields cannot enter the archive")
    func rejectsSensitiveFields() throws {
        #expect(throws: PortableBackupError.self) {
            try PortableBackup.Record(
                id: "provider",
                category: .settings,
                revision: 1,
                updatedAt: stamp,
                fields: ["apiKey": "secret", "healthGrant": "true"]
            )
        }
    }

    @Test("reimport is idempotent, newer local data wins, and divergent edits keep local usable")
    func mergePreservesNewerAndReportsConflict() throws {
        let duplicate = try record("same", revision: 1)
        let newerLocal = try record("newer", revision: 3, name: "Current")
        let conflictingLocal = try record("conflict", revision: 2, name: "Local")
        let backup = try PortableBackup(records: [
            duplicate,
            record("newer", revision: 2),
            record("conflict", revision: 2, name: "Imported"),
            record("missing"),
        ])
        let local = [duplicate, newerLocal, conflictingLocal]
        let firstMerge = try backup.merging(into: local)
        let secondMerge = try backup.merging(into: firstMerge.records)
        #expect(firstMerge.records.count == 4)
        #expect(secondMerge.records == firstMerge.records)
        #expect(firstMerge.records.first(where: { $0.id == "newer" }) == newerLocal)
        #expect(firstMerge.records.first(where: { $0.id == "conflict" }) == conflictingLocal)
        #expect(firstMerge.conflicts.map(\.imported.id) == ["conflict"])
        #expect(firstMerge.conflicts.first?.local == conflictingLocal)
    }
}
