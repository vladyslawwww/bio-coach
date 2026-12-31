import BioCoachDomain
import Foundation

extension BYOKHarnessAgent {
    static func datedPrompt(_ prompt: String, at date: Date) -> String {
        let zone = TimeZone.current
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = zone
        return "Message timestamp: \(formatter.string(from: date)) (\(zone.identifier))\n\n\(prompt)"
    }

    static func initialWireMessages(_ input: BYOKHarnessTurnInput) -> [BYOKHarnessMessage] {
        var wire: [BYOKHarnessMessage] = input.history.suffix(24).flatMap { message -> [BYOKHarnessMessage] in
            switch message.role {
            case .user:
                [.user(datedPrompt(message.text, at: message.createdAt), attachments: message.attachments)]
            case .assistant:
                historicalFrames(message, for: input.config)
            }
        }
        wire.append(.user(datedPrompt(input.userPrompt, at: input.now), attachments: input.attachments))
        return wire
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
            return transcript.frames
        } catch {
            return plain
        }
    }
}
