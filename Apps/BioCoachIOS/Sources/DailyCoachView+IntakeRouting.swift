import BioCoachCoach
import BioCoachPersistence
import Foundation

extension DailyCoachView {
    func sendIntakeMessage() async {
        guard !isSendingIntake else { return }
        let message = intakeMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        let draftRevision = intakeDraftRevision
        isSendingIntake = true
        defer { isSendingIntake = false }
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
                message: message,
                draftRevision: draftRevision
            )
            guard saved else { return }
        }
        if savedLabels.isEmpty {
            clearDraftIfUnchanged(revision: draftRevision)
            pendingIntakeMessageID = nil
        }
        if parsed.dateNeedsClarification {
            clearDraftIfUnchanged(revision: draftRevision)
        }
        updateClarificationState(parsed, originalMessage: message)
    }

    func parserInput(for message: String) -> String {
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

    func savedLabels(for parsed: CoachIntakeParseResult) -> [String] {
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
}
