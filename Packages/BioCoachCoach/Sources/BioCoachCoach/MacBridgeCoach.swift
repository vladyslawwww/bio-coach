public import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public protocol MacBridgeTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (body: Data, statusCode: Int)
}

public enum MacBridgeResult: Equatable, Sendable {
    case suggestion(CoachingBriefResponse)
    case local(CoachingBriefResponse, Fallback)

    public enum Fallback: Equatable, Sendable {
        case consentRequired
        case unpaired
        case unauthorized
        case unavailable
    }
}

public struct MacBridgeCoach: Sendable {
    private static let keyID = CoachBackendKind.macCompanionBridge.rawValue
    private let secrets: any SecretStoreProtocol
    private let transport: any MacBridgeTransport

    public init(secrets: any SecretStoreProtocol, transport: any MacBridgeTransport) {
        self.secrets = secrets
        self.transport = transport
    }

    @discardableResult
    public func pair(endpoint: String, token: String) async throws -> String {
        let pairing = try MacBridgePairing(
            endpoint: endpoint,
            token: token.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let response = try await transport.send(request(for: .pair, pairing: pairing))
        if response.statusCode == 401 || response.statusCode == 403 {
            throw MacBridgeError.unauthorized
        }
        guard response.statusCode == 204 else { throw MacBridgeError.unavailable }

        // One Keychain item keeps the endpoint and token in sync during replacement.
        let data = try JSONEncoder().encode(pairing)
        guard let value = String(bytes: data, encoding: .utf8) else { throw MacBridgeError.unavailable }
        try await secrets.saveSecret(value, forKey: Self.keyID)
        return pairing.endpoint.absoluteString
    }

    public func pairedEndpoint() async throws -> String? {
        try await readPairing()?.endpoint.absoluteString
    }

    public func unpair() async throws {
        try await secrets.deleteSecret(forKey: Self.keyID)
    }

    public func suggestion(
        for context: CoachingBriefRequest,
        local: CoachingBriefResponse,
        shareScoreBands: Bool = false
    ) async -> MacBridgeResult {
        guard shareScoreBands else { return .local(local, .consentRequired) }
        do {
            guard let pairing = try await readPairing() else { return .local(local, .unpaired) }
            var request = request(for: .coach, pairing: pairing)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(PrivacyRedactor().bridgeScoreBands(context.scores))
            let response = try await transport.send(request)
            if
                response.statusCode == 401 || response
                    .statusCode == 403
            {
                return .local(local, .unauthorized)
            }
            guard response.statusCode == 200, response.body.count <= MacBridgeService.responseLimit else {
                return .local(local, .unavailable)
            }
            let brief = try JSONDecoder().decode(CoachingBriefResponse.self, from: response.body)
            guard brief.isUsableBridgeBrief else { return .local(local, .unavailable) }
            return .suggestion(brief)
        } catch {
            return .local(local, .unavailable)
        }
    }

    private func readPairing() async throws -> MacBridgePairing? {
        guard let value = try await secrets.readSecret(forKey: Self.keyID) else { return nil }
        return try JSONDecoder().decode(MacBridgePairing.self, from: Data(value.utf8))
    }

    private func request(for route: MacBridgeRoute, pairing: MacBridgePairing) -> URLRequest {
        var request = URLRequest(url: pairing.endpoint.appending(path: route.rawValue))
        request.httpMethod = "POST"
        request.setValue("Bearer \(pairing.token)", forHTTPHeaderField: "Authorization")
        return request
    }
}
