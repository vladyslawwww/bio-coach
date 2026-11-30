import BioCoachCoach
import BioCoachPersistence
import SwiftUI

#if canImport(FoundationModels)
    import FoundationModels
#endif

struct DailyCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @State var generatedExplanation: String?
    @State var modelStatus: String?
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
                Section("Planning preference") {
                    CoachPreferenceControls(repository: .local)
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
            if #available(iOS 26, *), await explainUsingFoundationModels() {
                return
            }
        #endif
        modelStatus = "On-device explanations need Apple Intelligence. Your next action is above."
    }

    #if canImport(FoundationModels)
        @available(iOS 26, *)
        private func explainUsingFoundationModels() async -> Bool {
            switch SystemLanguageModel.default.availability {
            case .available:
                await explainOnDevice()
            case let .unavailable(reason):
                modelStatus = reason.bioCoachStatusMessage
            }
            return true
        }
    #endif
}
