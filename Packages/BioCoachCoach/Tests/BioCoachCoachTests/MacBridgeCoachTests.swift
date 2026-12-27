import BioCoachCoach
import BioCoachDomain
import Foundation
import Testing

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

struct MacBridgeCoachTests {
    @Test("AC-1 authenticates before saving, replaces the pairing, and unpairs from the reopened coach")
    func pairingLifecycle() async throws {
        let secrets = CoachTestSecretStore()
        let transport = BridgeTransport()
        let coach = MacBridgeCoach(secrets: secrets, transport: transport)
        let reopened = MacBridgeCoach(secrets: secrets, transport: transport)

        try await coach.pair(endpoint: "https://first.example.com", token: Self.firstToken)
        await #expect(throws: MacBridgeError.unauthorized) {
            try await coach.pair(
                endpoint: "https://second.example.com",
                token: String(repeating: "c", count: 64)
            )
        }
        #expect(try await reopened.pairedEndpoint() == "https://first.example.com")
        try await reopened.pair(endpoint: "https://second.example.com/", token: Self.secondToken)
        #expect(try await coach.pairedEndpoint() == "https://second.example.com")

        try await reopened.unpair()
        #expect(try await coach.pairedEndpoint() == nil)
        let result = await coach.suggestion(for: context, local: local, shareScoreBands: true)
        #expect(result == .local(local, .unpaired))
    }

    @Test("AC-1 insecure endpoints and malformed tokens are rejected before any request")
    func unsafePairing() async {
        let transport = BridgeTransport()
        let coach = MacBridgeCoach(secrets: CoachTestSecretStore(), transport: transport)
        for endpoint in [
            "http://mac.example.com", "https://person:password@mac.example.com",
            "https://mac.example.com?token=x",
            "https://mac.example.com/#fragment", "https://mac.example.com/path", "https://localhost",
        ] {
            await #expect(throws: MacBridgeError.invalidPairing) {
                try await coach.pair(endpoint: endpoint, token: Self.firstToken)
            }
        }
        await #expect(throws: MacBridgeError.invalidPairing) {
            try await coach.pair(endpoint: "https://mac.example.com", token: "wrong\r\nheader")
        }
        #expect(await transport.request == nil)
    }

    @Test("AC-1 the real bridge service requires a valid token on both routes")
    func verifiesEachRequest() async {
        let secrets = CoachTestSecretStore()
        await secrets.saveSecret(Self.firstToken, forKey: MacBridgeService.serverTokenKey)
        let service = MacBridgeService(secrets: secrets, runner: FixtureRunner())
        let accepted = await service.respond(
            path: "/pair",
            authorization: "Bearer \(Self.firstToken)",
            body: Data()
        )
        #expect(accepted.statusCode == 204)
        for path in ["/pair", "/coach"] {
            for authorization in [nil, "Bearer \(Self.secondToken)"] {
                let denied = await service.respond(path: path, authorization: authorization, body: Data())
                #expect(denied.statusCode == 401)
                #expect(denied.body.isEmpty)
            }
        }
    }

    @Test("AC-2 the client sends exactly five bands only after a separate opt-in")
    func privateOutboundBody() async throws {
        let transport = BridgeTransport()
        let coach = MacBridgeCoach(secrets: CoachTestSecretStore(), transport: transport)
        try await coach.pair(endpoint: "https://first.example.com", token: Self.firstToken)

        let pairing = try #require(await transport.request)
        #expect(pairing.url?.absoluteString == "https://first.example.com/pair")
        #expect(pairing.httpBody == nil)
        #expect(await coach.suggestion(for: context, local: local) == .local(local, .consentRequired))
        #expect(await transport.request?.url?.path == "/pair")

        let result = await coach.suggestion(for: context, local: local, shareScoreBands: true)
        #expect(result == .suggestion(Self.suggestion))
        let request = try #require(await transport.request)
        #expect(request.url?.absoluteString == "https://first.example.com/coach")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.firstToken)")
        let data = try #require(request.httpBody)
        #expect(try JSONDecoder().decode([String: String].self, from: data) == [
            "physique": "low", "longevity": "medium", "strength": "medium", "consistency": "high",
            "readiness": "high",
        ])
    }

    @Test(
        "AC-3 HTTP, timeout, connection and decode failures preserve the exact local brief",
        arguments: Failure.allCases
    )
    func keepsLocalAction(failure: Failure) async throws {
        let coach = MacBridgeCoach(
            secrets: CoachTestSecretStore(),
            transport: BridgeTransport(failure: failure)
        )
        try await coach.pair(endpoint: "https://first.example.com", token: Self.firstToken)

        let fallback: MacBridgeResult.Fallback = failure == .unauthorized || failure == .forbidden
            ? .unauthorized : .unavailable
        #expect(await coach.suggestion(for: context, local: local, shareScoreBands: true) == .local(
            local,
            fallback
        ))
    }

    @Test("AC-3 accepts a valid JSON response at the 16 KiB limit and rejects larger payloads")
    func responseSizeLimitBoundary() async throws {
        let encoded = try JSONEncoder().encode(Self.suggestion)
        let limit = 16384
        let exactBody = encoded + Data(repeating: 0x20, count: limit - encoded.count)
        let exactCoach = MacBridgeCoach(
            secrets: CoachTestSecretStore(),
            transport: BridgeTransport(rawBody: exactBody)
        )
        try await exactCoach.pair(endpoint: "https://first.example.com", token: Self.firstToken)
        #expect(
            await exactCoach.suggestion(for: context, local: local, shareScoreBands: true)
                == .suggestion(Self.suggestion)
        )

        let oversizedBody = exactBody + Data([0x20])
        let oversizedCoach = MacBridgeCoach(
            secrets: CoachTestSecretStore(),
            transport: BridgeTransport(rawBody: oversizedBody)
        )
        try await oversizedCoach.pair(endpoint: "https://first.example.com", token: Self.firstToken)
        #expect(
            await oversizedCoach.suggestion(for: context, local: local, shareScoreBands: true)
                == .local(local, .unavailable)
        )
    }

    enum Failure: CaseIterable {
        case unauthorized, forbidden, network, timeout, bridgeError, invalidBrief
    }

    private let local = OfflineDailyCoach().brief(scores: nil, finding: nil)
    private static let suggestion = CoachingBriefResponse(
        headline: "Today",
        oneNextAction: "Take a walk",
        explanation: "Start small"
    )

    private let context = CoachingBriefRequest(
        scores: CoachPillarScores(physique: 39, longevity: 40, strength: 69, consistency: 70, readiness: 88),
        findings: [
            CorrelationFinding(
                id: "private-id",
                triggerSummary: "Appointment with Alice",
                outcomeSummary: "Call Bob",
                effectDelta: 0.75,
                sampleSize: 17,
                actionableNudge: "Bring private notes"
            ),
        ],
        gymROI: GymMembershipROI(monthlyFee: 123.45, currencyCode: "PLN", visitsInPeriod: 4),
        userGoalNote: "Private note from alice@example.com"
    )
    private static let firstToken = String(repeating: "a", count: 64)
    private static let secondToken = String(repeating: "b", count: 64)

    private struct FixtureRunner: MacBridgeRunner {
        func run(_ scoreBands: MacBridgeScoreBands) -> CoachingBriefResponse {
            suggestion
        }
    }

    private actor BridgeTransport: MacBridgeTransport {
        private(set) var request: URLRequest?

        private let failure: Failure?
        private let rawBody: Data?

        init(failure: Failure? = nil, rawBody: Data? = nil) {
            self.failure = failure
            self.rawBody = rawBody
        }

        func send(_ request: URLRequest) throws -> (body: Data, statusCode: Int) {
            self.request = request
            let auth = request.value(forHTTPHeaderField: "Authorization")
            let authorized = auth == "Bearer \(firstToken)" || auth == "Bearer \(secondToken)"
            guard authorized else { return (Data(), 401) }
            if request.url?.path == "/pair" {
                return (Data(), 204)
            }
            if let rawBody {
                return (rawBody, 200)
            }
            switch failure {
            case .unauthorized: return (Data(), 401)
            case .forbidden: return (Data(), 403)
            case .network: throw URLError(.notConnectedToInternet)
            case .timeout: throw URLError(.timedOut)
            case .bridgeError: return (Data(), 503)
            case .invalidBrief: return (Data("invalid".utf8), 200)
            case nil: return try (JSONEncoder().encode(suggestion), 200)
            }
        }
    }
}
