public import Foundation

public struct CoachHTTPRequest: Sendable {
    public let url: URL
    public let authorization: String
    public let body: Data
}

public struct CoachHTTPResponse: Sendable {
    public let statusCode: Int
    public let body: Data
    public init(statusCode: Int, body: Data) {
        self.statusCode = statusCode
        self.body = body
    }
}

public protocol CoachHTTPTransport: Sendable {
    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse
}

public enum BYOKCoachError: Error {
    case invalidEndpoint, missingKey, requestFailed, invalidResponse
}

public struct OpenAICoachProvider: CoachProviderProtocol {
    public let backendKind = CoachBackendKind.byokOpenAI
    private let apiKey: String
    private let transport: any CoachHTTPTransport

    public init(apiKey: String, transport: any CoachHTTPTransport) {
        self.apiKey = apiKey
        self.transport = transport
    }

    public func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw BYOKCoachError.missingKey
        }
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            throw BYOKCoachError.invalidEndpoint
        }
        let scores = request.scores
        func bucket(_ score: Int) -> String {
            if score < 40 {
                return "low"
            }
            if score < 70 {
                return "medium"
            }
            return "high"
        }
        let context = "physique: \(bucket(scores.physique)), longevity: \(bucket(scores.longevity)), "
            + "strength: \(bucket(scores.strength)), consistency: \(bucket(scores.consistency)), "
            + "readiness: \(bucket(scores.readiness))"
        let payload = Payload(
            model: "gpt-4o-mini",
            messages: [
                Message(
                    role: "system",
                    content: "Give a brief supportive coaching suggestion. "
                        + "Return JSON with headline, oneNextAction, and explanation. Avoid medical advice."
                ),
                Message(role: "user", content: PrivacyRedactor().redact(context)),
            ],
            responseFormat: ResponseFormat(type: "json_object")
        )
        let body = try JSONEncoder().encode(payload)
        let result = try await transport.send(CoachHTTPRequest(
            url: url,
            authorization: "Bearer \(apiKey)",
            body: body
        ))
        guard (200 ..< 300).contains(result.statusCode) else { throw BYOKCoachError.requestFailed }
        guard
            let content = try JSONDecoder().decode(Completion.self, from: result.body).choices.first?.message
                .content,
            let data = content.data(using: .utf8) else { throw BYOKCoachError.invalidResponse }
        return try JSONDecoder().decode(CoachingBriefResponse.self, from: data)
    }
}

private struct Message: Codable { let role: String; let content: String }
private struct ResponseFormat: Encodable { let type: String }
private struct Payload: Encodable {
    let model: String
    let messages: [Message]
    let responseFormat: ResponseFormat
    enum CodingKeys: String, CodingKey { case model, messages; case responseFormat = "response_format" }
}

private struct Completion: Decodable {
    struct ResponseMessage: Decodable { let content: String }
    struct Choice: Decodable { let message: ResponseMessage }
    let choices: [Choice]
}
