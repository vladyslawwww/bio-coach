import BioCoachCoach
import BioCoachDomain
import SwiftUI

@MainActor
@Observable
final class MacBridgeStore {
    private(set) var isManaging = false
    private(set) var endpoint: String?
    private(set) var status: String?
    private(set) var suggestion: CoachingBriefResponse?

    private var context: CoachingBriefRequest?
    private var localBrief: CoachingBriefResponse?
    private let coach: MacBridgeCoach

    init(
        context: CoachingBriefRequest? = nil,
        localBrief: CoachingBriefResponse? = nil,
        coach: MacBridgeCoach = MacBridgeCoach(
            secrets: KeychainSecretStore.shared,
            transport: URLSessionCoachTransport(requestTimeout: 35, resourceTimeout: 40)
        )
    ) {
        self.context = context
        self.localBrief = localBrief
        self.coach = coach
    }

    func configure(context: CoachingBriefRequest?, localBrief: CoachingBriefResponse) {
        self.context = context
        self.localBrief = localBrief
    }

    func refreshPairing() async {
        guard !isManaging else { return }
        isManaging = true
        defer { isManaging = false }
        do {
            endpoint = try await coach.pairedEndpoint()
        } catch {
            status = "Could not read the Mac pairing from Keychain."
        }
    }

    func pair(endpoint: String, token: String) async -> Bool {
        guard !isManaging else { return false }
        isManaging = true
        defer { isManaging = false }
        status = "Checking Mac pairing…"
        do {
            self.endpoint = try await coach.pair(endpoint: endpoint, token: token)
            suggestion = nil
            status = "Mac paired."
            return true
        } catch {
            status = Self.pairingStatus(for: error)
        }
        return false
    }

    func unpair() async {
        guard !isManaging else { return }
        isManaging = true
        defer { isManaging = false }
        do {
            try await coach.unpair()
            endpoint = nil
            suggestion = nil
            status = "Mac unpaired."
        } catch {
            status = "Could not remove the Mac pairing from Keychain."
        }
    }

    func requestSuggestion() async {
        guard let context, let localBrief, !isManaging else { return }
        isManaging = true
        defer { isManaging = false }
        suggestion = nil
        status = "Asking your Mac…"
        let result = await coach.suggestion(for: context, local: localBrief, shareScoreBands: true)
        apply(result)
    }

    private static func pairingStatus(for error: any Error) -> String {
        switch error {
        case MacBridgeError.invalidPairing:
            "Enter the Mac Bridge HTTPS address and its 64-character pairing token."
        case MacBridgeError.unauthorized:
            "Your Mac rejected the pairing token."
        default:
            "Could not pair. Check that Mac Bridge is running and try again."
        }
    }

    private func apply(_ result: MacBridgeResult) {
        switch result {
        case let .suggestion(value):
            suggestion = value
            status = nil
        case .local(_, .unauthorized):
            status = "Your Mac rejected the token. Update the pairing and try again."
        case .local(_, .unpaired):
            endpoint = nil
            status = "Pair your Mac first. Your local action is above."
        case .local:
            status = "Mac Bridge is unavailable. Your local action is above."
        }
    }
}
