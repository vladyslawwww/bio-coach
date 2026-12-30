import BioCoachCoach
import Foundation

/// HTTPS transport for BYOK AI harness calls restricted to official OpenAI, Anthropic, and Gemini hosts.
struct BYOKHarnessURLSessionTransport: CoachHTTPTransport {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        guard BYOKHarnessConfig.isAllowedHarnessHost(request.url) else {
            throw BYOKCoachError.invalidEndpoint
        }
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.timeoutInterval = 45
        for (field, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: field)
        }
        if request.method != "GET" {
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            urlRequest.httpBody = request.body
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        let session = URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw BYOKCoachError.invalidResponse
        }
        return CoachHTTPResponse(
            statusCode: http.statusCode,
            body: data,
            retryAfter: http.value(forHTTPHeaderField: "Retry-After")
        )
    }
}
