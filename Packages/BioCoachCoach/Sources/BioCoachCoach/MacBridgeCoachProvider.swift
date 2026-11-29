public import Foundation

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
        let response = try await sendRequest(payload: payload, secret: secret)
        return try decodeResponse(response)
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

    private func sendRequest(
        payload: MacBridgeRequestPayload,
        secret: String
    ) async throws -> CoachHTTPResponse {
        let body = try JSONEncoder().encode(payload)
        do {
            return try await transport.send(
                CoachHTTPRequest(
                    url: endpointURL,
                    authorization: "Bearer \(secret)",
                    body: body
                )
            )
        } catch {
            throw MacBridgeError.requestFailed
        }
    }

    private func decodeResponse(_ response: CoachHTTPResponse) throws -> CoachingBriefResponse {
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
}
