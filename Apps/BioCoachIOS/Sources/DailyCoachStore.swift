import BioCoachCoach
import BioCoachDomain
import SwiftUI

@MainActor
@Observable
final class DailyCoachStore {
    private(set) var generatedExplanation: String?
    private(set) var modelStatus: String?
    private(set) var isExplaining = false
    private(set) var isManagingOpenAI = false
    private(set) var hasOpenAIKey = false
    private(set) var openAIStatus: String?
    private(set) var openAISuggestion: CoachingBriefResponse?

    let brief: CoachingBriefResponse
    private let context: CoachingBriefRequest?
    private let onDeviceCoach: OnDeviceDailyCoach
    private let openAI: OpenAICoach
    let macBridge: MacBridgeStore

    init(
        scores: CoachPillarScores?,
        finding: CorrelationFinding?,
        model: any OnDeviceExplanationModel = AppleExplanationModel(),
        openAI: OpenAICoach = OpenAICoach(
            secrets: KeychainSecretStore.shared,
            transport: URLSessionCoachTransport()
        ),
        macBridge: MacBridgeCoach = MacBridgeCoach(
            secrets: KeychainSecretStore.shared,
            transport: URLSessionCoachTransport(requestTimeout: 35, resourceTimeout: 40)
        )
    ) {
        brief = OfflineDailyCoach().brief(scores: scores, finding: finding)
        context = scores.map { CoachingBriefRequest(scores: $0, findings: [], gymROI: nil, userGoalNote: "") }
        onDeviceCoach = OnDeviceDailyCoach(model: model)
        self.openAI = openAI
        self.macBridge = MacBridgeStore(context: context, localBrief: brief, coach: macBridge)
    }

    var hasScoreBands: Bool {
        context != nil
    }

    func explainOnDevice() async {
        guard !isExplaining else { return }
        isExplaining = true
        defer { isExplaining = false }
        modelStatus = nil
        generatedExplanation = await onDeviceCoach.explanation(for: brief)
        if generatedExplanation == nil {
            modelStatus = "On-device explanation unavailable. Your local action is above."
        }
    }

    func refreshKeyStatus() async {
        guard !isManagingOpenAI else { return }
        isManagingOpenAI = true
        defer { isManagingOpenAI = false }
        do {
            hasOpenAIKey = try await openAI.hasKey()
        } catch {
            openAIStatus = "Could not check the OpenAI key in Keychain."
        }
    }

    func saveOpenAIKey(_ key: String) async -> Bool {
        guard !isManagingOpenAI else { return false }
        isManagingOpenAI = true
        defer { isManagingOpenAI = false }
        do {
            try await openAI.saveKey(key)
            hasOpenAIKey = true
            openAISuggestion = nil
            openAIStatus = "OpenAI key saved."
            return true
        } catch {
            openAIStatus = "Could not save the OpenAI key. Check the key and try again."
            return false
        }
    }

    func removeOpenAIKey() async {
        guard !isManagingOpenAI else { return }
        isManagingOpenAI = true
        defer { isManagingOpenAI = false }
        do {
            try await openAI.removeKey()
            hasOpenAIKey = false
            openAISuggestion = nil
            openAIStatus = "OpenAI key removed."
        } catch {
            openAIStatus = "Could not remove the OpenAI key."
        }
    }

    func requestOpenAISuggestion() async {
        guard let context, !isManagingOpenAI else { return }
        isManagingOpenAI = true
        defer { isManagingOpenAI = false }
        openAISuggestion = nil
        openAIStatus = "Asking OpenAI…"

        switch await openAI.suggestion(for: context, shareScoreBands: true) {
        case let .suggestion(suggestion):
            openAISuggestion = suggestion
            openAIStatus = nil
        case .missingKey:
            hasOpenAIKey = false
            openAIStatus = "Save an OpenAI key to send score bands. Your local action is above."
        case .unavailable, .consentRequired:
            openAIStatus = "OpenAI is unavailable. Your local action is above."
        }
    }
}
