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
        var calls: [BYOKToolCall] = []
        for entry in rawCalls {
            guard
                let obj = entry.objectValue,
                let id = obj["id"]?.stringValue,
                let fn = obj["function"]?.objectValue,
                let name = fn["name"]?.stringValue
            else { continue }
            guard let argString = fn["arguments"]?.stringValue else {
                throw BYOKCoachError.invalidResponse
            }
            let args = try decodeArgumentObject(from: argString)
            calls.append(BYOKToolCall(id: id, name: name, arguments: args))
        }
        return BYOKTurnResponse(text: text, toolCalls: calls)
    }

    private static func decodeArgumentObject(from text: String) throws -> [String: BYOKJSONValue] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw BYOKCoachError.invalidResponse
        }
        let decoded: BYOKJSONValue
        do {
            decoded = try JSONDecoder().decode(BYOKJSONValue.self, from: Data(trimmed.utf8))
        } catch {
            throw BYOKCoachError.invalidResponse
        }
        guard let object = decoded.objectValue else {
            throw BYOKCoachError.invalidResponse
        }
        return object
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
        let usage = root.objectValue?["usage"]?.objectValue
        let cached = usage?["cache_read_input_tokens"]?.intValue ?? 0
        let written = usage?["cache_creation_input_tokens"]?.intValue ?? 0
        return BYOKTurnResponse(
            text: textParts.joined(separator: "\n"),
            toolCalls: calls,
            rawParts: nil,
            // Anthropic reports uncached input on its own, unlike Gemini's total.
            promptTokens: usage?["input_tokens"]?.intValue.map { $0 + cached + written },
            cachedTokens: cached
        )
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
            if obj["thought"]?.boolValue == true {
                continue
            }
            if let text = obj["text"]?.stringValue {
                textParts.append(text)
            } else if let fn = obj["functionCall"]?.objectValue, let name = fn["name"]?.stringValue {
                let providerCallID = fn["id"]?.stringValue
                let thoughtSignature = obj["thoughtSignature"]?.stringValue
                calls.append(BYOKToolCall(
                    id: providerCallID ?? "gemini-call-\(idx)",
                    name: name,
                    arguments: fn["args"]?.objectValue ?? [:],
                    providerCallID: providerCallID,
                    thoughtSignature: thoughtSignature
                ))
            }
        }
        let usage = root.objectValue?["usageMetadata"]?.objectValue
        return BYOKTurnResponse(
            text: textParts.joined(),
            toolCalls: calls,
            rawParts: parts,
            promptTokens: usage?["promptTokenCount"]?.intValue,
            cachedTokens: usage?["cachedContentTokenCount"]?.intValue ?? 0
        )
    }
}
