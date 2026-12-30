import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

private actor FakeTransport: CoachHTTPTransport {
    var requests: [CoachHTTPRequest] = []
    let status: Int
    let body: Data

    init(status: Int = 200, body: String = """
    {"choices":[{"message":{"content":
    "{\\"headline\\":\\"Today\\",\\"oneNextAction\\":\\"Walk\\",\\"explanation\\":\\"Start small\\"}"}}]}
    """) {
        self.status = status
        self.body = Data(body.utf8)
    }

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        requests.append(request)
        return CoachHTTPResponse(statusCode: status, body: body)
    }

    func captured() -> [CoachHTTPRequest] {
        requests
    }
}

@Suite("BYOK privacy")
struct BYOKCoachTests {
    struct ProviderExample: Sendable {
        let platform: BYOKPlatform
        let endpoint: String
        let keyHeader: String
        let encoding: String
        let response: String
        let action: String

        static let examples = [
            Self(
                platform: .anthropic,
                endpoint: "https://api.anthropic.com/v1/messages",
                keyHeader: "x-api-key",
                encoding: "output_config",
                response: #"""
                {"content":[{"type":"text","text":
                "{\"headline\":\"Today\",\"oneNextAction\":\"Walk\",\"explanation\":\"Start small\"}"}]}
                """#,
                action: "Walk"
            ),
            Self(
                platform: .gemini,
                endpoint: "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent",
                keyHeader: "x-goog-api-key",
                encoding: "responseJsonSchema",
                response: #"""
                {"candidates":[{"content":{"parts":[{"text":"hidden reasoning","thought":true},{"text":
                "{\"headline\":\"Today\",\"oneNextAction\":\"Rest\",\"explanation\":\"Recover first\"}"}]}}]}
                """#,
                action: "Rest"
            ),
        ]
    }

    @Test(
        "FAC-3 external providers receive only coarse scores with provider-scoped credentials",
        arguments: ProviderExample.examples
    )
    func additionalProviders(example: ProviderExample) async throws {
        let request = CoachingBriefRequest(
            scores: CoachPillarScores(
                physique: 19,
                longevity: 51,
                strength: 82,
                consistency: 55,
                readiness: 23
            ),
            findings: [],
            gymROI: nil,
            userGoalNote: "Keep athlete@example.com private"
        )
        let transport = FakeTransport(body: example.response)
        let provider = BYOKCoachProvider(platform: example.platform, apiKey: "fake-key", transport: transport)
        let brief = try await provider.generateDailyBrief(request: request)
        #expect(brief.oneNextAction == example.action)
        let sent = try #require(await transport.captured().first)
        #expect(sent.url.absoluteString == example.endpoint)
        #expect(sent.headers[example.keyHeader] == "fake-key")
        if example.platform == .anthropic {
            #expect(sent.headers["anthropic-version"] == "2023-06-01")
        }
        let body = try #require(String(data: sent.body, encoding: .utf8))
        #expect(body.contains(example.encoding))
        #expect(body.contains("physique: low"))
        #expect(body.contains("strength: high"))
        #expect(!body.contains("athlete@example.com"))
        #expect(!body.contains("fake-key"))
        #expect(!body.contains("strength: 82"))
    }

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
    func missingKey() async {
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

    @Test func exerciseGenerationRequiresAKeyBeforeSending() async {
        let transport = FakeTransport()
        let provider = OpenAICoachProvider(apiKey: " ", transport: transport)
        let request = ExerciseGenerationRequest(stimulus: .pull, availableEquipment: [])
        await #expect(throws: BYOKCoachError.missingKey) {
            try await provider.generateExercise(request: request)
        }
        let newlineProvider = OpenAICoachProvider(apiKey: "sk-valid\ninjected", transport: transport)
        await #expect(throws: BYOKCoachError.invalidEndpoint) {
            try await newlineProvider.generateExercise(request: request)
        }
        #expect(await transport.captured().isEmpty)
    }

    @Test("AC-3 reports provider failures")
    func providerFailure() async {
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
