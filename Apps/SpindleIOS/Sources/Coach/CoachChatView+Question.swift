import SpindleDomain
import SwiftUI

extension CoachChatView {
    func questionCard(_ question: CoachQuestion, messageID: UUID) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.xs) {
            Label(question.prompt, systemImage: "questionmark.bubble").font(.headline)
            if store.activeThread?.messages.last?.id == messageID {
                ForEach(Array(question.options.enumerated()), id: \.offset) { _, choice in
                    Button(choice) {
                        Task { await store.send(choice, executor: executor) }
                    }
                    .buttonStyle(.bordered)
                }
                Button("Write an answer", systemImage: "square.and.pencil") { composing = true }
                    .buttonStyle(.bordered)
            }
        }
        .disabled(store.isThinking)
    }
}
