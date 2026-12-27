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
    @State var isGenerating = false
    @State var intakeMessage = ""
    @State var intakeDraftRevision = 0
    @State var intakeReplies: [String] = []
    @State var canUndoIntake = false
    @State var isSendingIntake = false
    @State var pendingIntakeMessageID: UUID?
    @State var awaitingWaterAmount = false
    @State var awaitingSupplementName = false
    @State var pendingDateMessage: String?

    let brief: CoachingBriefResponse
    let request: CoachingBriefRequest?
    let showsSampleData: Bool
    let wellnessStore: WellnessRoutineStore
    let starterReview: StarterWeekReviewContext?
    let preferenceRepository: CoachPreferenceRepository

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
                    CoachPreferenceControls(repository: preferenceRepository)
                }
                intakeLoggingSection
                Button("Explain on Device") {
                    isGenerating = true
                    Task { await requestExplanation() }
                }
                .accessibilityIdentifier(AccessibilityID.coachExplainButton)
                .disabled(isGenerating)
                if let request, !showsSampleData {
                    NavigationLink("External AI Coaching") {
                        BYOKView(request: request, offlineBrief: brief, starterReview: starterReview)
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

    #if canImport(FoundationModels)
    #endif
}
