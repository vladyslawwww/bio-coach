import BioCoachDomain
import Foundation

/// Provider-specific request wire encoders for OpenAI, Anthropic, and Gemini tool calling.
enum BYOKHarnessWireCodec {
    static func encodeRequestBody(
        config: BYOKHarnessConfig,
        systemPrompt: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) throws -> Data {
        let payload: BYOKJSONValue = switch config.platform {
        case .openAI:
            openAIBody(
                model: config.model,
                reasoningEffort: config.reasoningEffort,
                system: systemPrompt,
                messages: messages,
                tools: tools
            )
        case .anthropic:
            anthropicBody(
                model: config.model,
                reasoningEffort: config.reasoningEffort,
                system: systemPrompt,
                messages: messages,
                tools: tools
            )
        case .gemini:
            geminiBody(
                model: config.model,
                reasoningEffort: config.reasoningEffort,
                system: systemPrompt,
                messages: messages,
                tools: tools
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(payload)
    }

    private static func openAIBody(
        model: String,
        reasoningEffort: BYOKReasoningEffort,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        let wire = [.object(["role": .string("system"), "content": .string(system)])]
            + messages.map(openAIMessage)
        var body: [String: BYOKJSONValue] = ["model": .string(model), "messages": .array(wire)]
        if reasoningEffort != .auto {
            body["reasoning_effort"] = .string(reasoningEffort.rawValue)
        }
        if !tools.isEmpty {
            body["tools"] = .array(tools.map { tool in
                .object([
                    "type": .string("function"),
                    "function": .object([
                        "name": .string(tool.name),
                        "description": .string(tool.description),
                        "parameters": tool.parameters,
                    ]),
                ])
            })
        }
        return .object(body)
    }

    private static func openAIMessage(_ msg: BYOKHarnessMessage) -> BYOKJSONValue {
        switch msg {
        case let .user(text, attachments):
            openAIUserMessage(text: text, attachments: attachments)
        case let .assistant(text, calls, _):
            openAIAssistantMessage(text: text, calls: calls)
        case let .toolResult(callID, _, _, output):
            .object([
                "role": .string("tool"),
                "tool_call_id": .string(callID),
                "content": .string(output.jsonString()),
            ])
        }
    }

    private static func openAIUserMessage(
        text: String,
        attachments: [CoachChatAttachment]
    ) -> BYOKJSONValue {
        if attachments.isEmpty {
            return .object(["role": .string("user"), "content": .string(text)])
        }
        var parts: [BYOKJSONValue] = []
        if !text.isEmpty {
            parts.append(.object(["type": .string("text"), "text": .string(text)]))
        }
        for item in attachments {
            parts.append(.object([
                "type": .string("image_url"),
                "image_url": .object([
                    "url": .string("data:\(item.mimeType);base64,\(item.base64Data)"),
                ]),
            ]))
        }
        return .object(["role": .string("user"), "content": .array(parts)])
    }

    private static func openAIAssistantMessage(text: String, calls: [BYOKToolCall]) -> BYOKJSONValue {
        var obj: [String: BYOKJSONValue] = ["role": .string("assistant")]
        if !text.isEmpty {
            obj["content"] = .string(text)
        }
        if !calls.isEmpty {
            obj["tool_calls"] = .array(calls.map { call in
                .object([
                    "id": .string(call.id),
                    "type": .string("function"),
                    "function": .object([
                        "name": .string(call.name),
                        "arguments": .string(BYOKJSONValue.object(call.arguments).jsonString()),
                    ]),
                ])
            })
        }
        return .object(obj)
    }
}
