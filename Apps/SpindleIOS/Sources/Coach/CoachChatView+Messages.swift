import SpindleDomain
import SwiftUI

extension CoachChatView {
    func messageRow(_ message: CoachChatMessage) -> some View {
        messageBubble(message)
            .contextMenu {
                Button("Branch from here", systemImage: "arrow.triangle.branch") {
                    Task { await store.forkConversation(at: message.id, replay: false) }
                }
                .accessibilityIdentifier(AccessibilityID.coachBranchHere)
                if message.role == .user, !message.text.isEmpty, message.attachments.isEmpty {
                    Button("Edit and replay in branch", systemImage: "arrow.clockwise") {
                        Task { await store.forkConversation(at: message.id, replay: true) }
                    }
                    .accessibilityIdentifier(AccessibilityID.coachReplayPrompt)
                }
            }
    }

    /// Only the latest reply offers suggestions, because older ones no longer fit the conversation. A
    /// question card has its own answers.
    private func replyAction(for message: CoachChatMessage) -> CoachReplyAction? {
        guard
            !store.isThinking, message.question == nil,
            message.id == store.activeThread?.messages.last?.id else { return nil }
        return CoachReplyAction(messageID: message.id) { sendMessage($0, includesPhotos: false) }
    }

    @ViewBuilder
    private func messageBubble(_ message: CoachChatMessage) -> some View {
        if message.role == .user {
            userBubble(message)
        } else {
            coachCard(message)
        }
    }

    private func userBubble(_ message: CoachChatMessage) -> some View {
        SpindleChatBubble {
            VStack(alignment: .leading) {
                messageAttachmentStrip(message.attachments)
                if !message.text.isEmpty {
                    Text(message.text)
                }
            }
        }
        .padding(.leading, 32)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func coachCard(_ message: CoachChatMessage) -> some View {
        VStack(alignment: .leading, spacing: SpindleSpacing.sm) {
            if !message.attachments.isEmpty {
                messageAttachmentStrip(message.attachments)
            }
            if message.question?.prompt != message.text {
                CoachReplyContent(text: message.text)
                    .environment(\.coachReplyAction, replyAction(for: message))
            }
            if let question = message.question {
                questionCard(question, messageID: message.id)
            }
            if let summary = message.reasoningSummary, !summary.isEmpty {
                DisclosureGroup("Reasoning summary") {
                    Text(summary).font(.callout).foregroundStyle(SpindlePalette.inkMuted)
                        .textSelection(.enabled)
                }
            }
            messageActions(message)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SpindleSpacing.xs)
    }

    @ViewBuilder
    private func messageActions(_ message: CoachChatMessage) -> some View {
        if !message.toolActions.isEmpty {
            Divider()
            DisclosureGroup {
                ForEach(message.toolActions) { action in
                    toolActionChip(action, in: message)
                }
            } label: {
                HStack {
                    Text("What Coach did")
                    Text(message.toolActions.count.formatted())
                        .padding(.horizontal, 7).background(SpindlePalette.surfaceSunken, in: Capsule())
                }.font(.subheadline.weight(.medium))
            }
        }
    }
}
