import Foundation

extension CoachHTTPTransport {
    /// Retries one provider request. Tool execution stays outside this boundary.
    func sendProviderRequest(
        _ request: CoachHTTPRequest,
        platform: BYOKPlatform,
        onRetry: (@Sendable (Int) async -> Void)? = nil,
        wait: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async throws -> CoachHTTPResponse {
        guard platform == .gemini else { return try await send(request) }

        var retries = 0
        var remainingWait: TimeInterval = 60
        while true {
            try Task.checkCancellation()
            let result: Result<CoachHTTPResponse, any Error>
            do {
                result = try await .success(send(request))
            } catch {
                result = .failure(error)
            }
            try Task.checkCancellation()
            guard retries < 3, let minimumDelay = BYOKGeminiRetry.minimumDelay(for: result) else {
                return try result.get()
            }
            let baseDelay: TimeInterval = switch result {
            case let .success(response) where response.statusCode == 429: 5
            default: 2
            }
            let backoff = baseDelay * Double(1 << retries) * Double.random(in: 1 ... 1.25)
            let delay = max(minimumDelay, backoff)
            guard delay <= remainingWait else { return try result.get() }
            remainingWait -= delay
            retries += 1
            await onRetry?(retries)
            try await wait(.seconds(delay))
        }
    }
}
