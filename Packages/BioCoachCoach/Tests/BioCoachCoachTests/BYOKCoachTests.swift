import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

private actor FakeTransport: CoachHTTPTransport {
    var requests: [CoachHTTPRequest] = []
    let status: Int

    init(status: Int = 200) {
        self.status = status
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        requests.append(request)
        return CoachHTTPResponse(statusCode: status, body: Data("""
        {"choices":[{"message":{"content":
        "{\\"headline\\":\\"Today\\",\\"oneNextAction\\":\\"Walk\\",\\"explanation\\":\\"Start small\\"}"}}]}
        """.utf8))
    }

    func captured() -> [CoachHTTPRequest] {
        requests
    }
}

@Suite("BYOK privacy")
struct BYOKCoachTests {
    @Test("AC-2 sends only score buckets through the injected transport")
    func scopedRequest() async throws {
        let transport = FakeTransport()
        let provider = OpenAICoachProvider(apiKey: "secret-key", transport: transport)
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 20,
                longevity: 50,
                strength: 80,
                consistency: 50,
                readiness: 20
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: "private athlete@example.com"
        )
        let response = try await provider.generateDailyBrief(request: request)
        #expect(response.oneNextAction == "Walk")
        let sent = try #require(await transport.captured().first)
        let body = try #require(String(data: sent.body, encoding: .utf8))
        #expect(sent.url.absoluteString == "https://api.openai.com/v1/chat/completions")
        #expect(!body.contains("athlete@example.com"))
        #expect(!body.contains("secret-key"))
        #expect(body.contains("low"))
        #expect(body.contains("high"))
    }

    @Test("AC-3 rejects a missing key before transport")
    func missingKey() async throws {
        let transport = FakeTransport()
        let provider = OpenAICoachProvider(apiKey: " ", transport: transport)
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 20,
                longevity: 50,
                strength: 80,
                consistency: 50,
                readiness: 20
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: ""
        )
        await #expect(throws: BYOKCoachError.missingKey) {
            try await provider.generateDailyBrief(request: request)
        }
        #expect(await transport.captured().isEmpty)
    }

    @Test("AC-3 reports provider failures")
    func providerFailure() async throws {
        let provider = OpenAICoachProvider(apiKey: "key", transport: FakeTransport(status: 429))
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 20,
                longevity: 50,
                strength: 80,
                consistency: 50,
                readiness: 20
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: ""
        )
        await #expect(throws: BYOKCoachError.requestFailed) {
            try await provider.generateDailyBrief(request: request)
        }
    }

    @Test("Score bucket boundaries use medium at 40 and high at 70")
    func bucketBoundaries() async throws {
        let transport = FakeTransport()
        let provider = OpenAICoachProvider(apiKey: "key", transport: transport)
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 40,
                longevity: 70,
                strength: 39,
                consistency: 69,
                readiness: 100
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: ""
        )
        _ = try await provider.generateDailyBrief(request: request)
        let sent = try #require(await transport.captured().first)
        let body = try #require(String(data: sent.body, encoding: .utf8))
        #expect(body.contains("physique: medium"))
        #expect(body.contains("longevity: high"))
        #expect(body.contains("strength: low"))
        #expect(body.contains("consistency: medium"))
    }
}
