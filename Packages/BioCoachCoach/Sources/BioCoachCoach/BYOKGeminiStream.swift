public import Foundation

/// A transport that delivers each decoded server-sent event's data before the response closes.
public protocol CoachHTTPStreamingTransport: CoachHTTPTransport {
    func sendEvents(
        _ request: CoachHTTPRequest,
        receive: @Sendable (Data) async throws -> Void
    ) async throws -> CoachHTTPResponse
}

struct BYOKGeminiStream: CoachHTTPTransport {
    let transport: any CoachHTTPStreamingTransport
    let onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard var url = URLComponents(url: request.url, resolvingAgainstBaseURL: false) else {
            throw BYOKCoachError.invalidEndpoint
        }
        let suffix = ":generateContent"
        guard url.path.hasSuffix(suffix) else { throw BYOKCoachError.invalidEndpoint }
        url.path = url.path.dropLast(suffix.count) + ":streamGenerateContent"
        url.queryItems = [URLQueryItem(name: "alt", value: "sse")]
        guard let endpoint = url.url else { throw BYOKCoachError.invalidEndpoint }
        let streamingRequest = CoachHTTPRequest(url: endpoint, headers: request.headers, body: request.body)
        let accumulator = GeminiStreamResponse()
        do {
            let response = try await transport.sendEvents(streamingRequest) { data in
                for text in try await accumulator.receive(data) {
                    await onEvent?(.textDelta(text))
                }
            }
            guard (200 ..< 300).contains(response.statusCode) else { return response }
            return try await CoachHTTPResponse(
                statusCode: response.statusCode,
                body: accumulator.completedBody()
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Once text has been displayed, another attempt could emit a conflicting continuation.
            if await accumulator.hasVisibleText {
                throw BYOKCoachError.invalidResponse
            }
            throw error
        }
    }
}

private actor GeminiStreamResponse {
    private var parts: [BYOKJSONValue] = []
    private var usage: BYOKJSONValue?
    private var finishReason: String?
    private(set) var hasVisibleText = false

    func receive(_ data: Data) throws -> [String] {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: data).objectValue
        if let latestUsage = root?["usageMetadata"] {
            usage = latestUsage
        }
        guard let candidate = root?["candidates"]?.arrayValue?.first?.objectValue else { return [] }
        if let reason = candidate["finishReason"]?.stringValue {
            finishReason = reason
        }
        let newParts = candidate["content"]?.objectValue?["parts"]?.arrayValue ?? []
        parts.append(contentsOf: newParts)
        let text = newParts.compactMap { part -> String? in
            guard let object = part.objectValue, object["thought"]?.boolValue != true else { return nil }
            return object["text"]?.stringValue
        }
        hasVisibleText = hasVisibleText || text.contains { !$0.isEmpty }
        return text
    }

    func completedBody() throws -> Data {
        guard finishReason == "STOP", !parts.isEmpty else { throw BYOKCoachError.invalidResponse }
        var body: [String: BYOKJSONValue] = [
            "candidates": .array([.object(["content": .object(["parts": .array(parts)])])]),
        ]
        body["usageMetadata"] = usage
        return try JSONEncoder().encode(BYOKJSONValue.object(body))
    }
}
