import BioCoachPersistence
import SwiftUI

struct IntakeAnswersSection: View {
    let draft: IntakeDraft
    let onEdit: (IntakeQuestion) -> Void

    private var answeredQuestions: [IntakeQuestion] {
        IntakeQuestion.allCases.filter { question in
            guard let answer = draft.answer(for: question) else { return false }
            return !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        if !answeredQuestions.isEmpty {
            VStack(alignment: .leading, spacing: BioSpacing.sm) {
                Text("Your answers")
                    .font(.headline)
                ForEach(answeredQuestions) { question in
                    answerButton(for: question)
                }
            }
            .padding(BioSpacing.md)
            .bioCardChrome()
        }
    }

    private func answerButton(for question: IntakeQuestion) -> some View {
        Button {
            onEdit(question)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(question.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(draft.answer(for: question) ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .accessibilityIdentifier(AccessibilityID.intakeEditAnswer)
    }
}
