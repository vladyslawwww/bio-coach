import Foundation

public struct ExaSearchClient: Sendable {
    public struct Result: Sendable {
        public let title: String
        public let url: String
        public let excerpt: String
    }

    private struct Request: Encodable {
        struct Contents: Encodable {
            let highlights = true
        }

        let query: String
        let numResults = 5
        let type = "auto"
        let contents = Contents()
    }

    private struct Response: Decodable {
        struct Hit: Decodable {
            let title: String?
            let url: String
            let highlights: [String]?
            let text: String?
        }

        let results: [Hit]
    }

    private let transport: any CoachHTTPTransport

    public init(transport: any CoachHTTPTransport) {
        self.transport = transport
    }

    public func search(_ query: String, key: String) async throws -> [Result] {
        let cleaned = PrivacyRedactor().redact(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !cleaned.isEmpty, cleaned.count <= 120 else {
            throw BYOKCoachError.invalidResponse
        }
        guard let url = URL(string: "https://api.exa.ai/search") else {
            throw BYOKCoachError.invalidEndpoint
        }
        let response = try await transport.send(CoachHTTPRequest(
            url: url,
            headers: ["x-api-key": key],
            body: JSONEncoder().encode(Request(query: cleaned))
        ))
        guard (200 ..< 300).contains(response.statusCode) else {
            throw BYOKCoachError.providerRejected(statusCode: response.statusCode, message: nil)
        }
        guard response.body.count <= 262_144 else { throw BYOKCoachError.invalidResponse }
        let decoded = try JSONDecoder().decode(Response.self, from: response.body)
        return decoded.results.prefix(5).compactMap { hit in
            guard let url = URL(string: hit.url), url.scheme == "https", url.host() != nil else { return nil }
            let excerpt = hit.highlights?.joined(separator: "\n") ?? hit.text ?? ""
            return Result(title: String((hit.title ?? "").prefix(180)), url: hit.url, excerpt: String(
                excerpt.prefix(2400)
            ))
        }
    }
}
