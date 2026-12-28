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
            openAIBody(model: config.model, system: systemPrompt, messages: messages, tools: tools)
        case .anthropic:
            anthropicBody(model: config.model, system: systemPrompt, messages: messages, tools: tools)
        case .gemini:
            geminiBody(system: systemPrompt, messages: messages, tools: tools)
        }
        return try JSONEncoder().encode(payload)
    }

    private static func openAIBody(
        model: String,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        let wire = [.object(["role": .string("system"), "content": .string(system)])]
            + messages.map(openAIMessage)
        var body: [String: BYOKJSONValue] = ["model": .string(model), "messages": .array(wire)]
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
        case let .user(text):
            return .object(["role": .string("user"), "content": .string(text)])
        case let .assistant(text, calls):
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
        case let .toolResult(callID, _, output):
            return .object([
                "role": .string("tool"),
                "tool_call_id": .string(callID),
                "content": .string(output.jsonString()),
            ])
        }
    }

    private static func anthropicBody(
        model: String,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        var body: [String: BYOKJSONValue] = [
            "model": .string(model),
            "max_tokens": .number(1600),
            "system": .string(system),
            "messages": .array(messages.map(anthropicMessage)),
        ]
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

    private static func anthropicMessage(_ msg: BYOKHarnessMessage) -> BYOKJSONValue {
        switch msg {
        case let .user(text):
            return .object(["role": .string("user"), "content": .string(text)])
        case let .assistant(text, calls):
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
        case let .toolResult(callID, _, output):
            return .object([
                "role": .string("user"),
                "content": .array([
                    .object([
                        "type": .string("tool_result"),
                        "tool_use_id": .string(callID),
                        "content": .string(output.jsonString()),
                    ]),
                ]),
            ])
        }
    }
}
