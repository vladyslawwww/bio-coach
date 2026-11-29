public import Foundation

#if canImport(FoundationNetworking)
    public import FoundationNetworking
#endif

public protocol CoachHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (body: Data, statusCode: Int)
}

public enum OpenAICoachResult: Equatable, Sendable {
    case consentRequired
    case missingKey
    case unavailable
    case suggestion(CoachingBriefResponse)
}

public struct OpenAICoach: Sendable {
    private static let keyID = CoachBackendKind.byokOpenAI.rawValue
    private let secrets: any SecretStoreProtocol
    private let transport: any CoachHTTPTransport

    public init(secrets: any SecretStoreProtocol, transport: any CoachHTTPTransport) {
        self.secrets = secrets
        self.transport = transport
    }

    public func saveKey(_ input: String) async throws {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isUsableKey(key) else { throw KeyError.invalid }
        try await secrets.saveSecret(key, forKey: Self.keyID)
    }

    public func hasKey() async throws -> Bool {
        try await readKey() != nil
    }

    public func removeKey() async throws {
        try await secrets.deleteSecret(forKey: Self.keyID)
    }

    public func suggestion(
        for context: CoachingBriefRequest,
        shareScoreBands: Bool = false
    ) async -> OpenAICoachResult {
        guard shareScoreBands else { return .consentRequired }
        do {
            guard let key = try await readKey() else { return .missingKey }
            return try await send(scoreBands: PrivacyRedactor().scoreBands(context.scores), key: key)
        } catch {
            return .unavailable
        }
    }

    private func readKey() async throws -> String? {
        guard let key = try await secrets.readSecret(forKey: Self.keyID), Self.isUsableKey(key) else {
            return nil
        }
        return key
    }

    private static func isUsableKey(_ key: String) -> Bool {
        !key.isEmpty && key.utf8.allSatisfy { (0x21 ... 0x7E).contains($0) }
    }

    private func send(scoreBands: String, key: String) async throws -> OpenAICoachResult {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else { return .unavailable }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Payload(messages: [
            .init(role: "system", content: """
            Offer one brief, low-effort fitness or habit action using these score bands.
            Return JSON with headline, oneNextAction, and explanation. Avoid medical advice.
            """),
            .init(role: "user", content: scoreBands),
        ]))

        let response = try await transport.send(request)
        guard (200 ..< 300).contains(response.statusCode) else { return .unavailable }
        let decoder = JSONDecoder()
        let completion = try decoder.decode(Completion.self, from: response.body)
        guard let content = completion.choices.first?.message.content else { return .unavailable }
        let brief = try decoder.decode(CoachingBriefResponse.self, from: Data(content.utf8))
        guard [brief.oneNextAction, brief.explanation].allSatisfy({
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { return .unavailable }
        return .suggestion(brief)
    }

    private enum KeyError: Error {
        case invalid
    }

    private struct Payload: Encodable {
        struct Message: Encodable {
            let role: String
            let content: String
        }

        let model = "gpt-4o-mini"
        let messages: [Message]
        let responseFormat = ["type": "json_object"]
        let store = false

        enum CodingKeys: String, CodingKey {
            case model, messages, store
            case responseFormat = "response_format"
        }
    }

    private struct Completion: Decodable {
        struct Choice: Decodable {
            let message: Reply
        }

        struct Reply: Decodable {
            let content: String?
        }

        let choices: [Choice]
    }
}
