import BioCoachPersistence
import SwiftUI

extension IntakeView {
    @ViewBuilder
    var currentStep: some View {
        if let question = activeQuestion {
            IntakeQuestionSection(
                question: question,
                isEditing: selectedQuestion != nil,
                saveFailed: saveFailed,
                answerText: $answerText
            ) {
                save(question)
            }
        } else {
            completionSection
        }
    }

    var completionSection: some View {
        Section {
            Label("Your intake is saved", systemImage: "checkmark.circle")
                .font(.headline)
                .accessibilityIdentifier(AccessibilityID.intakeCompletedTitle)
            Text("You can review or change any answer before continuing.")
                .foregroundStyle(.secondary)
            Button("Continue to Today", action: complete)
                .accessibilityIdentifier(AccessibilityID.intakeContinueButton)
            Text(
                saveFailed || continuationFailed
                    ? "Could not save your starter week. Please try again."
                    : ""
            )
        }
    }
}
