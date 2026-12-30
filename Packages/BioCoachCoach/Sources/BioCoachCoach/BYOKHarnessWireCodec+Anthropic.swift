import BioCoachDomain
import Foundation

extension BYOKHarnessWireCodec {
    static func anthropicBody(
        model: String,
        reasoningEffort: BYOKReasoningEffort = .auto,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        let thinkingBudget: Int? = switch reasoningEffort {
        case .auto: nil
        case .low: 1024
        case .medium: 4096
        case .high: 8192
        }
        let maxTokens = thinkingBudget.map { $0 + 2048 } ?? 2048
        var body: [String: BYOKJSONValue] = [
            "model": .string(model),
            "max_tokens": .number(Double(maxTokens)),
            "system": .string(system),
            "messages": .array(anthropicMessages(messages)),
        ]
        if let thinkingBudget {
            body["thinking"] = .object([
                "type": .string("enabled"),
                "budget_tokens": .number(Double(thinkingBudget)),
            ])
        }
        if !tools.isEmpty {
            body["tools"] = .array(tools.map { tool in
                .object([
                    "name": .string(tool.name),
                    "description": .string(tool.description),
                    "input_schema": tool.parameters,
                ])
            })
        }
        return .object(body)
    }

    private static func anthropicMessages(_ messages: [BYOKHarnessMessage]) -> [BYOKJSONValue] {
        var encoded: [BYOKJSONValue] = []
        var pendingBlocks: [BYOKJSONValue] = []
        var pendingPlainText: String?

        func flushUser() {
            if let text = pendingPlainText {
                encoded.append(.object(["role": .string("user"), "content": .string(text)]))
                pendingPlainText = nil
                return
            }
            guard !pendingBlocks.isEmpty else { return }
            encoded.append(.object(["role": .string("user"), "content": .array(pendingBlocks)]))
            pendingBlocks.removeAll()
        }

        func promotePendingText() {
            if let text = pendingPlainText {
                pendingBlocks.append(.object(["type": .string("text"), "text": .string(text)]))
                pendingPlainText = nil
            }
        }

        for msg in messages {
            switch msg {
            case let .toolResult(callID, _, _, output):
                promotePendingText()
                pendingBlocks.append(anthropicToolResult(callID: callID, output: output))
            case let .user(text, attachments):
                if pendingPlainText == nil, pendingBlocks.isEmpty, attachments.isEmpty {
                    pendingPlainText = text
                } else {
                    promotePendingText()
                    pendingBlocks.append(contentsOf: anthropicUserBlocks(
                        text: text,
                        attachments: attachments
                    ))
                }
            case let .assistant(text, calls, _):
                flushUser()
                encoded.append(anthropicAssistantMessage(text: text, calls: calls))
            }
        }
        flushUser()
        return encoded
    }

    private static func anthropicToolResult(callID: String, output: BYOKJSONValue) -> BYOKJSONValue {
        .object([
            "type": .string("tool_result"),
            "tool_use_id": .string(callID),
            "content": .string(output.jsonString()),
        ])
    }

    private static func anthropicUserBlocks(
        text: String,
        attachments: [CoachChatAttachment]
    ) -> [BYOKJSONValue] {
        var blocks: [BYOKJSONValue] = attachments.map { item in
            .object([
                "type": .string("image"),
                "source": .object([
                    "type": .string("base64"),
                    "media_type": .string(item.mimeType),
                    "data": .string(item.base64Data),
                ]),
            ])
        }
        if !text.isEmpty || blocks.isEmpty {
            blocks.append(.object(["type": .string("text"), "text": .string(text)]))
        }
        return blocks
    }

    private static func anthropicAssistantMessage(
        text: String,
        calls: [BYOKToolCall]
    ) -> BYOKJSONValue {
        var blocks: [BYOKJSONValue] = []
        if !text.isEmpty {
            blocks.append(.object(["type": .string("text"), "text": .string(text)]))
        }
        for call in calls {
            blocks.append(.object([
                "type": .string("tool_use"),
                "id": .string(call.id),
                "name": .string(call.name),
                "input": .object(call.arguments),
            ]))
        }
        return .object(["role": .string("assistant"), "content": .array(blocks)])
    }
}
