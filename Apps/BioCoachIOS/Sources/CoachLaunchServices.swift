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
                    openAI: OpenAICoach(secrets: ScenarioSecretStore(), transport: OfflineCoachTransport())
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
