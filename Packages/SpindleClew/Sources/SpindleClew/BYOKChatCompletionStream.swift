import Foundation

struct BYOKChatCompletionStream: ClewHTTPTransport {
    let platform: BYOKPlatform
    let transport: any ClewHTTPStreamingTransport
    let onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?

    func send(_ request: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: request.body)
        guard var body = root.objectValue else { throw BYOKClewError.invalidResponse }
        body["stream"] = .bool(true)
        let streamingRequest = try ClewHTTPRequest(
            url: request.url, headers: request.headers, body: JSONEncoder().encode(BYOKJSONValue.object(body))
        )
        let state = ChatCompletionStreamState(platform: platform)
        let response = try await transport.sendEvents(streamingRequest) { data in
            if let text = try await state.receive(data), !text.isEmpty {
                await onEvent?(.textDelta(text))
            }
        }
        guard (200 ..< 300).contains(response.statusCode) else { return response }
        return try await ClewHTTPResponse(statusCode: response.statusCode, body: state.completedBody())
    }
}
