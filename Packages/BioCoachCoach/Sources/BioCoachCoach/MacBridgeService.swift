public import Foundation

public protocol MacBridgeRunner: Sendable {
    func run(_ scoreBands: MacBridgeScoreBands) async throws -> CoachingBriefResponse
}

public struct MacBridgeService: Sendable {
    static let responseLimit = 16384
    public static let serverTokenKey = "macCompanionBridge.serverToken"
    private let secrets: any SecretStoreProtocol
    private let runner: any MacBridgeRunner

    public init(secrets: any SecretStoreProtocol, runner: any MacBridgeRunner) {
        self.secrets = secrets
        self.runner = runner
    }

    public static func newToken() -> String {
        "\(UUID().uuidString)\(UUID().uuidString)"
            .replacingOccurrences(of: "-", with: "")
            .lowercased()
    }

    public func respond(
        path: String,
        authorization: String?,
        body: Data
    ) async -> (body: Data, statusCode: Int) {
        do {
            guard try await isAuthorized(authorization) else { return (Data(), 401) }
            switch path {
            case "/\(MacBridgeRoute.pair.rawValue)":
                return (Data(), body.isEmpty ? 204 : 400)
            case "/\(MacBridgeRoute.coach.rawValue)":
                return try await coach(body)
            default:
                return (Data(), 404)
            }
        } catch {
            return (Data(), 503)
        }
    }

    private func coach(_ body: Data) async throws -> (body: Data, statusCode: Int) {
        let bands: MacBridgeScoreBands
        do {
            bands = try JSONDecoder().decode(MacBridgeScoreBands.self, from: body)
        } catch {
            return (Data(), 400)
        }
        let brief = try await runner.run(bands)
        let response = try JSONEncoder().encode(brief)
        guard brief.isUsableBridgeBrief, response.count <= Self.responseLimit else { return (Data(), 503) }
        return (response, 200)
    }

    private func isAuthorized(_ authorization: String?) async throws -> Bool {
        let prefix = "Bearer "
        guard
            let authorization, authorization.hasPrefix(prefix),
            let expected = try await secrets.readSecret(forKey: Self.serverTokenKey),
            MacBridgePairing.isValidToken(expected) else { return false }
        let supplied = authorization.dropFirst(prefix.count).utf8
        guard expected.utf8.count == supplied.count else { return false }
        return zip(expected.utf8, supplied).reduce(0) { difference, pair in
            difference | (pair.0 ^ pair.1)
        } == 0
    }
}

extension CoachingBriefResponse {
    var isUsableBridgeBrief: Bool {
        [headline, oneNextAction, explanation].allSatisfy {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
