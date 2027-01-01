import Foundation
import SpindleDomain

extension BYOKHarnessAgent {
    static func datedPrompt(_ prompt: String, at date: Date) -> String {
        let zone = TimeZone.current
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = zone
        return "Message timestamp: \(formatter.string(from: date)) (\(zone.identifier))\n\n\(prompt)"
    }

    static func initialWireMessages(_ input: BYOKHarnessTurnInput) -> [BYOKHarnessMessage] {
        var wire = recentHistory(input.history).flatMap { message -> [BYOKHarnessMessage] in
            switch message.role {
            case .user:
                [.user(datedPrompt(message.text, at: message.createdAt), attachments: message.attachments)]
            case .assistant:
                historicalFrames(message, for: input.config)
            }
        }
        wire.append(.user(datedPrompt(input.userPrompt, at: input.now), attachments: input.attachments))
        return withRecentPhotos(wire)
    }

    /// Photos are sent again with every request, so only the two latest messages keep theirs.
    static func withRecentPhotos(_ messages: [BYOKHarnessMessage]) -> [BYOKHarnessMessage] {
        var kept = 0
        return Array(messages.reversed().map { message -> BYOKHarnessMessage in
            guard case let .user(text, attachments) = message, !attachments.isEmpty else { return message }
            kept += 1
            guard kept > 2 else { return message }
            return .user(text +
                "\n\n[Photos shared here are no longer attached. Ask for them again if needed.]")
        }.reversed())
    }

    /// Keeps the last 24 to 35 messages. The start moves 12 at a time, because moving it on every message
    /// would change the start of the request and lose the provider's cache.
    private static func recentHistory(_ history: [CoachChatMessage]) -> ArraySlice<CoachChatMessage> {
        history.dropFirst(max(0, history.count - 24) / 12 * 12)
    }

    /// Claude ties signed thinking to the exact request it came from. By the next message the system prompt
    /// and
    /// history have moved on, and it would reject the whole request.
    private static func withoutSignedThinking(_ frame: BYOKHarnessMessage) -> BYOKHarnessMessage {
        guard case let .assistant(text, calls, _) = frame else { return frame }
        return .assistant(text: text, toolCalls: calls)
    }

    private static func historicalFrames(
        _ message: CoachChatMessage,
        for config: BYOKHarnessConfig
    ) -> [BYOKHarnessMessage] {
        let text = if let question = message.question, question.prompt != message.text {
            message.text + "\n\n" + question.prompt
        } else {
            message.text
        }
        let plain: [BYOKHarnessMessage] = [.assistant(text: text, toolCalls: [])]
        guard let data = message.modelTranscript else { return plain }
        do {
            let transcript = try JSONDecoder().decode(ModelTurnTranscript.self, from: data)
            guard
                transcript.platform == config.platform.rawValue, transcript.model == config.model,
                !transcript.frames.isEmpty,
                !transcript.frames.contains(where: {
                    if case .user = $0 {
                        true
                    } else {
                        false
                    }
                })
            else { return plain }
            return config.platform == .anthropic
                ? transcript.frames.map(withoutSignedThinking)
                : transcript.frames
        } catch {
            return plain
        }
    }
}
