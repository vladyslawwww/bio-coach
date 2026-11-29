import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("BioCoachPersistence FilePlannedActivityRepository Corruption & Precision Tests")
struct FilePlannedActivityRepositoryEdgeTests {
    private func makeTempStorageURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("biocoach-planned-edge-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("planned-activities.json", isDirectory: false)
    }

    private func writeJSON(_ raw: String, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(raw.utf8).write(to: url)
    }

    private func expectsStorageReadFailed(at url: URL) async -> Bool {
        let repo = FilePlannedActivityRepository(storageURL: url)
        do {
            _ = try await repo.fetchAll()
            return false
        } catch let error as PlannedActivityRepositoryError {
            if case .storageReadFailed = error {
                return true
            }
            return false
        } catch {
            return false
        }
    }

    @Test("AC-2: Duplicate IDs in valid JSON file throw typed storageReadFailed without trapping")
    func duplicateIdsInValidJSONThrowTypedReadError() async throws {
        let url = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let sharedId = "11111111-2222-3333-4444-555555555555"
        try writeJSON(
            """
            [
              {
                "id": "\(sharedId)",
                "activityKind": "gym",
                "startDate": "2025-10-09T09:00:00.000Z",
                "endDate": "2025-10-09T10:00:00.000Z",
                "createdAt": "2025-10-09T08:00:00.000Z"
              },
              {
                "id": "\(sharedId)",
                "activityKind": "walk",
                "startDate": "2025-10-09T14:00:00.000Z",
                "endDate": "2025-10-09T14:30:00.000Z",
                "createdAt": "2025-10-09T08:00:00.000Z"
              }
            ]
            """,
            to: url
        )
        #expect(await expectsStorageReadFailed(at: url))
    }

    @Test("AC-2: Overlapping blocks in valid JSON file throw typed storageReadFailed")
    func overlappingBlocksInValidJSONThrowTypedReadError() async throws {
        let url = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeJSON(
            """
            [
              {
                "id": "11111111-2222-3333-4444-555555555551",
                "activityKind": "gym",
                "startDate": "2025-10-09T09:00:00.000Z",
                "endDate": "2025-10-09T10:00:00.000Z",
                "createdAt": "2025-10-09T08:00:00.000Z"
              },
              {
                "id": "11111111-2222-3333-4444-555555555552",
                "activityKind": "walk",
                "startDate": "2025-10-09T09:30:00.000Z",
                "endDate": "2025-10-09T10:30:00.000Z",
                "createdAt": "2025-10-09T08:00:00.000Z"
              }
            ]
            """,
            to: url
        )
        #expect(await expectsStorageReadFailed(at: url))
    }

    @Test("AC-2: Subsecond timestamps survive disk relaunch with exact equality")
    func subsecondTimestampsSurviveDiskRoundTrip() async throws {
        let url = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let start = Date(timeIntervalSince1970: 1_760_000_000.25)
        let end = Date(timeIntervalSince1970: 1_760_000_000.75)
        let createdAt = Date(timeIntervalSince1970: 1_760_000_000.125)
        let block = try PlannedActivityBlock(
            activityKind: .walk,
            startDate: start,
            endDate: end,
            createdAt: createdAt
        )

        let writer = FilePlannedActivityRepository(storageURL: url)
        try await writer.save(block)

        let reader = FilePlannedActivityRepository(storageURL: url)
        let loaded = try await reader.fetchAll()
        #expect(loaded == [block])
        #expect(loaded.first?.startDate == start)
        #expect(loaded.first?.endDate == end)
        #expect(loaded.first?.createdAt == createdAt)
    }

    @Test("AC-2: Microsecond timestamps remain lossless in new JSON writes")
    func microsecondTimestampsRemainLossless() async throws {
        let url = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let start = Date(timeIntervalSince1970: 1_760_000_000.0001)
        let end = Date(timeIntervalSince1970: 1_760_000_000.0002)
        let block = try PlannedActivityBlock(
            activityKind: .gym,
            startDate: start,
            endDate: end,
            createdAt: start
        )

        try await FilePlannedActivityRepository(storageURL: url).save(block)
        let raw = try String(contentsOf: url, encoding: .utf8)
        #expect(!raw.contains("\"2025-"))

        let loaded = try await FilePlannedActivityRepository(storageURL: url).fetchAll()
        #expect(loaded == [block])
        #expect(loaded.first?.startDate == start)
        #expect(loaded.first?.endDate == end)
    }

    @Test("AC-2: Legacy whole-second ISO 8601 JSON files still decode cleanly")
    func legacyWholeSecondISO8601DecodesCleanly() async throws {
        let url = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try writeJSON(
            """
            [
              {
                "id": "22222222-3333-4444-5555-666666666666",
                "activityKind": "gym",
                "startDate": "2025-10-09T09:00:00Z",
                "endDate": "2025-10-09T10:00:00Z",
                "createdAt": "2025-10-09T08:00:00Z"
              }
            ]
            """,
            to: url
        )
        let repo = FilePlannedActivityRepository(storageURL: url)
        let loaded = try await repo.fetchAll()
        #expect(loaded.count == 1)
        #expect(loaded.first?.activityKind == .gym)
        #expect(loaded.first?.durationMinutes == 60)
    }
}
