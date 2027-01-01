import Foundation
import SpindleDomain

extension BYOKHarnessWireCodec {
    static func anthropicBody(
        model: String,
        reasoningEffort: BYOKReasoningEffort = .auto,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        // Each marked part is cached on its own: a new memory changes the system prompt but not the tools.
        var body: [String: BYOKJSONValue] = [
            "model": .string(model),
            "max_tokens": .number(anthropicMaxTokens),
            "cache_control": anthropicCacheMarker,
            "system": .array([.object([
                "type": .string("text"),
                "text": .string(system),
                "cache_control": anthropicCacheMarker,
            ])]),
            "messages": .array(anthropicMessages(messages)),
        ]
        if reasoningEffort != .auto, anthropicSupportsEffort(model) {
            body["output_config"] = .object(["effort": .string(reasoningEffort.rawValue)])
        }
        if !tools.isEmpty {
            body["tools"] = .array(tools.enumerated().map { index, tool in
                var encoded: [String: BYOKJSONValue] = [
                    "name": .string(tool.name),
                    "description": .string(tool.description),
                    "input_schema": tool.parameters,
                ]
                if index == tools.count - 1 {
                    encoded["cache_control"] = anthropicCacheMarker
                }
                return .object(encoded)
            })
        }
        return .object(body)
    }

    /// Thinking counts toward this limit, so a low one cuts the answer off.
    private static let anthropicMaxTokens = 16000.0
    private static let anthropicCacheMarker = BYOKJSONValue.object(["type": .string("ephemeral")])

    /// The 4.5 Sonnet and Haiku models reject the effort setting.
    private static func anthropicSupportsEffort(_ model: String) -> Bool {
        !["claude-sonnet-4-5", "claude-haiku-4-5"].contains(where: model.hasPrefix)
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
