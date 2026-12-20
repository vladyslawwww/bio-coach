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
    @State var intakeReplies: [String] = []
    @State var canUndoIntake = false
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
                Section("Log water or a supplement") {
                    Text("Tell me what you had. I only save clear reports from your configured routines.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextField("For example: 2 bottles and Creatine", text: $intakeMessage, axis: .vertical)
                        .lineLimit(1 ... 3)
                        .accessibilityIdentifier(AccessibilityID.coachIntakeMessage)
                    Button("Send") { Task { await sendIntakeMessage() } }
                        .disabled(intakeMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier(AccessibilityID.coachIntakeSend)
                    ForEach(Array(intakeReplies.enumerated()), id: \.offset) { _, reply in
                        Text(reply)
                            .accessibilityIdentifier(AccessibilityID.coachIntakeReply)
                    }
                    if canUndoIntake {
                        Button("Undo saved entries", role: .cancel) {
                            Task {
                                await wellnessStore.undoCoachReport()
                                canUndoIntake = false
                            }
                        }
                        .accessibilityIdentifier(AccessibilityID.coachIntakeUndo)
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
