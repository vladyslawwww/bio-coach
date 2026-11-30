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
    @State private var intakeMessage = ""
    @State private var intakeReplies: [String] = []
    @State private var canUndoIntake = false
    @State private var pendingIntakeMessageID: UUID?
    @State private var awaitingWaterAmount = false
    @State private var awaitingSupplementName = false
    @State private var pendingDateMessage: String?

    let brief: CoachingBriefResponse
    let request: CoachingBriefRequest?
    let showsSampleData: Bool
    let wellnessStore: WellnessRoutineStore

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

    private func sendIntakeMessage() async {
        let message = intakeMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        let messageID = pendingIntakeMessageID ?? UUID()
        pendingIntakeMessageID = messageID
        let parsed = CoachIntakeParser.parse(
            parserInput(for: message),
            waterRoutine: wellnessStore.snapshot.waterRoutine,
            supplementSchedule: wellnessStore.snapshot.activeSupplementSchedule,
            locale: .current,
            now: Date()
        )
        guard parsed.handled else {
            handleUnsupportedMessage()
            return
        }
        let savedLabels = savedLabels(for: parsed)
        if !savedLabels.isEmpty, !parsed.dateNeedsClarification {
            let saved = await saveCoachIntake(
                parsed,
                labels: savedLabels,
                messageID: messageID,
                message: message
            )
            guard saved else { return }
        }
        if savedLabels.isEmpty {
            intakeMessage = ""
            pendingIntakeMessageID = nil
        }
        if parsed.dateNeedsClarification {
            intakeMessage = ""
        }
        updateClarificationState(parsed, originalMessage: message)
    }

    private func parserInput(for message: String) -> String {
        if let pendingDateMessage {
            "\(pendingDateMessage) on \(message)"
        } else if awaitingWaterAmount {
            "\(message) water"
        } else if awaitingSupplementName {
            "took \(message)"
        } else {
            message
        }
    }

    private func savedLabels(for parsed: CoachIntakeParseResult) -> [String] {
        var labels: [String] = []
        if parsed.waterBottleCount > 0 {
            let noun = parsed.waterBottleCount == 1 ? "bottle" : "bottles"
            labels.append("\(parsed.waterBottleCount) configured \(noun) of water")
        }
        if let amount = parsed.customWaterAmountMillilitres {
            labels.append("\(amount) mL of water")
        }
        if
            let scheduleID = parsed.supplementScheduleID,
            let schedule = wellnessStore.snapshot.activeSupplementSchedule,
            schedule.id == scheduleID
        {
            labels.append(schedule.name)
        }
        return labels
    }

    private func saveCoachIntake(
        _ parsed: CoachIntakeParseResult,
        labels: [String],
        messageID: UUID,
        message: String
    ) async -> Bool {
        guard let result = await wellnessStore.logCoachReport(
            messageID: messageID,
            waterBottleCount: parsed.waterBottleCount,
            customWaterAmountMillilitres: parsed.customWaterAmountMillilitres,
            supplementScheduleID: parsed.supplementScheduleID,
            at: parsed.loggedAt
        ) else {
            intakeMessage = message
            intakeReplies.append("I couldn't save that report. Please try again.")
            return false
        }
        pendingIntakeMessageID = nil
        intakeMessage = ""
        if result.wasAlreadyProcessed {
            canUndoIntake = !result.waterLogs.isEmpty || !result.supplementLogs.isEmpty
            let undoCopy = canUndoIntake ? " You can undo these entries." : ""
            intakeReplies.append("That report was already saved.\(undoCopy)")
        } else {
            canUndoIntake = true
            intakeReplies.append("Saved \(labels.joined(separator: " and ")). You can undo these entries.")
        }
        return true
    }

    private func handleUnsupportedMessage() {
        if !awaitingWaterAmount, !awaitingSupplementName, pendingDateMessage == nil {
            intakeMessage = ""
            pendingIntakeMessageID = nil
        }
        intakeReplies.append("I can log water or your configured supplement. Tell me what you had.")
    }

    private func updateClarificationState(_ parsed: CoachIntakeParseResult, originalMessage: String) {
        if let clarification = parsed.clarification {
            intakeReplies.append(clarification)
            awaitingWaterAmount = clarification.contains("water should I log") || clarification
                .contains("each bottle")
            awaitingSupplementName = clarification.contains("Which scheduled supplement")
        } else {
            awaitingWaterAmount = false
            awaitingSupplementName = false
        }
        pendingDateMessage = parsed.dateNeedsClarification ? pendingDateMessage ?? originalMessage : nil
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
