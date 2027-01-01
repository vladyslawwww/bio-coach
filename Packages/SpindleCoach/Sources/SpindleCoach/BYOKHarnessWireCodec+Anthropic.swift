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
        if reasoningEffort != .auto, anthropicThinksAdaptively(model) {
            // The 4.6 to 4.8 models only think when asked to.
            body["thinking"] = .object(["type": .string("adaptive")])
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

    /// Models up to 4.5 reject adaptive thinking, and most of them the effort setting too.
    private static func anthropicThinksAdaptively(_ model: String) -> Bool {
        ![
            "claude-3",
            "claude-sonnet-4-2",
            "claude-opus-4-2",
            "claude-opus-4-1",
            "claude-opus-4-5",
            "claude-sonnet-4-5",
            "claude-haiku-4-5",
        ].contains(where: model.hasPrefix)
    }
}
