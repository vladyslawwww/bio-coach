import BioCoachPersistence
import SwiftUI

struct IntakeQuestionSection: View {
    let question: IntakeQuestion
    let isEditing: Bool
    let saveFailed: Bool
    @Binding var answerText: String
    let onSave: () -> Void

    var body: some View {
        Section {
            Text(question.prompt)
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.intakeQuestion)
            answerField
            Button(isEditing ? "Save answer" : "Save and continue", action: onSave)
                .disabled(answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier(AccessibilityID.intakeSaveAnswer)
            if saveFailed {
                Text("Your answer could not be saved. Please try again.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(progressText)
                .accessibilityIdentifier(AccessibilityID.intakeProgress)
        } footer: {
            Text("Saved on this device. You can pause and return whenever you want.")
        }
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
