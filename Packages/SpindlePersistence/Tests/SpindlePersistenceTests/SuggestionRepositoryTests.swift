import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Suggestion storage")
struct SuggestionRepositoryTests {
    @Test("Starts empty and keeps what was saved, on disk and in memory", arguments: [true, false])
    func roundTrip(onDisk: Bool) async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString)/suggestions.json")
        let repository = SuggestionRepository(file: onDisk ? file : nil)
        #expect(try await repository.load() == SuggestionMemory())
        var memory = SuggestionMemory()
        memory.look(
            at: AdjustableSettings(routine: .standard, food: nil), now: Date(timeIntervalSince1970: 0)
        )
        try await repository.save(memory)
        #expect(try await repository.load() == memory)
        if onDisk {
            #expect(try await SuggestionRepository(file: file).load() == memory)
        }
    }
}
