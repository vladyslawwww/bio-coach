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
        BioSurfaceCard(tint: BioColor.longevity) {
            Label("Your intake is saved", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(BioColor.longevity)
                .accessibilityIdentifier(AccessibilityID.intakeCompletedTitle)
            Text("You can review or change any answer before continuing.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Continue to Today", action: complete)
                .buttonStyle(.borderedProminent)
                .tint(BioColor.longevity)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.intakeContinueButton)
            if saveFailed || continuationFailed {
                Text("Could not save your starter week. Please try again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
