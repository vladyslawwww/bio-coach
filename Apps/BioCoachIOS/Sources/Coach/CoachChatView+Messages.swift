import BioCoachDomain
import SwiftUI

extension CoachChatView {
    var emptyCoachBody: some View {
        ScrollView {
            VStack(spacing: BioSpacing.md) {
                Spacer(minLength: 28)
                Image(systemName: "sparkles")
                    .font(.title2.weight(.semibold))
                    .bioIconBadge(color: BioColor.readiness, size: 56)
                Text("Ask Coach anything")
                    .font(.title3.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.coachEmptyTitle)
                Text(
                    "Plans training, analyzes data & photos, adapts to calendar, remembers your style."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, BioSpacing.lg)

                if let signal = store.proactiveSignals.first {
                    proactiveBanner(signal)
                }

                if !store.hasAPIKey {
                    Button { showSettings = true } label: {
                        Label("Add API Key", systemImage: "key.fill")
                    }
                    .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
                    .frame(maxWidth: 210)
                    .accessibilityIdentifier(AccessibilityID.coachAddKeyButton)
                }

                starterPromptList
            }
            .padding(BioSpacing.md)
        }
    }

    private var starterPromptList: some View {
        VStack(spacing: BioSpacing.xs) {
            ForEach(starterPrompts, id: \.self) { prompt in
                Button { sendMessage(prompt) } label: {
                    HStack {
                        Text(prompt).font(.subheadline).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(BioColor.surfaceCard, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, BioSpacing.xs)
    }

    func messageRow(_ message: CoachChatMessage) -> some View {
        let isUser = message.role == .user
        return VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
            if !message.toolActions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(message.toolActions) { action in
                        toolActionChip(action, in: message)
                    }
                }
            }
            HStack {
                if isUser {
                    Spacer(minLength: 44)
                }
                BioChatBubble(isUser: isUser) { messageBubbleContent(message) }
                if !isUser {
                    Spacer(minLength: 44)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private func messageBubbleContent(_ message: CoachChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !message.attachments.isEmpty {
                messageAttachmentStrip(message.attachments)
            }
            if !message.text.isEmpty {
                Text(message.text).font(.subheadline)
            }
        }
    }
}
