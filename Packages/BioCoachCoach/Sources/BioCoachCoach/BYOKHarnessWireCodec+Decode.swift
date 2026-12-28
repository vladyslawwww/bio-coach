import Foundation

extension BYOKHarnessWireCodec {
    static func decodeResponse(
        platform: BYOKPlatform,
        data: Data
    ) throws -> BYOKTurnResponse {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: data)
        switch platform {
        case .openAI: return try decodeOpenAI(root)
        case .anthropic: return try decodeAnthropic(root)
        case .gemini: return try decodeGemini(root)
        }
    }

    private static func decodeOpenAI(_ root: BYOKJSONValue) throws -> BYOKTurnResponse {
        guard
            let message = root.objectValue?["choices"]?.arrayValue?.first?
                .objectValue?["message"]?.objectValue
        else { throw BYOKCoachError.invalidResponse }
        let text = message["content"]?.stringValue ?? ""
        let rawCalls = message["tool_calls"]?.arrayValue ?? []
        let calls: [BYOKToolCall] = rawCalls.compactMap { entry in
            guard
                let obj = entry.objectValue,
                let id = obj["id"]?.stringValue,
                let fn = obj["function"]?.objectValue,
                let name = fn["name"]?.stringValue
            else { return nil }
            let argString = fn["arguments"]?.stringValue ?? "{}"
            let args = decodeArgumentObject(from: argString)
            return BYOKToolCall(id: id, name: name, arguments: args)
        }
        return BYOKTurnResponse(text: text, toolCalls: calls)
    }

    private static func decodeArgumentObject(from text: String) -> [String: BYOKJSONValue] {
        do {
            return try JSONDecoder().decode(BYOKJSONValue.self, from: Data(text.utf8)).objectValue ?? [:]
        } catch {
            return [:]
        }
    }

    private static func decodeAnthropic(_ root: BYOKJSONValue) throws -> BYOKTurnResponse {
        guard let blocks = root.objectValue?["content"]?.arrayValue else {
            throw BYOKCoachError.invalidResponse
        }
        var textParts: [String] = []
        var calls: [BYOKToolCall] = []
        for block in blocks {
            guard let obj = block.objectValue, let kind = obj["type"]?.stringValue else { continue }
            if kind == "text", let value = obj["text"]?.stringValue {
                textParts.append(value)
            } else if
                kind == "tool_use",
                let id = obj["id"]?.stringValue,
                let name = obj["name"]?.stringValue
            {
                calls.append(BYOKToolCall(id: id, name: name, arguments: obj["input"]?.objectValue ?? [:]))
            }
        }
        return BYOKTurnResponse(text: textParts.joined(separator: "\n"), toolCalls: calls)
    }

    private static func decodeGemini(_ root: BYOKJSONValue) throws -> BYOKTurnResponse {
        guard
            let parts = root.objectValue?["candidates"]?.arrayValue?.first?.objectValue?["content"]?
                .objectValue?["parts"]?.arrayValue
        else { throw BYOKCoachError.invalidResponse }
        var textParts: [String] = []
        var calls: [BYOKToolCall] = []
        for (idx, part) in parts.enumerated() {
            guard let obj = part.objectValue else { continue }
            if let text = obj["text"]?.stringValue {
                textParts.append(text)
            } else if let fn = obj["functionCall"]?.objectValue, let name = fn["name"]?.stringValue {
                calls.append(BYOKToolCall(
                    id: "gemini-call-\(idx)",
                    name: name,
                    arguments: fn["args"]?.objectValue ?? [:]
                ))
            }
        }
        return BYOKTurnResponse(text: textParts.joined(separator: "\n"), toolCalls: calls)
    }
}
