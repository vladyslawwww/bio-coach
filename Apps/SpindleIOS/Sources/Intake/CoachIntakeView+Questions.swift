import SpindlePersistence
import SwiftUI

extension CoachIntakeView {
    @ViewBuilder
    var surveyQuestions: some View {
        if let question {
            Section(question.title) {
                Text(question.prompt)
                TextField("Your answer", text: $answer, axis: .vertical)
                    .lineLimit(2 ... 6)
                    .accessibilityIdentifier("intake.answer")
                Button("Save answer") { Task { await save(question) } }
                    .disabled(isSaving || answer.trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty)
                    .accessibilityIdentifier("intake.save")
                if draft?.answer(for: question)?.isEmpty == false {
                    Button("Clear answer") { Task { await clear(question) } }
                        .disabled(isSaving)
                }
            }
        }
        if let draft {
            Section("Survey") {
                ForEach(IntakeQuestion.allCases) { item in
                    Button {
                        select(item, in: draft)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.title)
                            if let saved = draft.answer(for: item), !saved.isEmpty {
                                Text(saved).foregroundStyle(SpindlePalette.inkMuted)
                            }
                        }
                    }
                    .disabled(isSaving)
                }
            }
        }
    }
}
