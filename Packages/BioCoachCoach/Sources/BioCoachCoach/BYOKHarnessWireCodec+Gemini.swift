import BioCoachDomain
import Foundation

extension BYOKHarnessWireCodec {
    static func geminiBody(
        model: String = "",
        reasoningEffort: BYOKReasoningEffort = .auto,
        system: String,
        messages: [BYOKHarnessMessage],
        tools: [BYOKToolDefinition]
    ) -> BYOKJSONValue {
        var body: [String: BYOKJSONValue] = [
            "systemInstruction": .object(["parts": .array([.object(["text": .string(system)])])]),
            "contents": .array(geminiContents(messages)),
        ]
        if let thinkingConfig = geminiThinkingConfig(model: model, effort: reasoningEffort) {
            body["generationConfig"] = .object(["thinkingConfig": thinkingConfig])
        }
        if !tools.isEmpty {
            body["tools"] = .array([
                .object([
                    "functionDeclarations": .array(tools.map(geminiFunctionDeclaration)),
                ]),
            ])
        }
        return .object(body)
    }

    private static func geminiContents(_ messages: [BYOKHarnessMessage]) -> [BYOKJSONValue] {
        var encoded: [BYOKJSONValue] = []
        var pendingFunctionParts: [BYOKJSONValue] = []

        func flushFunctionParts() {
            guard !pendingFunctionParts.isEmpty else { return }
            encoded.append(.object([
                "role": .string("user"),
                "parts": .array(pendingFunctionParts),
            ]))
            pendingFunctionParts.removeAll()
        }

        for msg in messages {
            switch msg {
            case let .toolResult(_, providerCallID, name, output):
                let wrapped: [String: BYOKJSONValue] = output.objectValue ?? ["result": output]
                var responseObj: [String: BYOKJSONValue] = [
                    "name": .string(name),
                    "response": .object(wrapped),
                ]
                if let providerCallID, !providerCallID.isEmpty {
                    responseObj["id"] = .string(providerCallID)
                }
                pendingFunctionParts.append(.object(["functionResponse": .object(responseObj)]))
            case let .user(text, attachments):
                flushFunctionParts()
                encoded.append(geminiUserContent(text: text, attachments: attachments))
            case let .assistant(text, calls, rawParts):
                flushFunctionParts()
                encoded.append(geminiModelContent(text: text, calls: calls, rawParts: rawParts))
            }
        }
        flushFunctionParts()
        return encoded
    }

    private static func geminiUserContent(
        text: String,
        attachments: [CoachChatAttachment]
    ) -> BYOKJSONValue {
        var parts: [BYOKJSONValue] = attachments.map { item in
            .object([
                "inlineData": .object([
                    "mimeType": .string(item.mimeType),
                    "data": .string(item.base64Data),
                ]),
            ])
        }
        if !text.isEmpty || parts.isEmpty {
            parts.append(.object(["text": .string(text)]))
        }
        return .object(["role": .string("user"), "parts": .array(parts)])
    }

    private static func geminiModelContent(
        text: String,
        calls: [BYOKToolCall],
        rawParts: [BYOKJSONValue]?
    ) -> BYOKJSONValue {
        if let rawParts, !rawParts.isEmpty {
            return .object(["role": .string("model"), "parts": .array(rawParts)])
        }
        var parts: [BYOKJSONValue] = []
        if !text.isEmpty {
            parts.append(.object(["text": .string(text)]))
        }
        for call in calls {
            var fnObj: [String: BYOKJSONValue] = [
                "name": .string(call.name),
                "args": .object(call.arguments),
            ]
            if let providerCallID = call.providerCallID, !providerCallID.isEmpty {
                fnObj["id"] = .string(providerCallID)
            }
            var partObj: [String: BYOKJSONValue] = ["functionCall": .object(fnObj)]
            if let signature = call.thoughtSignature, !signature.isEmpty {
                partObj["thoughtSignature"] = .string(signature)
            }
            parts.append(.object(partObj))
        }
        return .object(["role": .string("model"), "parts": .array(parts)])
    }
}
