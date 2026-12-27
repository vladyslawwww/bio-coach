import BioCoachCoach
import BioCoachPersistence
import Foundation

extension DailyCoachView {
    func saveCoachIntake(
        _ parsed: CoachIntakeParseResult,
        labels: [String],
        messageID: UUID,
        message: String,
        draftRevision: Int
    ) async -> Bool {
        guard let result = await wellnessStore.logCoachReport(
            messageID: messageID,
            waterBottleCount: parsed.waterBottleCount,
            customWaterAmountMillilitres: parsed.customWaterAmountMillilitres,
            supplementScheduleID: parsed.supplementScheduleID,
            at: parsed.loggedAt
        ) else {
            if intakeDraftRevision == draftRevision {
                intakeMessage = message
            }
            intakeReplies.append("I couldn't save that report. Please try again.")
            return false
        }
        pendingIntakeMessageID = nil
        clearDraftIfUnchanged(revision: draftRevision)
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

    func clearDraftIfUnchanged(revision: Int) {
        if intakeDraftRevision == revision {
            intakeMessage = ""
        }
    }

    func handleUnsupportedMessage() {
        if !awaitingWaterAmount, !awaitingSupplementName, pendingDateMessage == nil {
            intakeMessage = ""
            pendingIntakeMessageID = nil
        }
        intakeReplies.append("I can log water or your configured supplement. Tell me what you had.")
    }

    func updateClarificationState(_ parsed: CoachIntakeParseResult, originalMessage: String) {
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
}
