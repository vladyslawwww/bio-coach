import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

struct OpenAICoachTests {
    private let request = CoachingBriefRequest(
        scores: CoachPillarScores(physique: 39, longevity: 40, strength: 69, consistency: 70, readiness: 88),
        findings: [
            CorrelationFinding(
                id: "private-pattern",
                triggerSummary: "Dentist with Alice",
                outcomeSummary: "Call Bob",
                effectDelta: 0.75,
                sampleSize: 17,
                actionableNudge: "Bring medical notes"
            ),
        ],
        gymROI: GymMembershipROI(monthlyFee: 123.45, currencyCode: "PLN", visitsInPeriod: 4),
        userGoalNote: "Private note from alice@example.com"
    )

    @Test("AC-2 saving an API key does not give OpenAI permission")
    func requiresConsent() async throws {
        let transport = TransportStub()
        let coach = OpenAICoach(secrets: SecretStub(), transport: transport)
        try await coach.saveKey("sample-key")

        #expect(await coach.suggestion(for: request) == .consentRequired)
        #expect(await transport.request == nil)
    }

    @Test("AC-2 the HTTP body contains only the approved score bands and provider instructions")
    func sendsScopedPayload() async throws {
        let transport = TransportStub()
        let coach = OpenAICoach(secrets: SecretStub(), transport: transport)
        try await coach.saveKey("sample-key")

        let result = await coach.suggestion(for: request, shareScoreBands: true)
        guard case let .suggestion(brief) = result else {
            Issue.record("Expected the decoded OpenAI brief")
            return
        }
        #expect(brief.oneNextAction == "Take a short walk")

        let outbound = try #require(await transport.request)
        #expect(outbound.url?.absoluteString == "https://api.openai.com/v1/chat/completions")
        #expect(outbound.httpMethod == "POST")
        #expect(outbound.value(forHTTPHeaderField: "Authorization") == "Bearer sample-key")
        let body = try #require(outbound.httpBody)
        let payload = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(payload.keys) == ["model", "messages", "response_format", "store"])
        #expect(payload["store"] as? Bool == false)
        let messages = try #require(payload["messages"] as? [[String: String]])
        #expect(messages.map { $0["role"] } == ["system", "user"])
        let bands = "Physique: low, Longevity: medium, Strength: medium, Consistency: high, Readiness: high"
        #expect(messages.last == ["role": "user", "content": bands])
        let encoded = try #require(String(bytes: body, encoding: .utf8))
        for privateValue in ["Alice", "Bob", "alice@", "notes", "123.45", "sample-key", "88"] {
            #expect(!encoded.contains(privateValue))
        }
    }

    @Test("AC-3 consent without credentials sends no request")
    func missingCredentials() async {
        let transport = TransportStub()
        let coach = OpenAICoach(secrets: SecretStub(), transport: transport)

        #expect(await coach.suggestion(for: request, shareScoreBands: true) == .missingKey)
        #expect(await transport.request == nil)
    }

    @Test("AC-3 a replacement key is used and removal blocks further requests")
    func keyLifecycle() async throws {
        let secrets = SecretStub()
        let transport = TransportStub()
        let settings = OpenAICoach(secrets: secrets, transport: transport)
        let reopenedCoach = OpenAICoach(secrets: secrets, transport: transport)

        try await settings.saveKey("first-key")
        #expect(try await reopenedCoach.hasKey())
        try await settings.saveKey("  replacement-key\n")
        _ = await reopenedCoach.suggestion(for: request, shareScoreBands: true)
        let authorized = await transport.request?.value(forHTTPHeaderField: "Authorization")
        #expect(authorized == "Bearer replacement-key")

        try await settings.removeKey()
        #expect(try await !reopenedCoach.hasKey())
        #expect(await reopenedCoach.suggestion(for: request, shareScoreBands: true) == .missingKey)
        #expect(await transport.requestCount == 1)
    }

    @Test("AC-3 an invalid key cannot replace a saved key", arguments: [" ", "key\nheader"])
    func invalidKey(input: String) async throws {
        let transport = TransportStub()
        let coach = OpenAICoach(secrets: SecretStub(), transport: transport)
        try await coach.saveKey("first-key")

        await #expect(throws: (any Error).self) {
            try await coach.saveKey(input)
        }
        _ = await coach.suggestion(for: request, shareScoreBands: true)
        #expect(await transport.request?.value(forHTTPHeaderField: "Authorization") == "Bearer first-key")
    }

    @Test(
        "AC-3 provider failures give the caller an unavailable result",
        arguments: [TransportFailure.http, .network, .decode, .invalidBrief]
    )
    func requestFailure(failure: TransportFailure) async throws {
        let coach = OpenAICoach(secrets: SecretStub(), transport: TransportStub(failure: failure))
        try await coach.saveKey("sample-key")

        #expect(await coach.suggestion(for: request, shareScoreBands: true) == .unavailable)
    }

    enum TransportFailure: Error {
        case http, network, decode, invalidBrief
    }

    private actor SecretStub: SecretStoreProtocol {
        private var values: [String: String] = [:]

        func saveSecret(_ value: String, forKey key: String) {
            values[key] = value
        }

        func readSecret(forKey key: String) -> String? {
            values[key]
        }

        func deleteSecret(forKey key: String) {
            values.removeValue(forKey: key)
        }
    }

    private actor TransportStub: CoachHTTPTransport {
        private(set) var request: URLRequest?
        private(set) var requestCount = 0
        private let failure: TransportFailure?

        init(failure: TransportFailure? = nil) {
            self.failure = failure
        }

        func send(_ request: URLRequest) async throws -> (body: Data, statusCode: Int) {
            self.request = request
            requestCount += 1
            switch failure {
            case .http:
                return (Data(Self.response.utf8), 503)
            case .network:
                throw TransportFailure.network
            case .decode:
                return (Data("invalid response".utf8), 200)
            case .invalidBrief:
                return (Data(#"{"choices":[{"message":{"content":"{}"}}]}"#.utf8), 200)
            case nil:
                return (Data(Self.response.utf8), 200)
            }
        }

        private static let response = #"""
        {"choices":[{"message":{"content":
        "{\"headline\":\"Today\",\"oneNextAction\":\"Take a short walk\",\"explanation\":\"Start small\"}"}}]}
        """#
    }
}
