public import Foundation

public struct CoachHTTPRequest: Sendable {
    public let url: URL
    public let method: String
    public let headers: [String: String]
    public let body: Data

    public init(url: URL, method: String = "POST", headers: [String: String], body: Data = Data()) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }
}

public struct CoachHTTPResponse: Sendable {
    public let statusCode: Int
    public let body: Data
    public let retryAfter: String?

    public init(statusCode: Int, body: Data, retryAfter: String? = nil) {
        self.statusCode = statusCode
        self.body = body
        self.retryAfter = retryAfter
    }
}

public protocol CoachHTTPTransport: Sendable {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse
}

public enum BYOKCoachError: Error, Equatable, Sendable {
    case invalidEndpoint
    case missingKey
    case requestFailed
    case requestTimedOut
    case interruptedTool
    case providerRejected(statusCode: Int, message: String?)
    case invalidResponse
}

public enum BYOKPlatform: String, CaseIterable, Sendable {
    case openAI = "openai"
    case anthropic
    case gemini

    func headers(apiKey: String) -> [String: String] {
        switch self {
        case .openAI: ["Authorization": "Bearer \(apiKey)"]
        case .anthropic: ["x-api-key": apiKey, "anthropic-version": "2023-06-01"]
        case .gemini: ["x-goog-api-key": apiKey]
        }
    }
}
