import Foundation

extension ChatCompletionStreamState {
    func completedBody() throws -> Data {
        guard finished else { throw BYOKCoachError.invalidResponse }
        let ordered = blocks.sorted { $0.key < $1.key }.map(\.value)
        let payload: BYOKJSONValue = switch platform {
        case .openAI: try openAIBody(ordered)
        case .anthropic: try anthropicBody(ordered)
        case .gemini: throw BYOKCoachError.invalidResponse
        }
        return try JSONEncoder().encode(payload)
    }

    func openAIBody(_ ordered: [Block]) throws -> BYOKJSONValue {
        guard ordered.isEmpty ? ["stop", "length"].contains(stopReason ?? "") : stopReason == "tool_calls"
        else {
            throw BYOKCoachError.invalidResponse
        }
        let calls: [BYOKJSONValue] = try ordered.map {
            guard let id = $0.fields["id"], !$0.name.isEmpty else { throw BYOKCoachError.invalidResponse }
            return .object([
                "id": id, "function": .object(["name": .string($0.name), "arguments": .string($0.arguments)]),
            ])
        }
        return .object(["choices": .array([.object([
            "message": .object(["content": .string(text), "tool_calls": .array(calls)]),
        ])])])
    }

    func anthropicBody(_ ordered: [Block]) throws -> BYOKJSONValue {
        let calls = ordered.contains { $0.fields["type"]?.stringValue == "tool_use" }
        guard
            calls ? stopReason == "tool_use" : ["end_turn", "max_tokens", "stop_sequence", "refusal"]
                .contains(stopReason ?? "")
        else { throw BYOKCoachError.invalidResponse }
        let content: [BYOKJSONValue] = try ordered.map { block in
            var fields = block.fields
            if fields["type"]?.stringValue == "tool_use", !block.arguments.isEmpty {
                let input = try JSONDecoder().decode(BYOKJSONValue.self, from: Data(block.arguments.utf8))
                guard input.objectValue != nil else { throw BYOKCoachError.invalidResponse }
                fields["input"] = input
            }
            return .object(fields)
        }
        var body: [String: BYOKJSONValue] = ["content": .array(content)]
        body["usage"] = .object(usage)
        body["stop_reason"] = stopReason.map(BYOKJSONValue.string)
        return .object(body)
    }
}
