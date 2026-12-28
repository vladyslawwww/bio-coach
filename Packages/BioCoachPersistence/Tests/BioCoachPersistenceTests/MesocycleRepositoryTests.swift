import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Mesocycle local persistence")
struct MesocycleRepositoryTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    @Test("FAC-2: FileMesocycleRepository saves, reloads, and clears a mesocycle cleanly")
    func fileRoundtripAndClear() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "biocoach-meso-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "mesocycle.json")
        let repo = FileMesocycleRepository(file: file)

        #expect(try await repo.load() == nil)

        let plan = MesocycleEngine.buildPlan(
            template: .upperLower4x,
            totalWeeks: 5,
            focusMuscles: [.chest, .sideDelts],
            createdAt: fixedDate
        )
        try await repo.save(plan)
        let loaded = try await repo.load()
        #expect(loaded == plan)

        try await repo.save(nil)
        #expect(try await repo.load() == nil)
    }

    @Test("FAC-2: InMemoryMesocycleRepository stores and clears plan deterministically")
    func inMemoryRoundtrip() async throws {
        let repo = InMemoryMesocycleRepository()
        let plan = MesocycleEngine.buildPlan(template: .adhdMVS3x, createdAt: fixedDate)
        try await repo.save(plan)
        #expect(try await repo.load() == plan)
        try await repo.save(nil)
        #expect(try await repo.load() == nil)
    }
}
