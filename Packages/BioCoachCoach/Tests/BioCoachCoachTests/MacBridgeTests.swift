import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

private actor InMemorySecretStore: SecretStoreProtocol {
    private var secrets: [String: String] = [:]

    func saveSecret(_ value: String, forKey key: String) async throws {
        secrets[key] = value
    }

    func readSecret(forKey key: String) async throws -> String? {
        secrets[key]
    }

    func deleteSecret(forKey key: String) async throws {
        secrets.removeValue(forKey: key)
    }
}

private actor RecordingBridgeRunner: MacBridgeRunner {
    private(set) var lastTool: MacBridgeTool?
    private(set) var lastPrompt: String?
    private let responseText: String

    init(responseText: String) {
        self.responseText = responseText
    }

    func run(tool: MacBridgeTool, prompt: String) async throws -> String {
        lastTool = tool
        lastPrompt = prompt
        return responseText
    }
}

private struct MockBridgeTransport: CoachHTTPTransport {
    let statusCode: Int
    let responseBody: Data
    let shouldThrow: Bool

    func send(_ request: CoachHTTPRequest) async throws -> CoachHTTPResponse {
        if shouldThrow {
            throw MacBridgeError.requestFailed
        }
        return CoachHTTPResponse(statusCode: statusCode, body: responseBody)
    }
}

@Suite("Authenticated Mac Subscription Bridge (#29)")
struct MacBridgeTests {
    private let validSecret = String(repeating: "a1b2c3d4", count: 4)
    private let sampleRequest = CoachingBriefRequest(
        scores: CoachPillarScores(physique: 72, longevity: 68, strength: 80, consistency: 75, readiness: 64),
        findings: [],
        gymROI: nil,
        userGoalNote: "Contact athlete@example.com before evening gym"
    )
    private let offlineFallback = CoachingBriefResponse(
        headline: "Offline brief",
        oneNextAction: "Do a 15-min Minimum Viable Session.",
        explanation: "Deterministic local coaching remains ready offline."
    )

    @Test("AC-1 & AC-2: Authenticates pairing secret, redacts PII, and returns structured brief via fake CLI")
    func authenticatesRedactsAndRunsFakeCLI() async throws {
        let store = InMemorySecretStore()
        try await store.saveSecret(validSecret, forKey: "mac-bridge")
        let responseJSON = """
        {"headline":"Bridge Ready","oneNextAction":"Hit 3 sets","explanation":"Redacted summary used."}
        """
        let runner = RecordingBridgeRunner(responseText: responseJSON)
        let service = MacBridgeService(secretStore: store, secretKey: "mac-bridge", runner: runner)

        let brief = try await service.generate(secret: validSecret, tool: .claude, request: sampleRequest)
        #expect(brief.headline == "Bridge Ready")
        #expect(brief.oneNextAction == "Hit 3 sets")
        #expect(await runner.lastTool == .claude)
        let capturedPrompt = await runner.lastPrompt ?? ""
        #expect(!capturedPrompt.contains("athlete@example.com"))
        #expect(capturedPrompt.contains("[REDACTED_EMAIL]"))
    }

    @Test("AC-1 & AC-3: Rejects wrong or short pairing secrets without leaking secrets in error text")
    func rejectsInvalidAndWrongSecretsWithoutLeaking() async throws {
        let store = InMemorySecretStore()
        try await store.saveSecret("too-short", forKey: "mac-bridge")
        let runner = RecordingBridgeRunner(responseText: "{}")
        let service = MacBridgeService(secretStore: store, secretKey: "mac-bridge", runner: runner)

        await #expect(throws: MacBridgeError.invalidPairingSecret) {
            _ = try await service.generate(secret: "too-short", tool: .codex, request: sampleRequest)
        }

        try await store.saveSecret(validSecret, forKey: "mac-bridge")
        let wrongSecret = String(repeating: "z9y8x7w6", count: 4)
        do {
            _ = try await service.generate(secret: wrongSecret, tool: .codex, request: sampleRequest)
            Issue.record("Expected unauthorized error for mismatched pairing secret.")
        } catch let error as MacBridgeError {
            #expect(error == .unauthorized)
            let desc = error.localizedDescription
            #expect(!desc.contains(validSecret))
            #expect(!desc.contains(wrongSecret))
            #expect(!desc.contains("athlete@example.com"))
        }
    }

    @Test(
        "AC-1 & AC-2: Enforces HTTPS or loopback endpoint and falls back to offline coaching when unreachable"
    )
    func validatesEndpointAndFallsBackOffline() async throws {
        let store = InMemorySecretStore()
        try await store.saveSecret(validSecret, forKey: "mac-bridge")
        let insecureURL = try #require(URL(string: "http://192.168.1.40:8443/brief"))
        let secureURL = try #require(URL(string: "https://mac-bridge.tailnet.ts.net/brief"))
        let loopbackURL = try #require(URL(string: "http://127.0.0.1:8787/brief"))

        #expect(!MacBridgeCoachProvider.isAllowedEndpoint(insecureURL))
        #expect(MacBridgeCoachProvider.isAllowedEndpoint(secureURL))
        #expect(MacBridgeCoachProvider.isAllowedEndpoint(loopbackURL))

        let failingProvider = MacBridgeCoachProvider(
            endpointURL: secureURL,
            tool: .claude,
            secretStore: store,
            secretKey: "mac-bridge",
            transport: MockBridgeTransport(statusCode: 503, responseBody: Data(), shouldThrow: true)
        )
        let fallbackResult = await failingProvider.generateDailyBriefOrFallback(
            request: sampleRequest,
            fallback: offlineFallback
        )
        #expect(fallbackResult.brief == offlineFallback)
        #expect(fallbackResult.error == .requestFailed)
    }

    @Test("AC-2: Succeeds over authenticated transport and rejects HTTP 401")
    func handlesAuthenticatedTransportAndUnauthorizedStatus() async throws {
        let store = InMemorySecretStore()
        try await store.saveSecret(validSecret, forKey: "mac-bridge")
        let endpoint = try #require(URL(string: "https://mac-bridge.tailnet.ts.net/brief"))
        let payload = try JSONEncoder().encode(
            CoachingBriefResponse(
                headline: "Mac Sub Brief",
                oneNextAction: "Walk 15 min after lunch",
                explanation: "Keeps NEAT steady on a busy day."
            )
        )

        let okProvider = MacBridgeCoachProvider(
            endpointURL: endpoint,
            tool: .codex,
            secretStore: store,
            secretKey: "mac-bridge",
            transport: MockBridgeTransport(statusCode: 200, responseBody: payload, shouldThrow: false)
        )
        let ok = try await okProvider.generateDailyBrief(request: sampleRequest)
        #expect(ok.headline == "Mac Sub Brief")

        let unauthProvider = MacBridgeCoachProvider(
            endpointURL: endpoint,
            tool: .codex,
            secretStore: store,
            secretKey: "mac-bridge",
            transport: MockBridgeTransport(statusCode: 401, responseBody: Data(), shouldThrow: false)
        )
        let fallback = await unauthProvider.generateDailyBriefOrFallback(
            request: sampleRequest,
            fallback: offlineFallback
        )
        #expect(fallback.brief == offlineFallback)
        #expect(fallback.error == .unauthorized)
    }
}
