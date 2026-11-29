import BioCoachPersistence
import Foundation
import Testing

@Suite("Resumable intake drafts")
struct IntakeDraftStoreTests {
    @Test("AC-1: A reopened draft resumes at its first unanswered question")
    func resumesAfterPartialAnswers() async throws {
        let file = try makeFileURL()
        let profileID = "synthetic-profile-one"
        let store = IntakeDraftStore(file: file)

        try await store.save("Build strength", for: .goals, profileID: profileID)
        try await store.save("Three evenings", for: .schedule, profileID: profileID)

        let reopened = try await IntakeDraftStore(file: file).load(profileID: profileID)
        #expect(reopened.answer(for: .goals) == "Build strength")
        #expect(reopened.nextUnansweredQuestion == .equipment)
        #expect(!reopened.isComplete)
        try removeTemporaryDirectory(for: file)
    }

    @Test("AC-1: Editing an earlier answer keeps later answers")
    func revisesEarlierAnswer() async throws {
        let store = IntakeDraftStore(file: nil)
        let profileID = "synthetic-profile-edit"
        try await store.save("Build strength", for: .goals, profileID: profileID)
        try await store.save("Three evenings", for: .schedule, profileID: profileID)
        try await store.save("Dumbbells", for: .equipment, profileID: profileID)

        try await store.save("Improve mobility", for: .goals, profileID: profileID)
        let revised = try await store.load(profileID: profileID)
        #expect(revised.answer(for: .goals) == "Improve mobility")
        #expect(revised.answer(for: .schedule) == "Three evenings")
        #expect(revised.nextUnansweredQuestion == .constraints)
    }

    @Test("AC-1: Synthetic profiles retain separate preferences")
    func isolatesProfiles() async throws {
        let file = try makeFileURL()
        let store = IntakeDraftStore(file: file)
        try await store.save("Strength", for: .goals, profileID: "synthetic-profile-a")
        try await store.save("More energy", for: .goals, profileID: "synthetic-profile-b")

        let reopened = IntakeDraftStore(file: file)
        let first = try await reopened.load(profileID: "synthetic-profile-a")
        let second = try await reopened.load(profileID: "synthetic-profile-b")
        #expect(first.answer(for: .goals) == "Strength")
        #expect(second.answer(for: .goals) == "More energy")
        #expect(first.nextUnansweredQuestion == .schedule)
        #expect(second.nextUnansweredQuestion == .schedule)
        try removeTemporaryDirectory(for: file)
    }

    @Test("AC-1: Blank answers remain unanswered and deleting a draft is profile-scoped")
    func blankAnswerAndScopedDelete() async throws {
        let store = IntakeDraftStore(file: nil)
        try await store.save("   ", for: .goals, profileID: "synthetic-profile-a")
        try await store.save("Sleep better", for: .goals, profileID: "synthetic-profile-b")

        let blank = try await store.load(profileID: "synthetic-profile-a")
        #expect(blank.nextUnansweredQuestion == .goals)
        try await store.delete(profileID: "synthetic-profile-a")

        let deleted = try await store.load(profileID: "synthetic-profile-a")
        let retained = try await store.load(profileID: "synthetic-profile-b")
        #expect(deleted.answer(for: .goals) == nil)
        #expect(retained.answer(for: .goals) == "Sleep better")
    }

    @Test("AC-1: Two stores sharing an archive preserve concurrent answers")
    func concurrentStores() async throws {
        let file = try makeFileURL()
        let first = IntakeDraftStore(file: file)
        let second = IntakeDraftStore(file: file)
        async let firstSave: Void = first.save("Strength", for: .goals, profileID: "first")
        async let secondSave: Void = second.save("Mobility", for: .goals, profileID: "second")
        _ = try await (firstSave, secondSave)

        let reopened = IntakeDraftStore(file: file)
        #expect(try await reopened.load(profileID: "first").answer(for: .goals) == "Strength")
        #expect(try await reopened.load(profileID: "second").answer(for: .goals) == "Mobility")
        try removeTemporaryDirectory(for: file)
    }

    @Test("AC-1: Continuing after completion persists for the selected profile")
    func persistsContinuation() async throws {
        let file = try makeFileURL()
        let store = IntakeDraftStore(file: file)
        for question in IntakeQuestion.allCases {
            try await store.save("Synthetic response", for: question, profileID: "first")
        }
        try await store.complete(profileID: "first")

        let reopened = IntakeDraftStore(file: file)
        #expect(try await reopened.load(profileID: "first").hasContinued)
        #expect(try await !reopened.load(profileID: "second").hasContinued)
        try removeTemporaryDirectory(for: file)
    }

    private func makeFileURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "intake.json")
    }

    private func removeTemporaryDirectory(for file: URL) throws {
        try FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
}
