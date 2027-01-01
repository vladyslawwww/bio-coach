import Foundation
import SpindleCoach
import Testing

struct CoachPublicSearchTests {
    @Test("Exa sends a bounded public query and returns HTTPS citation excerpts")
    func exaSearch() async throws {
        let response = """
        {"results":[{"title":"Paper","url":"https://example.org/study","highlights":["trial"]},
        {"title":"Invalid","url":"javascript:alert(1)"}]}
        """
        let transport = PublicSearchTransport(response: response)
        let rows = try await ExaSearchClient(transport: transport).search(
            "test person@example.org",
            key: "key"
        )
        let request = try #require(await transport.request)
        #expect(request.url.absoluteString == "https://api.exa.ai/search")
        #expect(request.headers["x-api-key"] == "key")
        let body = try #require(String(bytes: request.body, encoding: .utf8))
        #expect(!body.contains("person@example.org"))
        #expect(rows.map(\.excerpt) == ["trial"])
    }

    @Test("Gemini search uses a standalone public query and keeps citations apart from excerpts")
    func geminiSearch() async throws {
        let response = """
        {"candidates":[{"content":{"parts":[{"text":"private","thought":true},{"text":"summary"}]},
        "groundingMetadata":{"groundingChunks":[{"web":{"uri":"https://example.org","title":"Paper"}}]}}]}
        """
        let transport = PublicSearchTransport(response: response)
        let result = try await GeminiGroundedSearch.groundedGeminiSearch(
            query: "Training studies",
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "key"),
            transport: transport
        )
        let request = try #require(await transport.request)
        let body = try JSONDecoder().decode(BYOKJSONValue.self, from: request.body)
        #expect(body.objectValue?["tools"]?.arrayValue?.first?.objectValue?["google_search"] != nil)
        #expect(result.objectValue?["excerpt"]?.stringValue == "summary")
        #expect(result.objectValue?["citations"]?.arrayValue?.first?.objectValue?["title"]?
            .stringValue == "Paper")
    }

    @Test(
        "Search replies are read up to 256 KB, and not a byte more",
        arguments: [(262_144, true), (262_145, false)]
    )
    func replyLimit(bytes: Int, isRead: Bool) async {
        let exa = PublicSearchTransport(response: padded(#"{"results":[]}"#, to: bytes))
        let rows = try? await ExaSearchClient(transport: exa).search("sleep", key: "key")
        #expect((rows != nil) == isRead)

        let gemini = PublicSearchTransport(response: padded("""
        {"candidates":[{"content":{"parts":[{"text":"summary"}]},
        "groundingMetadata":{"groundingChunks":[{"web":{"uri":"https://example.org","title":"Paper"}}]}}]}
        """, to: bytes))
        let result = try? await GeminiGroundedSearch.groundedGeminiSearch(
            query: "sleep",
            config: BYOKHarnessConfig(platform: .gemini, apiKey: "key"),
            transport: gemini
        )
        #expect((result != nil) == isRead)
    }

    private func padded(_ json: String, to bytes: Int) -> String {
        json + String(repeating: " ", count: bytes - json.utf8.count)
    }

    @Test("Public topics pass unchanged apart from outer whitespace")
    func publicTopicsPass() {
        #expect(PublicSearchQuery.prepare(" creatine 5 g trial 2024 \n", personalTerms: ["Sam"])
            == "creatine 5 g trial 2024")
        #expect(PublicSearchQuery.prepare("samsung watch HRV accuracy", personalTerms: ["Sam", " "]) != nil)
        for query in [
            "creatine trials 2020-2024",
            "protein trials 2019 2024",
            "HRV 2019–2024 review",
            "5-3-1 squat", "40/30/30 macro split",
        ] {
            #expect(PublicSearchQuery.prepare(query, personalTerms: []) == query)
        }
        let longest = String(repeating: "a", count: PublicSearchQuery.maximumLength)
        #expect(PublicSearchQuery.prepare(longest, personalTerms: []) == longest)
        #expect(PublicSearchQuery.prepare(longest + "a", personalTerms: []) == nil)
    }

    @Test("Queries with personal details never leave the device", arguments: [
        "", "  ", "is SÁM lee deficient in iron", "whey for person@example.org",
        "clinic 555-0100-22", "record 12345678",
        "call 555.010.0022", "(555) 010-0022", "+48 (22) 555 01 22", "call 555 010 1987",
        "born 3/7/1987", "born 12/31/87", "born 7.3.1987", "born 1987-3-7",
        "born 1987-12-31", "call 9123 2045", "call 2045 9123",
    ])
    func personalQueriesAreBlocked(query: String) {
        #expect(PublicSearchQuery.prepare(query, personalTerms: ["Sam Lee"]) == nil)
    }
}

private actor PublicSearchTransport: CoachHTTPTransport {
    let response: String
    private(set) var request: CoachHTTPRequest?

    init(response: String) {
        self.response = response
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        self.request = request
        return CoachHTTPResponse(statusCode: 200, body: Data(response.utf8))
    }
}
