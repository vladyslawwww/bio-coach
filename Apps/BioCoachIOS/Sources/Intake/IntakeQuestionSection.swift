import BioCoachPersistence
import SwiftUI

struct IntakeQuestionSection: View {
    let question: IntakeQuestion
    let isEditing: Bool
    let saveFailed: Bool
    @Binding var answerText: String
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BioSpacing.sm) {
            Text(progressText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BioColor.readiness)
                .accessibilityIdentifier(AccessibilityID.intakeProgress)
            Text(question.prompt)
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.intakeQuestion)
            answerField
            Button(isEditing ? "Save answer" : "Save and continue", action: onSave)
                .disabled(answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.intakeSaveAnswer)
            if saveFailed {
                Text("Your answer could not be saved. Please try again.")
                    .foregroundStyle(.secondary)
            }
            Text("Saved on this device. You can pause and return whenever you want.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(BioSpacing.lg)
        .bioCardChrome(radius: BioRadius.hero, tint: BioColor.readiness)
    }

    @ViewBuilder
    private var answerField: some View {
        if isEditing {
            TextField("Your answer", text: $answerText, axis: .vertical)
                .lineLimit(3 ... 6)
                .accessibilityIdentifier(AccessibilityID.intakeEditAnswerField)
        } else {
            TextField("Your answer", text: $answerText, axis: .vertical)
                .lineLimit(3 ... 6)
                .accessibilityIdentifier(AccessibilityID.intakeAnswerField)
        }
    }

    private var progressText: String {
        let index = IntakeQuestion.allCases.firstIndex(of: question) ?? 0
        return "Question \(index + 1) of \(IntakeQuestion.allCases.count)"
    }
}
