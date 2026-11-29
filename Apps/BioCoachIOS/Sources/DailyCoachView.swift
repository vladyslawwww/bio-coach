import BioCoachCoach
import SwiftUI

#if canImport(FoundationModels)
    import FoundationModels
#endif

struct DailyCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var generatedExplanation: String?
    @State private var modelStatus: String?
    @State private var isGenerating = false

    let brief: CoachingBriefResponse
    let request: CoachingBriefRequest?
    let showsSampleData: Bool

    var body: some View {
        NavigationStack {
            List {
                if showsSampleData {
                    Text("Sample data").foregroundStyle(.secondary)
                }
                Section("One next action") {
                    Text(brief.oneNextAction)
                        .font(.headline)
                        .accessibilityIdentifier(AccessibilityID.coachAction)
                    Text(brief.explanation)
                    if let generatedExplanation {
                        Text("On-device explanation")
                            .font(.subheadline.bold())
                        Text(generatedExplanation)
                    }
                    if let modelStatus {
                        Text(modelStatus)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier(AccessibilityID.coachModelStatus)
                    }
                }
                Button("Explain on Device") {
                    isGenerating = true
                    Task { await requestExplanation() }
                }
                .accessibilityIdentifier(AccessibilityID.coachExplainButton)
                .disabled(isGenerating)
                if let request, !showsSampleData {
                    NavigationLink("External AI Coaching") {
                        BYOKView(request: request, offlineBrief: brief)
                    }
                    NavigationLink("Mac Subscription Bridge") {
                        MacBridgeSettingsView(store: MacBridgeStore(
                            context: request,
                            localBrief: brief,
                            coach: MacBridgeCoach(
                                secrets: KeychainSecretStore.shared,
                                transport: MacBridgeURLSessionTransport()
                            )
                        ))
                    }
                }
            }
            .navigationTitle(brief.headline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.closeCoachButton)
                }
            }
        }
    }

    private func requestExplanation() async {
        defer { isGenerating = false }
        modelStatus = nil
        #if canImport(FoundationModels)
            if #available(iOS 26, *), SystemLanguageModel.default.isAvailable {
                await explainOnDevice()
                return
            }
        #endif
        modelStatus = "On-device explanations need Apple Intelligence. Your next action is above."
    }

    #if canImport(FoundationModels)
        @available(iOS 26, *)
        private func explainOnDevice() async {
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
    #endif
}
