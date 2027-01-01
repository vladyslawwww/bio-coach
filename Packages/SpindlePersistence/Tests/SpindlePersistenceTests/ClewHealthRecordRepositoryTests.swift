import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

struct ClewHealthRecordRepositoryTests {
    @Test("Undo cannot overwrite a later edit to an outcome")
    func staleUndoIsRejected() async throws {
        let repository = ClewHealthRecordRepository(file: nil)
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let initial = try ClewHealthRecord(id: id, category: .outcome, name: "Reminder", recordedAt: date)
        let updated = try ClewHealthRecord(
            id: id,
            category: .outcome,
            name: initial.name,
            recordedAt: date,
            adherence: ClewHealthRecord.Adherence(completed: 4, planned: 5)
        )
        #expect(try await repository.replace(id: id, expected: nil, with: initial))
        #expect(try await repository.replace(id: id, expected: initial, with: updated))
        #expect(try await repository.replace(id: id, expected: initial, with: nil) == false)
        #expect(try await repository.records() == [updated])
        #expect(try await repository.replace(id: id, expected: updated, with: nil))
        #expect(try await repository.records().isEmpty)
    }
}
