import BioCoachCoach
import BioCoachDomain
import Foundation

@MainActor
extension AppLaunchScenario {
    func dailyCoachStore(scores: CoachPillarScores?, finding: CorrelationFinding?) -> DailyCoachStore {
        #if DEBUG
            if self == .coachOffline || self == .offline {
                return DailyCoachStore(
                    scores: scores,
                    finding: finding,
                    model: UnavailableExplanationModel(),
                    openAI: OpenAICoach(secrets: ScenarioSecretStore(), transport: OfflineCoachTransport()),
                    macBridge: MacBridgeCoach(
                        secrets: ScenarioSecretStore(),
                        transport: ScenarioMacBridgeTransport()
                    )
                )
            }
        #endif
        return DailyCoachStore(scores: scores, finding: finding)
    }
}

#if DEBUG
    private struct UnavailableExplanationModel: OnDeviceExplanationModel {
        let isAvailable = false

        func explain(_ action: String) async throws -> String {
            throw URLError(.resourceUnavailable)
        }
    }

    private struct OfflineCoachTransport: CoachHTTPTransport {
        func send(_ request: URLRequest) async throws -> (body: Data, statusCode: Int) {
            throw URLError(.notConnectedToInternet)
        }
    }

    private struct ScenarioMacBridgeTransport: CoachHTTPTransport {
        func send(_ request: URLRequest) throws -> (body: Data, statusCode: Int) {
            let token = String(repeating: "a", count: 64)
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)" else {
                return (Data(), 401)
            }
            if request.url?.path == "/pair" {
                return (Data(), 204)
            }
            if request.url?.host == "offline.coach-test.example" {
                throw URLError(.notConnectedToInternet)
            }
            let response = CoachingBriefResponse(
                headline: "Daily Coach",
                oneNextAction: "Take a short walk.",
                explanation: "A short walk is a low-effort way to build momentum."
            )
            return try (JSONEncoder().encode(response), 200)
        }
    }

    private actor ScenarioSecretStore: SecretStoreProtocol {
        private var secrets: [String: String] = [:]

        func saveSecret(_ value: String, forKey key: String) {
            secrets[key] = value
        }

        func readSecret(forKey key: String) -> String? {
            secrets[key]
        }

        func deleteSecret(forKey key: String) {
            secrets.removeValue(forKey: key)
        }
    }
#endif
