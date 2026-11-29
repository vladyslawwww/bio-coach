import BioCoachCoach
import SwiftUI

#if canImport(FoundationModels)
    import FoundationModels

    @available(iOS 26, *)
    extension SystemLanguageModel.Availability.UnavailableReason {
        /// Calm, user-facing status shown when Apple Intelligence cannot run.
        var bioCoachStatusMessage: String {
            switch self {
            case .deviceNotEligible:
                "This device cannot run Apple Intelligence. Your next action is above."
            case .appleIntelligenceNotEnabled:
                "Turn on Apple Intelligence and download it in Settings → Apple Intelligence & Siri."
            case .modelNotReady:
                "The Apple Intelligence model is still downloading or preparing. Try again later."
            @unknown default:
                "Apple Intelligence is unavailable. Your next action is above."
            }
        }
    }

    @available(iOS 26, *)
    extension DailyCoachView {
        func explainOnDevice() async {
            do {
                let session = LanguageModelSession(
                    instructions: """
                    In one plain sentence, explain why this action may be helpful.
                    Preserve the intent. Do not add actions, claims, or medical advice.
                    """
                )
                let explanation = try await session.respond(to: brief.oneNextAction)
                generatedExplanation = explanation.content
            } catch {
                generatedExplanation = nil
                modelStatus = "The on-device explanation is unavailable. Your next action is above."
            }
        }
    }
#endif
