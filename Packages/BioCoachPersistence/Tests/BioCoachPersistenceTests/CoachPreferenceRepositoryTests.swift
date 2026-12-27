import BioCoachPersistence
import Foundation
import Testing

@Suite("Local Coach preferences")
struct CoachPreferenceRepositoryTests {
    @Test("Repeated choices persist as a provisional preference and corrections reject stale undo")
    func provisionalCorrectionAndUndo() async throws {
        let store = CoachPreferenceRepository(file: nil)
        for _ in 0 ..< 3 {
            _ = try await store.recordChoice(minuteOfDay: 600)
        }
        let inferred = try await store.fetch()
        #expect(inferred.inferredMinuteOfDay == 600)
        #expect(inferred.confirmedMinuteOfDay == nil)

        let undo = try #require(try await store.correct(minuteOfDay: 660))
        #expect(try await store.fetch().preferredMinuteOfDay == 660)
        let secondUndo = try #require(try await store.correct(minuteOfDay: 720))
        #expect(try await store.fetch().preferredMinuteOfDay == 720)
        #expect(try await store.undo(undo) == false)
        #expect(try await store.fetch().preferredMinuteOfDay == 720)
        #expect(try await store.undo(secondUndo) == true)
        #expect(try await store.fetch().preferredMinuteOfDay == 660)
    }

    @Test("A user can confirm an inferred value before it is binding")
    func confirmsInferenceExplicitly() async throws {
        let store = CoachPreferenceRepository(file: nil)
        for _ in 0 ..< 3 {
            _ = try await store.recordChoice(minuteOfDay: 540)
        }
        #expect(try await store.fetch().isProvisional)
        let confirmed = try await store.confirmInference()
        #expect(confirmed.confirmedMinuteOfDay == 540)
        #expect(confirmed.isProvisional == false)
    }

    @Test("Saved preferences reopen from their local file")
    func persistsChoices() async throws {
        let file = FileManager.default.temporaryDirectory
            .appending(path: "coach-preference-\(UUID().uuidString).json")
        let store = CoachPreferenceRepository(file: file)
        for _ in 0 ..< 3 {
            _ = try await store.recordChoice(minuteOfDay: 540)
        }
        #expect(try await CoachPreferenceRepository(file: file).fetch().preferredMinuteOfDay == 540)
        try FileManager.default.removeItem(at: file)
    }
}
