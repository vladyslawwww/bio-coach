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
}
