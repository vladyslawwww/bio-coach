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
                for event in try await accumulator.receive(data) {
                    await onEvent?(event)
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

    func receive(_ data: Data) throws -> [BYOKTurnEvent] {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: data).objectValue
        if let latestUsage = root?["usageMetadata"] {
            usage = latestUsage
        }
        guard let candidate = root?["candidates"]?.arrayValue?.first?.objectValue else { return [] }
        if let reason = candidate["finishReason"]?.stringValue {
            finishReason = reason
        }
        let newParts = candidate["content"]?.objectValue?["parts"]?.arrayValue ?? []
        for part in newParts {
            appendPart(part)
        }
        return newParts.compactMap { part in
            guard let object = part.objectValue, let text = object["text"]?.stringValue, !text.isEmpty else {
                return nil
            }
            if object["thought"]?.boolValue == true {
                hasVisibleText = true
                return .reasoningSummaryDelta(text)
            }
            hasVisibleText = true
            return .textDelta(text)
        }
    }

    func completedBody() throws -> Data {
        let hasToolCalls = parts.contains { $0.objectValue?["functionCall"] != nil }
        let validFinish = finishReason == "STOP" || (finishReason == "MAX_TOKENS" && !hasToolCalls)
        guard validFinish, !parts.isEmpty else { throw BYOKCoachError.invalidResponse }
        var body: [String: BYOKJSONValue] = [
            "candidates": .array([.object(["content": .object(["parts": .array(parts)])])]),
        ]
        body["usageMetadata"] = usage
        return try JSONEncoder().encode(BYOKJSONValue.object(body))
    }

    private func appendPart(_ part: BYOKJSONValue) {
        if
            let obj = part.objectValue, obj.count == 1, let nextText = obj["text"]?.stringValue,
            let last = parts.last?.objectValue, last.count == 1, let prevText = last["text"]?.stringValue
        {
            parts[parts.count - 1] = .object(["text": .string(prevText + nextText)])
        } else {
            parts.append(part)
        }
    }
}
