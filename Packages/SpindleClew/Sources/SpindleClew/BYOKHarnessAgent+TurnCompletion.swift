import Foundation
import SpindleDomain

extension BYOKHarnessAgent {
    func complete(
        state: inout Checkpoint,
        text: String,
        now: Date,
        hooks: TurnHooks,
        question: ClewQuestion? = nil
    ) async throws -> ClewChatMessage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let reply = try ClewChatMessage(
            role: .assistant,
            text: trimmed.isEmpty ? (question?.prompt ?? "Done.") : trimmed,
            toolActions: state.actions,
            createdAt: now,
            modelTranscript: question == nil ? state.transcript() : nil,
            question: question,
            reasoningSummary: state.reasoningSummary
        )
        state.reply = reply
        try await hooks.checkpoint(state)
        return reply
    }
}
