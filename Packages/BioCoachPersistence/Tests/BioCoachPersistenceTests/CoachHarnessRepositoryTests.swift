import BioCoachDomain
import BioCoachPersistence
import Foundation
import Testing

@Suite("Coach harness thread and memory persistence")
struct CoachHarnessRepositoryTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Persists chat threads, messages, undo flags, and memories across relaunches")
    func threadsAndMemoriesRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bio-coach-harness-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let threadRepo = FileCoachConversationRepository(file: dir.appendingPathComponent("threads.json"))
        let memoryRepo = FileCoachMemoryRepository(file: dir.appendingPathComponent("memories.json"))

        let action = CoachToolActionRecord(
            toolName: "save_routine",
            title: "Saved Push A",
            detail: "5 exercises",
            isMutation: true,
            undoPayload: "delete_routine:123"
        )
        let userMsg = CoachChatMessage(role: .user, text: "Build me a Push routine", createdAt: fixedDate)
        let replyMsg = CoachChatMessage(
            role: .assistant,
            text: "Created Push A.",
            toolActions: [action],
            createdAt: fixedDate.addingTimeInterval(5)
        )
        let thread = CoachChatThread(createdAt: fixedDate).appending(userMsg).appending(replyMsg)
        try await threadRepo.save(thread)

        let reopenedThreads = try await FileCoachConversationRepository(
            file: dir.appendingPathComponent("threads.json")
        ).loadThreads()
        #expect(reopenedThreads.count == 1)
        #expect(reopenedThreads[0].title == "Build me a Push routine")
        #expect(reopenedThreads[0].messages.count == 2)

        let undone = thread.markingToolActionUndone(messageID: replyMsg.id, actionID: action.id)
        try await threadRepo.save(undone)
        let afterUndo = try await threadRepo.loadThreads()
        #expect(afterUndo[0].messages[1].toolActions[0].isUndone)

        let note = CoachMemoryNote(
            category: "injury",
            content: "Avoid heavy behind-neck press",
            updatedAt: fixedDate
        )
        try await memoryRepo.save(note)
        let reopenedMemories = try await FileCoachMemoryRepository(
            file: dir.appendingPathComponent("memories.json")
        ).loadMemories()
        #expect(reopenedMemories == [note])
    }

    @Test("Reloads a pending turn and atomically replaces it with the completed transcript")
    func pendingTurnRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("bio-coach-checkpoint-\(UUID().uuidString)", isDirectory: true)
        let file = directory.appendingPathComponent("threads.json")
        let repository = FileCoachConversationRepository(file: file)
        let seed = CoachChatThread(createdAt: fixedDate)
            .appending(CoachChatMessage(role: .user, text: "Summarize", createdAt: fixedDate))
        let pending = seed.savingPendingTurn(Data("checkpoint".utf8))
        try await repository.save(pending)

        let reopened = FileCoachConversationRepository(file: file)
        let recovered = try #require(try await reopened.loadThreads().first)
        #expect(recovered.pendingTurn == Data("checkpoint".utf8))
        let reply = CoachChatMessage(
            role: .assistant,
            text: "Summary",
            createdAt: fixedDate,
            modelTranscript: Data("provider response".utf8)
        )
        try await reopened.save(recovered.appending(reply).savingPendingTurn(nil))

        let finished = try #require(try await repository.loadThreads().first)
        #expect(finished.pendingTurn == nil)
        #expect(finished.messages.last == reply)
        try FileManager.default.removeItem(at: directory)
    }
}
