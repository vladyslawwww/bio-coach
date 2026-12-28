import Foundation

extension BYOKHarnessWireCodec {
    static func geminiBody(
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        var body: [String: BYOKJSONValue] = [
            "systemInstruction": .object(["parts": .array([.object(["text": .string(system)])])]),
            "contents": .array(messages.map(geminiMessage)),
        ]
        if !tools.isEmpty {
            body["tools"] = .array([
                .object([
                    "functionDeclarations": .array(tools.map { tool in
                        .object([
                            "name": .string(tool.name),
                            "description": .string(tool.description),
                            "parameters": tool.parameters,
                        ])
                    }),
                ]),
            ])
        }
        return .object(body)
    }

    private static func geminiMessage(_ msg: BYOKHarnessMessage) -> BYOKJSONValue {
        switch msg {
        case let .user(text):
            return .object(["role": .string("user"), "parts": .array([.object(["text": .string(text)])])])
        case let .assistant(text, calls):
            var parts: [BYOKJSONValue] = []
            if !text.isEmpty {
                parts.append(.object(["text": .string(text)]))
            }
            for call in calls {
                parts.append(.object([
                    "functionCall": .object(["name": .string(call.name), "args": .object(call.arguments)]),
                ]))
            }
            return .object(["role": .string("model"), "parts": .array(parts)])
        case let .toolResult(_, name, output):
            let wrapped: [String: BYOKJSONValue] = output.objectValue ?? ["result": output]
            return .object([
                "role": .string("user"),
                "parts": .array([
                    .object([
                        "functionResponse": .object([
                            "name": .string(name),
                            "response": .object(wrapped),
                        ]),
                    ]),
                ]),
            ])
        }
    }
}
