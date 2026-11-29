import BioCoachDomain
public import Foundation

/// Supported user-owned CLI tools that the Mac companion bridge may invoke directly.
public enum MacBridgeTool: String, Codable, Equatable, Sendable, CaseIterable {
    case claude
    case codex
}

/// Errors raised during Mac Bridge pairing, authentication, or coaching requests.
/// Error descriptions never include pairing secrets or user health notes.
public enum MacBridgeError: Error, LocalizedError, Equatable, Sendable {
    case unauthorized
    case invalidPairingSecret
    case invalidEndpoint
    case requestFailed
    case invalidResponse
    case responseTooLarge

    public var errorDescription: String? {
        switch self {
        case .unauthorized:
            "Mac Bridge rejected the pairing credential."
        case .invalidPairingSecret:
            "Pairing secret must be at least 32 characters and stored in Keychain."
        case .invalidEndpoint:
            "Bridge URL must use HTTPS or a local loopback address."
        case .requestFailed:
            "Mac Bridge could not be reached. Showing your local offline brief."
        case .invalidResponse:
            "Mac Bridge returned an unreadable coaching response."
        case .responseTooLarge:
            "Mac Bridge response exceeded the 16 KB safety limit."
        }
    }
}

/// Executes a supported CLI tool directly without invoking a shell.
public protocol MacBridgeRunner: Sendable {
    func run(tool: MacBridgeTool, prompt: String) async throws -> String
}

/// Wire payload exchanged between BioCoachIOS and BioCoachMacBridge.
public struct MacBridgeRequestPayload: Codable, Equatable, Sendable {
    public let tool: MacBridgeTool
    public let redactedSummary: String

    public init(tool: MacBridgeTool, redactedSummary: String) {
        self.tool = tool
        self.redactedSummary = redactedSummary
    }
}

/// Authenticated Mac-side request handler backed by Keychain secrets and an injected CLI runner.
public struct MacBridgeService: Sendable {
    public static let minimumSecretByteCount = 32
    public static let maximumResponseByteCount = 16384

    private let secretStore: any SecretStoreProtocol
    private let secretKey: String
    private let runner: any MacBridgeRunner

    public init(
        secretStore: any SecretStoreProtocol,
        secretKey: String,
        runner: any MacBridgeRunner
    ) {
        self.secretStore = secretStore
        self.secretKey = secretKey
        self.runner = runner
    }

    public func generate(
        secret: String,
        tool: MacBridgeTool,
        request: CoachingBriefRequest
    ) async throws -> CoachingBriefResponse {
        try await verifySecret(secret)
        let prompt = Self.buildRedactedPrompt(from: request)
        let raw = try await runner.run(tool: tool, prompt: prompt)
        guard raw.utf8.count <= Self.maximumResponseByteCount else {
            throw MacBridgeError.responseTooLarge
        }
        return Self.decodeBrief(from: raw)
    }

    public static func buildRedactedPrompt(from request: CoachingBriefRequest) -> String {
        let scores = request.scores
        let findingSummary = request.findings.prefix(3).map {
            "\($0.triggerSummary) -> \($0.outcomeSummary)"
        }.joined(separator: "; ")
        let goalNote = request.userGoalNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = """
        Provide one calm, ADHD-friendly daily coaching action as JSON with keys \
        headline, oneNextAction, and explanation. Avoid medical advice.
        Scores (0-100): physique=\(scores.physique), longevity=\(scores.longevity), \
        strength=\(scores.strength), consistency=\(scores.consistency), readiness=\(scores.readiness).
        Observed patterns: \(findingSummary.isEmpty ? "none" : findingSummary).
        Goal note: \(goalNote.isEmpty ? "none" : goalNote).
        """
        return PrivacyRedactor().redact(raw)
    }

    private func verifySecret(_ candidate: String) async throws {
        guard
            let stored = try await secretStore.readSecret(forKey: secretKey),
            stored.utf8.count >= Self.minimumSecretByteCount
        else {
            throw MacBridgeError.invalidPairingSecret
        }
        let expected = Array(stored.utf8)
        let actual = Array(candidate.utf8)
        guard actual.count == expected.count else { throw MacBridgeError.unauthorized }
        var diff: UInt8 = 0
        for (lhs, rhs) in zip(expected, actual) {
            diff |= lhs ^ rhs
        }
        guard diff == 0 else { throw MacBridgeError.unauthorized }
    }

    private static func decodeBrief(from raw: String) -> CoachingBriefResponse {
        if let data = raw.data(using: .utf8) {
            do {
                return try JSONDecoder().decode(CoachingBriefResponse.self, from: data)
            } catch {
                // Non-JSON plain-text CLI output falls back to structured brief below.
            }
        }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = cleaned.isEmpty ? "Take one small step today." : String(cleaned.prefix(240))
        return CoachingBriefResponse(
            headline: "Mac Bridge Coach",
            oneNextAction: summary,
            explanation: "Generated via your paired Mac CLI subscription using redacted summary data."
        )
    }
}

/// iPhone-side authenticated provider that calls the user's paired Mac Bridge over HTTPS or loopback.
public struct MacBridgeCoachProvider: CoachProviderProtocol {
    public let backendKind = CoachBackendKind.macCompanionBridge

    private let endpointURL: URL
    private let tool: MacBridgeTool
    private let secretStore: any SecretStoreProtocol
    private let secretKey: String
    private let transport: any CoachHTTPTransport

    public init(
        endpointURL: URL,
        tool: MacBridgeTool = .claude,
        secretStore: any SecretStoreProtocol,
        secretKey: String,
        transport: any CoachHTTPTransport
    ) {
        self.endpointURL = endpointURL
        self.tool = tool
        self.secretStore = secretStore
        self.secretKey = secretKey
        self.transport = transport
    }

    public static func isAllowedEndpoint(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else {
            return false
        }
        if scheme == "https" {
            return !host.isEmpty
        }
        if scheme == "http" {
            return host == "127.0.0.1" || host == "localhost" || host == "::1"
        }
        return false
    }

    public func generateDailyBrief(request: CoachingBriefRequest) async throws -> CoachingBriefResponse {
        guard Self.isAllowedEndpoint(endpointURL) else {
            throw MacBridgeError.invalidEndpoint
        }
        guard
            let secret = try await secretStore.readSecret(forKey: secretKey),
            secret.utf8.count >= MacBridgeService.minimumSecretByteCount
        else {
            throw MacBridgeError.invalidPairingSecret
        }
        let payload = MacBridgeRequestPayload(
            tool: tool,
            redactedSummary: MacBridgeService.buildRedactedPrompt(from: request)
        )
        let body = try JSONEncoder().encode(payload)
        let response: CoachHTTPResponse
        do {
            response = try await transport.send(
                CoachHTTPRequest(
                    url: endpointURL,
                    authorization: "Bearer \(secret)",
                    body: body
                )
            )
        } catch {
            throw MacBridgeError.requestFailed
        }
        if response.statusCode == 401 || response.statusCode == 403 {
            throw MacBridgeError.unauthorized
        }
        guard (200 ..< 300).contains(response.statusCode) else {
            throw MacBridgeError.requestFailed
        }
        guard response.body.count <= MacBridgeService.maximumResponseByteCount else {
            throw MacBridgeError.responseTooLarge
        }
        do {
            return try JSONDecoder().decode(CoachingBriefResponse.self, from: response.body)
        } catch {
            throw MacBridgeError.invalidResponse
        }
    }

    public func generateDailyBriefOrFallback(
        request: CoachingBriefRequest,
        fallback: CoachingBriefResponse
    ) async -> (brief: CoachingBriefResponse, error: MacBridgeError?) {
        do {
            let remote = try await generateDailyBrief(request: request)
            return (remote, nil)
        } catch let bridgeError as MacBridgeError {
            return (fallback, bridgeError)
        } catch {
            return (fallback, .requestFailed)
        }
    }
}
