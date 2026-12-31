import BioCoachDomain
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

    @ViewBuilder
    private func messageBubble(_ message: CoachChatMessage) -> some View {
        if message.role == .user {
            BioChatBubble(isUser: true) {
                VStack(alignment: .leading) {
                    messageAttachmentStrip(message.attachments)
                    if !message.text.isEmpty {
                        Text(message.text)
                    }
                }
            }
            .padding(.leading, 32)
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            BioSurfaceCard {
                Label("Coach", systemImage: "sparkles").font(.caption.bold()).foregroundStyle(.secondary)
                if !message.attachments.isEmpty {
                    messageAttachmentStrip(message.attachments)
                }
                if message.question?.prompt != message.text {
                    CoachRichText(source: message.text)
                }
                if let question = message.question {
                    questionCard(question, messageID: message.id)
                }
                if let summary = message.reasoningSummary, !summary.isEmpty {
                    DisclosureGroup("Reasoning summary") {
                        Text(summary).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                messageActions(message)
            }
        }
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
                    Text("Agent actions")
                    Text(message.toolActions.count.formatted())
                        .padding(.horizontal, 7).background(BioColor.surfaceSunken, in: Capsule())
                }.font(.subheadline.weight(.medium))
            }
        }
    }
}
