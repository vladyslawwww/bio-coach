import Foundation

public enum GeminiGroundedSearch {
    /// A separate request carries only the explicit public query and no chat or app records.
    public static func groundedGeminiSearch(
        query: String,
        config: BYOKHarnessConfig,
        transport: any CoachHTTPTransport
    ) async throws -> BYOKJSONValue {
        guard config.platform == .gemini, !config.apiKey.isEmpty, let url = config.endpointURL() else {
            throw BYOKCoachError.invalidEndpoint
        }
        let body: BYOKJSONValue = .object([
            "contents": .array([.object([
                "role": .string("user"),
                "parts": .array([.object(["text": .string(PrivacyRedactor().redact(query))])]),
            ])]),
            "tools": .array([.object(["google_search": .object([:])])]),
        ])
        let result = try await transport.send(CoachHTTPRequest(
            url: url, headers: ["x-goog-api-key": config.apiKey], body: JSONEncoder().encode(body)
        ))
        guard (200 ..< 300).contains(result.statusCode), result.body.count <= 262_144 else {
            throw BYOKCoachError.invalidResponse
        }
        let decoded = try JSONDecoder().decode(BYOKJSONValue.self, from: result.body)
        guard
            let candidate = decoded.objectValue?["candidates"]?.arrayValue?.first?.objectValue,
            let citations = candidate["groundingMetadata"]?.objectValue?["groundingChunks"]?.arrayValue,
            !citations.isEmpty
        else { throw BYOKCoachError.invalidResponse }
        let parts = candidate["content"]?.objectValue?["parts"]?.arrayValue ?? []
        let text = parts.compactMap { part -> String? in
            guard let fields = part.objectValue, fields["thought"]?.boolValue != true else { return nil }
            return fields["text"]?.stringValue
        }.joined()
        return .object([
            "excerpt": .string(String(text.prefix(2400))),
            "citations": .array(citations.prefix(12).compactMap { $0.objectValue?["web"] }),
        ])
    }
}
