import SwiftUI

extension DailyCoachView {
    var intakeLoggingSection: some View {
        Section("Log water or a supplement") {
            Text("Tell me what you had. I only save clear reports from your configured routines.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField(
                "For example: 2 bottles and Creatine",
                text: Binding(
                    get: { intakeMessage },
                    set: { newValue in
                        intakeMessage = newValue
                        intakeDraftRevision += 1
                    }
                ),
                axis: .vertical
            )
            .lineLimit(1 ... 3)
            .accessibilityIdentifier(AccessibilityID.coachIntakeMessage)
            Button("Send") { Task { await sendIntakeMessage() } }
                .disabled(
                    isSendingIntake ||
                        intakeMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
                .accessibilityIdentifier(AccessibilityID.coachIntakeSend)
            ForEach(Array(intakeReplies.enumerated()), id: \.offset) { _, reply in
                Text(reply)
                    .accessibilityIdentifier(AccessibilityID.coachIntakeReply)
            }
            if canUndoIntake {
                Button("Undo saved entries", role: .cancel) {
                    Task {
                        guard !isSendingIntake else { return }
                        isSendingIntake = true
                        defer { isSendingIntake = false }
                        if await wellnessStore.undoCoachReport() {
                            canUndoIntake = false
                        }
                    }
                }
                .disabled(isSendingIntake)
                .accessibilityIdentifier(AccessibilityID.coachIntakeUndo)
            }
        }
    }
}
