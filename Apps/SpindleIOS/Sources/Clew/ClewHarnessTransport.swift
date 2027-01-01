import Foundation
import SpindleClew

/// HTTPS transport for BYOK AI harness calls restricted to official OpenAI, Anthropic, and Gemini hosts.
struct BYOKHarnessURLSessionTransport: ClewHTTPTransport {
    func send(_ request: ClewHTTPRequest) async throws -> ClewHTTPResponse {
        let urlRequest = try makeURLRequest(request)
        let session = makeSession()
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw BYOKClewError.invalidResponse
        }
        return ClewHTTPResponse(
            statusCode: http.statusCode,
            body: data,
            retryAfter: http.value(forHTTPHeaderField: "Retry-After")
        )
    }

    func makeURLRequest(_ request: ClewHTTPRequest) throws -> URLRequest {
        guard BYOKHarnessConfig.isAllowedHarnessHost(request.url) else {
            throw BYOKClewError.invalidEndpoint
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

        return urlRequest
    }

    func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 45
        return URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }
}
