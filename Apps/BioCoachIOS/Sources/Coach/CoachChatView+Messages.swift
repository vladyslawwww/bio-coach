import BioCoachDomain
import SwiftUI

extension CoachChatView {
    var emptyCoachBody: some View {
        ScrollView {
            VStack(spacing: BioSpacing.md) {
                Spacer(minLength: 40)
                Image(systemName: "sparkles")
                    .font(.title2.weight(.semibold))
                    .bioIconBadge(color: BioColor.readiness, size: 56)
                Text("Ask Coach anything")
                    .font(.title3.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.coachEmptyTitle)
                Text("Reads your lifts, health, and schedule, and updates anything in the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, BioSpacing.lg)

                if !store.hasAPIKey {
                    Button { showSettings = true } label: {
                        Label("Add API Key", systemImage: "key.fill")
                    }
                    .buttonStyle(BioPrimaryButtonStyle(accent: BioColor.strength))
                    .frame(maxWidth: 210)
                    .accessibilityIdentifier(AccessibilityID.coachAddKeyButton)
                }

                VStack(spacing: BioSpacing.xs) {
                    ForEach(starterPrompts, id: \.self) { prompt in
                        Button {
                            sendMessage(prompt)
                        } label: {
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
                .padding(.top, BioSpacing.sm)
            }
            .padding(BioSpacing.md)
        }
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
                BioChatBubble(isUser: isUser) {
                    Text(message.text).font(.subheadline)
                }
                if !isUser {
                    Spacer(minLength: 44)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    private func toolActionChip(_ action: CoachToolActionRecord, in message: CoachChatMessage) -> some View {
        HStack(spacing: 6) {
            Image(systemName: action.isMutation ? "checkmark.circle.fill" : "magnifyingglass")
                .font(.caption2)
                .foregroundStyle(action.isMutation ? BioColor.longevity : BioColor.readiness)
            Text(action.isUndone ? "\(action.title) · Undone" : "\(action.title) · \(action.detail)")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if action.undoPayload != nil, !action.isUndone {
                Button("Undo") {
                    Task { await store.undo(action: action, in: message, executor: executor) }
                }
                .font(.caption2.bold())
                .foregroundStyle(BioColor.strength)
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(BioColor.surfaceSunken, in: Capsule())
    }

    var thinkingIndicator: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Thinking...").font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 6)
    }
}
