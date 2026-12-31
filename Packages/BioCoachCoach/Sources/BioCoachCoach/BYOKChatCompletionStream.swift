import Foundation

struct BYOKChatCompletionStream: CoachHTTPTransport {
    let platform: BYOKPlatform
    let transport: any CoachHTTPStreamingTransport
    let onEvent: (@Sendable (BYOKTurnEvent) async -> Void)?

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        let root = try JSONDecoder().decode(BYOKJSONValue.self, from: request.body)
        guard var body = root.objectValue else { throw BYOKCoachError.invalidResponse }
        body["stream"] = .bool(true)
        let streamingRequest = try CoachHTTPRequest(
            url: request.url, headers: request.headers, body: JSONEncoder().encode(BYOKJSONValue.object(body))
        )
        let state = ChatCompletionStreamState(platform: platform)
        let response = try await transport.sendEvents(streamingRequest) { data in
            if let text = try await state.receive(data), !text.isEmpty {
                await onEvent?(.textDelta(text))
            }
        }
        guard (200 ..< 300).contains(response.statusCode) else { return response }
        return try await CoachHTTPResponse(statusCode: response.statusCode, body: state.completedBody())
    }
}
