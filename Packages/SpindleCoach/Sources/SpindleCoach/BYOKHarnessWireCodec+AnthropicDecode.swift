import Foundation

extension BYOKHarnessWireCodec {
    static func decodeAnthropic(_ root: BYOKJSONValue) throws -> BYOKTurnResponse {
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
        let ranOutOfRoom = root.objectValue?["stop_reason"]?.stringValue == "max_tokens"
        guard !calls.isEmpty || textParts.contains(where: { !$0.isEmpty }) else {
            throw BYOKCoachError.providerRejected(
                statusCode: 200,
                message: ranOutOfRoom
                    ? "Claude ran out of room while thinking. Lower the effort or ask for less."
                    : "Claude sent no answer."
            )
        }
        if ranOutOfRoom {
            textParts.append("[This reply was cut off at the length limit. Ask Coach to continue.]")
        }
        let usage = root.objectValue?["usage"]?.objectValue
        let cached = usage?["cache_read_input_tokens"]?.intValue ?? 0
        let written = usage?["cache_creation_input_tokens"]?.intValue ?? 0
        return BYOKTurnResponse(
            text: textParts.joined(separator: "\n"),
            toolCalls: calls,
            // Claude loses its reasoning between tool calls unless its signed thinking comes back unchanged.
            rawParts: blocks.filter { $0.objectValue?["text"]?.stringValue?.isEmpty != true },
            // Anthropic reports uncached input on its own, unlike Gemini's total.
            promptTokens: usage?["input_tokens"]?.intValue.map { $0 + cached + written },
            cachedTokens: cached
        )
    }
}
