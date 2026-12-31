import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

struct CoachHealthRecordRepositoryTests {
    @Test("Undo cannot overwrite a later edit to an outcome")
    func staleUndoIsRejected() async throws {
        let repository = CoachHealthRecordRepository(file: nil)
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let initial = try CoachHealthRecord(id: id, category: .outcome, name: "Reminder", recordedAt: date)
        let updated = try CoachHealthRecord(
            id: id,
            category: .outcome,
            name: initial.name,
            recordedAt: date,
            adherence: CoachHealthRecord.Adherence(completed: 4, planned: 5)
        )
        #expect(try await repository.replace(id: id, expected: nil, with: initial))
        #expect(try await repository.replace(id: id, expected: initial, with: updated))
        #expect(try await repository.replace(id: id, expected: initial, with: nil) == false)
        #expect(try await repository.records() == [updated])
        #expect(try await repository.replace(id: id, expected: updated, with: nil))
        #expect(try await repository.records().isEmpty)
    }
}
