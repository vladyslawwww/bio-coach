import Foundation
import SpindleDomain

extension BYOKHarnessAgent.Checkpoint {
    mutating func accept(_ turn: BYOKTurnResponse, context: BYOKHarnessAgent.StepContext) {
        let summaries = turn.rawParts?.compactMap { part -> String? in
            guard part.objectValue?["thought"]?.boolValue == true else { return nil }
            return part.objectValue?["text"]?.stringValue
        } ?? []
        if !summaries.isEmpty {
            reasoningSummary = [reasoningSummary, summaries.joined()].compactMap(\.self)
                .joined(separator: "\n\n")
        }
        model = context.config.model
        round += 1
        pendingCalls = turn.toolCalls
        messages.append(.assistant(text: turn.text, toolCalls: turn.toolCalls, rawParts: turn.rawParts))
    }

    /// Once the provider has answered in this turn, earlier messages stay as sent. Changing them would
    /// invalidate
    /// Claude's signed thinking and the provider's cache.
    mutating func steer(_ updates: [CoachChatMessage]) -> Bool {
        let new = updates.filter { appliedSteering.insert($0.id).inserted }
        guard !new.isEmpty else { return false }
        rejectPendingCalls(message: "Skipped because the user steered the turn.")
        messages.append(contentsOf: new.map {
            .user(BYOKHarnessAgent.datedPrompt($0.text, at: $0.createdAt), attachments: $0.attachments)
        })
        if round == 0 {
            messages = BYOKHarnessAgent.withRecentPhotos(messages)
        }
        return true
    }

    mutating func rejectPendingCalls(message: String) {
        for call in pendingCalls {
            messages.append(.toolResult(
                callID: call.id,
                providerCallID: call.providerCallID,
                name: call.name,
                output: .object(["error": .string(message)])
            ))
        }
        pendingCalls.removeAll()
        flushPendingAttachments()
    }

    mutating func record(_ outcome: BYOKToolExecutionOutcome, for call: BYOKToolCall) {
        actions.append(outcome.actionRecord)
        messages.append(.toolResult(
            callID: call.id,
            providerCallID: call.providerCallID,
            name: call.name,
            output: outcome.output
        ))
        if !outcome.attachments.isEmpty {
            pendingAttachmentRefs.append("\(outcome.attachments.count) from tool call \(call.id)")
            pendingAttachments.append(contentsOf: outcome.attachments)
        }
        pendingCalls.removeFirst()
        executingCall = false
        if pendingCalls.isEmpty {
            flushPendingAttachments()
        }
    }

    mutating func flushPendingAttachments() {
        guard !pendingAttachments.isEmpty else { return }
        messages.append(.user(
            "Images supplied by Spindle in tool-result order: "
                + pendingAttachmentRefs.joined(separator: ", "),
            attachments: pendingAttachments
        ))
        pendingAttachments.removeAll()
        pendingAttachmentRefs.removeAll()
    }
}
