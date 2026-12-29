import BioCoachAnalytics
import Testing

@Suite("AC-7 OpenIPF verified competition results")
struct CompetitionArchiveTests {
    @Test("A published full-power result compares only matching tested raw entries, preserving ties")
    func archiveCounts() async throws {
        let archive = try await CompetitionArchive.load()
        #expect(archive.entries.count == 25035)
        let result = try #require(archive.entries.first {
            $0.date == "2025-01-03" && $0.meet == "BVDK KSV Frankfurt Winter Cup"
                && $0.age == 26 && $0.weight == 92.5 && $0.bench == 160
        })
        #expect(archive.entry(reference: "a3d94123-1") == result)
        #expect(archive.entry(reference: "older-1") == nil)
        #expect(archive.entry(reference: "a3d94123-0") == nil)
        #expect(archive.entry(reference: "a3d94123-25036") == nil)
        #expect(archive.reference(for: result) == "a3d94123-1")
        let bench = try #require(archive.placement(of: result, lift: .bench))
        #expect(bench.sample == 1487)
        #expect(bench.below == 1073)
        #expect(bench.equal == 64)
        #expect(archive.placement(of: result, lift: .squat)?.below == 1157)
        #expect(archive.placement(of: result, lift: .deadlift)?.below == 1332)
    }

    @Test("No rank for a missing selection or sparse class")
    func suppressUnsupported() async throws {
        let archive = try await CompetitionArchive.load()
        let result = try #require(archive.entries.first {
            $0.date == "2025-03-07" && $0.category == "76+" && $0.age == 21 && $0.weight == 94.35
        })
        #expect(archive.placement(of: result, lift: .bench) == nil)
        #expect(archive.placement(of: nil, lift: .bench) == nil)
        let justUnderThreshold = try #require(archive.entries.first {
            $0.sex == "F" && $0.band == "18-19" && $0.category == "57"
        })
        #expect(archive.placement(of: justUnderThreshold, lift: .bench) == nil)
        let justOverThreshold = try #require(archive.entries.first {
            $0.sex == "F" && $0.band == "40-44" && $0.category == "84+"
        })
        #expect(archive.placement(of: justOverThreshold, lift: .bench)?.sample == 101)
    }
}
