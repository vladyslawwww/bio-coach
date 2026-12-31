import BioCoachDomain
import Foundation

extension BYOKHarnessAgent {
    func complete(
        state: inout Checkpoint,
        text: String,
        now: Date,
        hooks: TurnHooks,
        question: CoachQuestion? = nil
    ) async throws -> CoachChatMessage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let reply = try CoachChatMessage(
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
