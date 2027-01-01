import Foundation
import SpindleDomain
import SpindlePersistence
import Testing

@Suite("Clew harness thread and memory persistence")
struct ClewHarnessRepositoryTests {
    private let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("Persists chat threads, messages, undo flags, and memories across relaunches")
    func threadsAndMemoriesRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("spindle-harness-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let threadRepo = FileClewConversationRepository(file: dir.appendingPathComponent("threads.json"))
        let memoryRepo = FileClewMemoryRepository(file: dir.appendingPathComponent("memories.json"))

        let action = ClewToolActionRecord(
            toolName: "save_routine",
            title: "Saved Push A",
            detail: "5 exercises",
            isMutation: true,
            undoPayload: "delete_routine:123"
        )
        let userMsg = ClewChatMessage(role: .user, text: "Build me a Push routine", createdAt: fixedDate)
        let replyMsg = ClewChatMessage(
            role: .assistant,
            text: "Created Push A.",
            toolActions: [action],
            createdAt: fixedDate.addingTimeInterval(5)
        )
        let thread = ClewChatThread(createdAt: fixedDate).appending(userMsg).appending(replyMsg)
        try await threadRepo.save(thread)

        let reopenedThreads = try await FileClewConversationRepository(
            file: dir.appendingPathComponent("threads.json")
        ).loadThreads()
        #expect(reopenedThreads.count == 1)
        #expect(reopenedThreads[0].title == "Build me a Push routine")
        #expect(reopenedThreads[0].messages.count == 2)

        let undone = thread.markingToolActionUndone(messageID: replyMsg.id, actionID: action.id)
        try await threadRepo.save(undone)
        let afterUndo = try await threadRepo.loadThreads()
        #expect(afterUndo[0].messages[1].toolActions[0].isUndone)

        let note = ClewMemoryNote(
            category: "injury",
            content: "Avoid heavy behind-neck press",
            updatedAt: fixedDate
        )
        try await memoryRepo.save(note)
        let reopenedMemories = try await FileClewMemoryRepository(
            file: dir.appendingPathComponent("memories.json")
        ).loadMemories()
        #expect(reopenedMemories == [note])
    }

    @Test("Reloads a pending turn and atomically replaces it with the completed transcript")
    func pendingTurnRoundTrip() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("spindle-checkpoint-\(UUID().uuidString)", isDirectory: true)
        let file = directory.appendingPathComponent("threads.json")
        let repository = FileClewConversationRepository(file: file)
        let seed = ClewChatThread(createdAt: fixedDate)
            .appending(ClewChatMessage(role: .user, text: "Summarize", createdAt: fixedDate))
        let pending = seed.savingPendingTurn(Data("checkpoint".utf8))
        try await repository.save(pending)

        let reopened = FileClewConversationRepository(file: file)
        let recovered = try #require(try await reopened.loadThreads().first)
        #expect(recovered.pendingTurn == Data("checkpoint".utf8))
        let reply = ClewChatMessage(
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
